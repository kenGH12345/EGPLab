// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter_test/flutter_test.dart';
import 'package:egplab/core/ecs/ecs_index.dart';
import 'package:egplab/core/event_bus.dart';
import 'package:egplab/domains/circuit/ecs/circuit_ecs_index.dart';
import 'support/test_yaml_warmup.dart';

/// ECS 架构集成测试 —— 验证自上而下全链路的配置化实体生成。
void main() {
  setUpAll(() {
    // 测试环境不走 main()，需要手动 warmUp 工厂。
    ensureFactoryWarmed();
  });

  group('ECS Configuration & Entity Creation Tests', () {
    late EcsResourceWorld world;
    late YamlToEcsFactory factory;

    setUp(() {
      world = EcsResourceWorld();
      factory = YamlToEcsFactory(world);
    });

    test('T-1: YamlToEcsFactory creates battery entity from config', () {
      final id = factory.createFromYaml(
        'battery',
        {'voltage': 9.0, 'internalResistance': 0.01},
        x: 10.0,
        y: 20.0,
      );

      final entity = world.getEntity(id)!;
      expect(entity.has<VoltageSourceComponent>(), isTrue);
      expect(entity.has<PositionComponent>(), isTrue);
      expect(entity.get<PositionComponent>()!.x, 10.0);
    });

    test('T-2: YamlToEcsFactory creates resistor entity from config', () {
      final id = factory.createFromYaml(
        'resistor',
        {'resistance': 100.0},
        x: 50.0,
        y: 60.0,
      );

      final entity = world.getEntity(id)!;
      expect(entity.has<ResistanceComponent>(), isTrue);
      expect(entity.get<ResistanceComponent>()!.resistance, 100.0);
    });

    test('T-4: StampsResource 区分电压源 stamp 与电阻 stamp', () {
      factory.createFromYaml('battery', {
        'voltage': 9.0,
        'internalResistance': 0.01,
      });
      factory.createFromYaml('resistor', {'resistance': 100.0});

      final stampSys = StampSystem();
      stampSys.update(world);

      final stamps = world.getResource<StampsResource>()!;
      // 电池实体只生成 VoltageSourceStamp，电阻实体生成 NodeStamp。
      expect(stamps.voltageStamps.length, 1);
      expect(stamps.nodeStamps.length, 1);
    });

    test('T-5: EcsWorld query returns correct entity count', () {
      factory.createFromYaml('battery', {'voltage': 5.0}, x: 0.0, y: 0.0);
      factory.createFromYaml('resistor', {'resistance': 10.0}, x: 10.0, y: 0.0);
      factory.createFromYaml('switch', {'isOpen': true}, x: 20.0, y: 0.0);

      final allEntities = world.query1<PositionComponent>();
      expect(allEntities.length, 3);

      final resistors = world.query1<ResistanceComponent>();
      expect(resistors.length, 3); // battery + resistor + switch
    });

    test('T-6: 阶段化调度 + MnaSystem 跑通 tick 不报错', () {
      factory.createFromYaml('battery', {'voltage': 9.0}, x: 0, y: 0);
      factory.createFromYaml('resistor', {'resistance': 10.0}, x: 50, y: 0);

      world.setResource<EventQueueResource>(EventQueueResource());
      final overload = OverloadCheckSystem();
      final driver = EcsSystemDriver(
        world: world,
        systems: [
          ConnectionSystem(),
          StampSystem(),
          MnaSystem(),
          GaussSolveSystem(),
          overload,
          EventApplySystem(),
        ],
      );

      expect(() => driver.tick(), returnsNormally);
      expect(driver.errors, isEmpty);

      final result = world.getResource<SolveResultResource>();
      expect(result, isNotNull);
    });

    test('T-7: EventBus generic pub-sub works independently', () {
      final bus = EventBus<String>();
      final received = <String>[];

      bus.subscribe((msg) => received.add(msg));
      bus.emit('hello');

      expect(received, ['hello']);
    });
  });
}
