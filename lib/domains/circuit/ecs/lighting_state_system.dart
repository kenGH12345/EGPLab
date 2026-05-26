import '../../../core/ecs/ecs_system.dart';
import '../../../core/ecs/ecs_world.dart';
import 'circuit_ecs_components.dart';
import 'gauss_solve_system.dart';
import 'lighting_state_component.dart';

/// 灯泡发光态视觉系统 —— 把求解功率转译为离散视觉态。
///
/// K-2 / DEC-2026-05-K-2：
/// 每 tick 遍历所有含 [RatedPowerComponent] 的实体（典型：灯泡 / LED），
/// 读取 [SolveResultResource] 中对应实体的实际功率 + [BurnoutComponent] 烧毁状态，
/// 写出 [LightingStateComponent]：
///
/// 优先级：destroyed > overload > normal > off
/// - destroyed：BurnoutComponent.destroyed = true
/// - overload：实际功率 > 额定功率 1.0×（尚未烧毁）
/// - normal：0 < 实际功率 ≤ 额定功率 1.0×
/// - off：实际功率 ≈ 0 或 SolveResult 缺失
///
/// 阶段：[SystemStage.postProcess]，与 [OverloadCheckSystem] 同阶段，
/// 顺序由 setupSystems 注册次序决定（建议放在 OverloadCheckSystem 之后，
/// 让 EventApplySystem 已经把 destroyed 写到 BurnoutComponent 上再读）。
class LightingStateSystem extends EcsSystem {
  /// 过载触发阈值（实际功率 / 额定功率）。
  /// 与 OverloadCheckSystem.overloadThreshold = 1.5 不同，
  /// 这里 1.0 是"视觉警示"阈值，1.5 才是"物理烧毁"阈值——视觉先于物理预警。
  static const double overloadVisualThreshold = 1.0;

  @override
  SystemStage get stage => SystemStage.postProcess;

  @override
  Set<String> get after => {'GaussSolveSystem'};

  @override
  void update(EcsWorld world, {double dt = 0.0}) {
    if (world is! EcsResource) return;
    final resWorld = world;
    final solve = resWorld.getResource<SolveResultResource>();

    for (final (id, rated) in world.query1<RatedPowerComponent>()) {
      final entity = world.getEntity(id);
      if (entity == null) continue;

      // 1. 计算目标态。
      final burnout = entity.get<BurnoutComponent>();
      final destroyed = burnout?.destroyed ?? false;

      LightingState target;
      double brightness;

      if (destroyed) {
        target = LightingState.destroyed;
        brightness = 0.4;
      } else {
        // SolveResult 缺失（首 tick 或求解失败）→ off。
        final perComp = solve?.perComponent[id];
        final power = perComp == null ? 0.0 : perComp.power.abs();

        if (power < 1e-6 || rated.ratedPower <= 0) {
          target = LightingState.off;
          brightness = 0.0;
        } else if (power > rated.ratedPower * overloadVisualThreshold) {
          target = LightingState.overload;
          brightness = 1.2;
        } else {
          target = LightingState.normal;
          // 归一化到 [0.4, 1.0]，让视觉变化更明显。
          brightness = 0.4 + 0.6 * (power / rated.ratedPower).clamp(0.0, 1.0);
        }
      }

      // 2. 写回 immutable 组件快照。
      final existing = entity.get<LightingStateComponent>();
      world.replaceComponent<LightingStateComponent>(
        id,
        existing == null
            ? LightingStateComponent(state: target, brightness: brightness)
            : existing.copyWith(state: target, brightness: brightness),
      );
    }
  }
}
