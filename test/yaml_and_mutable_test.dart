import 'package:flutter_test/flutter_test.dart';
import 'package:egplab/core/ecs/ecs_index.dart';
import 'package:egplab/domains/circuit/ecs/circuit_ecs_index.dart';
import 'support/test_yaml_warmup.dart';

/// 验证 YAML 配置化引擎与 mutable 状态组件这两组改造的端到端正确性。
void main() {
  setUpAll(() {
    ensureFactoryWarmed();
  });

  group('YAML 配置化（C 项）', () {
    test('T-11.1: 纯 YAML 新元件 LED 无需 Dart 改动即可创建', () {
      final world = EcsResourceWorld();
      final factory = YamlToEcsFactory(world);

      final id = factory.createFromYaml(
        'led',
        {'resistance': 80.0, 'ratedPower': 0.05},
        x: 11.0,
        y: 22.0,
      );

      final entity = world.getEntity(id)!;
      // 关键组件必须齐全：6 类（Position 由工厂注入）。
      expect(entity.has<PositionComponent>(), isTrue);
      expect(entity.has<ResistanceComponent>(), isTrue);
      expect(entity.has<RatedPowerComponent>(), isTrue);
      expect(entity.has<BurnoutComponent>(), isTrue);
      expect(entity.has<VisualComponent>(), isTrue);
      // 端口数量为 2（anode + cathode）。
      expect(entity.getAll<PortComponent>().length, 2);

      // overrides 生效：运行时 props 中的值覆盖了 YAML 默认值。
      expect(entity.get<ResistanceComponent>()!.resistance, 80.0);
      expect(entity.get<RatedPowerComponent>()!.ratedPower, 0.05);
      expect(entity.get<PositionComponent>()!.x, 11.0);
    });

    test('T-11.2: LED 的 anode 端口方向解析为 input', () {
      final world = EcsResourceWorld();
      final factory = YamlToEcsFactory(world);

      final id = factory.createFromYaml('led', const {});
      final ports = world.getEntity(id)!.getAll<PortComponent>();
      final anode = ports.firstWhere((p) => p.key == 'anode');
      final cathode = ports.firstWhere((p) => p.key == 'cathode');

      // YAML 中 direction: input 必须被解析为枚举值。
      expect(anode.direction.name, 'input');
      expect(cathode.direction.name, 'output');
    });

    test('T-12.1: burnt-bulb 别名与 burnt_bulb 行为一致', () {
      final world = EcsResourceWorld();
      final factory = YamlToEcsFactory(world);

      final id1 = factory.createFromYaml('burnt_bulb', const {});
      final id2 = factory.createFromYaml('burnt-bulb', const {});

      final e1 = world.getEntity(id1)!;
      final e2 = world.getEntity(id2)!;

      // 两个别名应产出同样的组件结构。
      expect(e1.componentTypes.toSet(), e2.componentTypes.toSet());
      expect(e1.get<BurnoutComponent>()!.destroyed, isTrue);
      expect(e2.get<BurnoutComponent>()!.destroyed, isTrue);
    });
  });

  group('Immutable 状态组件（B 项）', () {
    test('T-13.1: SwitchComponent 通过 copyWith 生成新快照', () {
      const s = SwitchComponent(isOpen: true);
      expect(s.isOpen, isTrue);

      final next = s.copyWith(isOpen: false);
      expect(next.isOpen, isFalse);
      expect(identical(s, next), isFalse);
    });

    test('T-13.2: BurnoutComponent 通过 copyWith 生成新快照', () {
      const b = BurnoutComponent();
      expect(b.destroyed, isFalse);
      expect(b.actualPower, isNull);

      final next = b.copyWith(destroyed: true, actualPower: 12.5);
      expect(next.destroyed, isTrue);
      expect(next.actualPower, 12.5);
      expect(identical(b, next), isFalse);
    });

    test('T-13.3: toggleSwitch 替换为新的组件实例', () {
      final world = EcsResourceWorld();
      final factory = YamlToEcsFactory(world);
      final id = factory.createFromYaml('switch', {'isOpen': true});

      final entity = world.getEntity(id)!;
      final before = entity.get<SwitchComponent>()!;
      expect(before.isOpen, isTrue);

      world.replaceComponent<SwitchComponent>(
        id,
        before.copyWith(isOpen: !before.isOpen),
      );

      final after = entity.get<SwitchComponent>()!;
      expect(identical(before, after), isFalse);
      expect(after.isOpen, isFalse);
    });

    test(
      'T-13.4: EventApplySystem 通过 EventQueueResource 替换 BurnoutComponent',
      () {
        final world = EcsResourceWorld();
        world.setResource<EventQueueResource>(EventQueueResource());
        final factory = YamlToEcsFactory(world);
        final bulbId = factory.createFromYaml('bulb', {
          'resistance': 22.0,
          'ratedPower': 0.5,
        });

        final overload = OverloadCheckSystem();
        final apply = EventApplySystem();

        // 注入超额功率，让 OverloadCheckSystem 生成事件。
        overload.setPowerResults({bulbId: 2200.0});
        overload.update(world);
        expect(world.getResource<EventQueueResource>()!.isEmpty, isFalse);

        final burnoutBefore = world.getEntity(bulbId)!.get<BurnoutComponent>()!;
        apply.update(world);
        final burnoutAfter = world.getEntity(bulbId)!.get<BurnoutComponent>()!;

        expect(identical(burnoutBefore, burnoutAfter), isFalse);
        expect(burnoutAfter.destroyed, isTrue);
        expect(burnoutAfter.actualPower, 2200.0);
        expect(world.getResource<EventQueueResource>()!.isEmpty, isTrue);
        expect(apply.appliedCount, 1);
      },
    );
  });
}
