import 'package:flutter_test/flutter_test.dart';
import 'package:egplab/core/ecs/ecs_index.dart';
import 'package:egplab/core/contracts/port.dart' show PortDirection;
import 'package:egplab/core/contracts/events.dart';
import 'package:egplab/domains/circuit/ecs/circuit_ecs_index.dart';
import 'support/test_yaml_warmup.dart';

/// ECS 核心功能测试 —— 验证组件组合、实体管理和系统执行。
void main() {
  setUpAll(() {
    // 测试环境不走 main()，需要手动 warmUp 工厂以便后续测试若用到 YAML 创建实体不会抛 StateError。
    ensureFactoryWarmed();
  });

  group('ECS 核心功能', () {
    late EcsResourceWorld world;

    setUp(() {
      world = EcsResourceWorld();
    });

    test('T-1: battery 实体包含 VoltageSource + Resistance + 2xPort', () {
      final entity = world.spawn([
        const VoltageSourceComponent(voltage: 9.0, internalResistance: 0.001),
        const ResistanceComponent(resistance: 0.001),
        const PortComponent(key: 'positive', direction: PortDirection.output),
        const PortComponent(key: 'negative', direction: PortDirection.output),
      ]);

      expect(entity.has<VoltageSourceComponent>(), isTrue);
      expect(entity.has<ResistanceComponent>(), isTrue);
      expect(entity.has<PortComponent>(), isTrue);

      final voltage = entity.get<VoltageSourceComponent>()!;
      expect(voltage.voltage, 9.0);
      expect(voltage.internalResistance, 0.001);
    });

    test('T-2: bulb 实体包含 Resistance + RatedPower + Burnout', () {
      final bulb = world.spawn([
        const ResistanceComponent(resistance: 10.0),
        const RatedPowerComponent(ratedPower: 0.5),
        BurnoutComponent(destroyed: true, actualPower: 10.0),
      ]);

      expect(bulb.has<ResistanceComponent>(), isTrue);
      expect(bulb.get<BurnoutComponent>()!.destroyed, isTrue);
      expect(bulb.get<RatedPowerComponent>()!.ratedPower, 0.5);
    });

    test('T-3: position + switch component corresponds to ECS components', () {
      final entity = world.spawn([
        const PositionComponent(x: 100.0, y: 200.0),
        SwitchComponent(isOpen: false),
      ]);

      expect(entity.has<PositionComponent>(), isTrue);
      expect(entity.get<PositionComponent>()!.x, 100.0);
      expect(entity.get<PositionComponent>()!.y, 200.0);
    });

    test('T-4: query2 返回同时含 Resistance 和 Burnout 的实体', () {
      world.spawn([
        const ResistanceComponent(resistance: 10.0),
        BurnoutComponent(destroyed: false),
      ]);
      world.spawn([const ResistanceComponent(resistance: 5.0)]); // 无 Burnout

      final results = world.query2<ResistanceComponent, BurnoutComponent>();
      expect(results.length, 1);
      expect(results.first.$2.resistance, 10.0);
    });

    test('T-5: query2 筛选 Burnout + RatedPower 实体', () {
      world.spawn([
        BurnoutComponent(destroyed: true, actualPower: 5.0),
        const RatedPowerComponent(ratedPower: 1.0),
      ]);

      final results = world.query2<BurnoutComponent, RatedPowerComponent>();
      expect(results.length, 1);
    });

    test('T-6: switch open 时 StampSystem 跳过该电阻 stamp（视为开路）', () {
      world.spawn([
        const ResistanceComponent(resistance: 0.001),
        SwitchComponent(isOpen: true),
        const PortComponent(key: 'a'),
        const PortComponent(key: 'b'),
      ]);

      final stampSys = StampSystem();
      stampSys.update(world);

      final stamps = world.getResource<StampsResource>()!;
      // 开关断开 → 等效无穷大电阻 → 不贡献 NodeStamp。
      expect(stamps.nodeStamps, isEmpty);
    });

    test('T-8: OverloadCheckSystem 生成烧毁事件并写入 EventQueueResource', () {
      world.setResource<EventQueueResource>(EventQueueResource());
      final bulb = world.spawn([
        const ResistanceComponent(resistance: 22.0),
        const RatedPowerComponent(ratedPower: 0.5),
        BurnoutComponent(destroyed: false),
      ]);

      final overload = OverloadCheckSystem();
      overload.setPowerResults({bulb.id: 2200.0});
      overload.update(world);

      // OverloadCheckSystem 生成事件但不直接修改组件 — 事件由 EventApplySystem 消费。
      expect(overload.events.length, greaterThanOrEqualTo(1));
      expect(
        overload.events.any(
          (e) => e is MutateEvent && e.targetId == bulb.id.toString(),
        ),
        isTrue,
      );

      final queue = world.getResource<EventQueueResource>()!;
      expect(queue.length, overload.events.length);
      expect(
        queue.drain().any(
          (e) => e is MutateEvent && e.targetId == bulb.id.toString(),
        ),
        isTrue,
      );
    });
  });
}
