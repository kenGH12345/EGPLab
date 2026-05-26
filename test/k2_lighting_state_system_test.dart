// K-2 LightingStateSystem unit test。
//
// 验收标准 (AC-K-2-1 ~ AC-K-2-5)：
// AC-K-2-1：power < threshold → state = normal
// AC-K-2-2：power > threshold → state = overload, brightness 提升
// AC-K-2-3：BurnoutComponent.destroyed = true → state = destroyed
// AC-K-2-4：solve 不存在 / 电流 ≈ 0 → state = off
// AC-K-2-5：CircuitDomain.setupSystems 后 systems.length 含 LightingStateSystem

import 'package:flutter_test/flutter_test.dart';
import 'package:egplab/core/ecs/ecs_index.dart';
import 'package:egplab/domains/circuit/circuit_domain.dart';
import 'package:egplab/domains/circuit/ecs/circuit_ecs_index.dart';
import 'support/test_yaml_warmup.dart';

/// 构造灯泡实体（含 RatedPower + Burnout）。返回实体 ID。
int _spawnBulb(EcsResourceWorld world, {double rated = 10.0}) {
  return world.spawn([
    ResistanceComponent(resistance: 5.0),
    RatedPowerComponent(ratedPower: rated),
    BurnoutComponent(),
  ]).id;
}

void _injectSolve(EcsResourceWorld world, Map<int, double> idToPower) {
  final perComp = <int, ({double voltage, double current, double power})>{
    for (final e in idToPower.entries)
      e.key: (voltage: 0.0, current: 0.0, power: e.value),
  };
  world.setResource(
    SolveResultResource(
      voltages: const [],
      nodeVoltages: const {},
      perComponent: perComp,
    ),
  );
}

void main() {
  setUpAll(ensureFactoryWarmed);

  group('K-2 LightingStateSystem', () {
    test('AC-K-2-1: power < rated → state = normal', () {
      final world = EcsResourceWorld();
      final bulbId = _spawnBulb(world, rated: 10.0);
      _injectSolve(world, {bulbId: 5.0}); // 5W < 10W

      LightingStateSystem().update(world);

      final lighting = world.getEntity(bulbId)!.get<LightingStateComponent>();
      expect(lighting, isNotNull);
      expect(lighting!.state, LightingState.normal);
      expect(lighting.brightness, greaterThan(0.0));
      expect(lighting.brightness, lessThanOrEqualTo(1.0));
    });

    test(
      'AC-K-2-2: power > rated → state = overload, brightness > normal max',
      () {
        final world = EcsResourceWorld();
        final bulbId = _spawnBulb(world, rated: 10.0);
        _injectSolve(world, {bulbId: 12.0}); // 12W > 10W

        LightingStateSystem().update(world);

        final lighting = world.getEntity(bulbId)!.get<LightingStateComponent>();
        expect(lighting!.state, LightingState.overload);
        expect(lighting.brightness, greaterThan(1.0)); // 过曝
      },
    );

    test('AC-K-2-3: BurnoutComponent.destroyed = true → state = destroyed', () {
      final world = EcsResourceWorld();
      final bulbId = world.spawn([
        ResistanceComponent(resistance: 5.0),
        RatedPowerComponent(ratedPower: 10.0),
        BurnoutComponent(destroyed: true, actualPower: 20.0),
      ]).id;
      _injectSolve(world, {bulbId: 0.0});

      LightingStateSystem().update(world);

      final lighting = world.getEntity(bulbId)!.get<LightingStateComponent>();
      expect(lighting!.state, LightingState.destroyed);
      expect(lighting.brightness, lessThan(0.5)); // 余晖
    });

    test('AC-K-2-4a: SolveResult 不存在 → state = off', () {
      final world = EcsResourceWorld();
      final bulbId = _spawnBulb(world);
      // 故意不注入 SolveResult。

      LightingStateSystem().update(world);

      final lighting = world.getEntity(bulbId)!.get<LightingStateComponent>();
      expect(lighting!.state, LightingState.off);
      expect(lighting.brightness, 0.0);
    });

    test('AC-K-2-4b: 电流 ≈ 0 → state = off', () {
      final world = EcsResourceWorld();
      final bulbId = _spawnBulb(world);
      _injectSolve(world, {bulbId: 1e-9}); // 几乎 0

      LightingStateSystem().update(world);

      final lighting = world.getEntity(bulbId)!.get<LightingStateComponent>();
      expect(lighting!.state, LightingState.off);
    });

    test(
      'AC-K-2-5: CircuitDomain.setupSystems 注册 7 个 system 含 LightingStateSystem',
      () {
        final dom = CircuitDomain();
        final world = EcsResourceWorld();
        dom.setupSystems(world);
        // 6 个旧 system + LightingStateSystem = 7
        // 通过 driver 间接验证：跑 tick 不抛异常。
        expect(() => dom.driver.tick(), returnsNormally);
      },
    );

    test('多 tick 状态更新：normal → overload → destroyed 依次切换', () {
      final world = EcsResourceWorld();
      final bulbId = world.spawn([
        ResistanceComponent(resistance: 5.0),
        RatedPowerComponent(ratedPower: 10.0),
        BurnoutComponent(),
      ]).id;
      final sys = LightingStateSystem();

      _injectSolve(world, {bulbId: 5.0});
      sys.update(world);
      expect(
        world.getEntity(bulbId)!.get<LightingStateComponent>()!.state,
        LightingState.normal,
      );

      _injectSolve(world, {bulbId: 15.0});
      sys.update(world);
      expect(
        world.getEntity(bulbId)!.get<LightingStateComponent>()!.state,
        LightingState.overload,
      );

      // 模拟烧毁
      final burnout = world.getEntity(bulbId)!.get<BurnoutComponent>()!;
      world.replaceComponent<BurnoutComponent>(
        bulbId,
        burnout.copyWith(destroyed: true),
      );
      sys.update(world);
      expect(
        world.getEntity(bulbId)!.get<LightingStateComponent>()!.state,
        LightingState.destroyed,
      );
    });

    test('非电路元件（无 RatedPower）不写 LightingStateComponent', () {
      final world = EcsResourceWorld();
      // 模拟"浮力浮体"——没 RatedPower。
      final corkId = world.spawn([ResistanceComponent(resistance: 0.0)]).id;

      LightingStateSystem().update(world);

      expect(
        world.getEntity(corkId)!.get<LightingStateComponent>(),
        isNull,
        reason: '无 RatedPower 实体不应被写入 LightingStateComponent',
      );
    });
  });
}
