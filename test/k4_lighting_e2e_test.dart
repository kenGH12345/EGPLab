// K-4 LightingState e2e 测试 (with_overload.json)。
//
// 验收标准：
// AC-K-4-1: tick 1 → 灯泡 LightingStateComponent.state = overload
// AC-K-4-2: tick N（OverloadCheckSystem 触发烧毁后）→ state = destroyed
// AC-K-4-3: 测试运行时间 < 500ms
//
// 端到端验证 yaml schema → AssemblySpec → ECS 装配 → SolveResult →
// LightingStateSystem → LightingStateComponent 写回 实体 全管道无断裂。

import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:egplab/core/services/domain_router.dart';
import 'package:egplab/core/services/experiment_library_loader.dart';
import 'package:egplab/domains/circuit/circuit_domain.dart';
import 'package:egplab/domains/circuit/ecs/circuit_ecs_index.dart';
import 'package:egplab/providers/experiment_provider.dart';
import 'support/test_yaml_warmup.dart';

void main() {
  setUpAll(ensureFactoryWarmed);

  setUp(() {
    DomainRouter.instance.clear();
    DomainRouter.instance.register(CircuitDomain());
  });

  test('K-4 e2e: with_overload.json → 灯泡进入 overload → destroyed', () async {
    final stopwatch = Stopwatch()..start();

    // 1. 从磁盘读取 yaml schema 文件（绕过 rootBundle，让纯 unit test 也能跑）。
    final jsonStr = await File(
      'assets/experiments/with_overload.json',
    ).readAsString();
    final spec = ExperimentLibraryLoader.parseFromJsonString(jsonStr);
    expect(spec.domain, 'circuit');
    expect(
      spec.components.length,
      2,
      reason: 'with_overload.json 应有 2 个元件（battery + bulb）',
    );

    // 2. 装配到 ExperimentProvider。
    final provider = ExperimentProvider();
    provider.loadAssembly(spec);
    expect(
      provider.lastValidation.isValid,
      isTrue,
      reason: '校验失败: ${provider.lastValidation.errors}',
    );
    expect(provider.hasWorld, isTrue);

    final world = provider.world;

    // 3. 找到灯泡实体（含 RatedPowerComponent + BurnoutComponent）。
    final bulbIds = <int>[];
    for (final (id, _, _)
        in world.query2<RatedPowerComponent, BurnoutComponent>()) {
      bulbIds.add(id);
    }
    expect(bulbIds.length, 1, reason: '应有 1 个 bulb 实体');
    final bulbId = bulbIds.first;

    // 4. tick 1：求解 + LightingStateSystem 写态。
    provider.tick();

    final lighting1 = world.getEntity(bulbId)!.get<LightingStateComponent>();
    expect(
      lighting1,
      isNotNull,
      reason: 'AC-K-4-1: LightingStateComponent 应该被首 tick 写入',
    );
    // 9V/10Ω = 0.81A，功率 ≈ 8.1W >> 额定 0.5W → overload 或更高
    expect(
      lighting1!.state == LightingState.overload ||
          lighting1.state == LightingState.destroyed,
      isTrue,
      reason:
          'AC-K-4-1: 首 tick 应进入 overload 或 destroyed（直接烧毁），实际 = ${lighting1.state}',
    );

    // 5. tick 多次：OverloadCheckSystem → EventApplySystem → BurnoutComponent.destroyed = true
    //    → LightingStateSystem 下一帧应观察到 destroyed 态。
    for (int i = 0; i < 5; i++) {
      provider.tick();
    }
    final lightingN = world.getEntity(bulbId)!.get<LightingStateComponent>();
    expect(
      lightingN!.state,
      LightingState.destroyed,
      reason: 'AC-K-4-2: 多 tick 后应进入 destroyed 态',
    );

    // 6. AC-K-4-3：运行时间 < 500ms
    stopwatch.stop();
    expect(
      stopwatch.elapsedMilliseconds,
      lessThan(500),
      reason:
          'AC-K-4-3: e2e 测试应在 500ms 内完成，实际 ${stopwatch.elapsedMilliseconds}ms',
    );
  });

  test('K-4 e2e: parallel_bulbs.json → 两个灯泡都是 normal 态（额定匹配）', () async {
    final jsonStr = await File(
      'assets/experiments/parallel_bulbs.json',
    ).readAsString();
    final spec = ExperimentLibraryLoader.parseFromJsonString(jsonStr);
    final provider = ExperimentProvider();
    provider.loadAssembly(spec);
    expect(provider.lastValidation.isValid, isTrue);

    provider.tick();

    var bulbCount = 0;
    var normalCount = 0;
    for (final (id, _, _)
        in provider.world.query2<RatedPowerComponent, BurnoutComponent>()) {
      bulbCount++;
      final lighting = provider.world
          .getEntity(id)!
          .get<LightingStateComponent>();
      expect(lighting, isNotNull);
      if (lighting!.state == LightingState.normal) normalCount++;
    }
    expect(bulbCount, 2);
    expect(normalCount, 2, reason: '并联两灯泡功率匹配额定值，应都是 normal 态');
  });
}
