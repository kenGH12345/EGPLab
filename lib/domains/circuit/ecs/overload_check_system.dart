import '../../../core/ecs/event_queue_resource.dart';
import '../../../core/ecs/ecs_system.dart';
import '../../../core/ecs/ecs_world.dart';
import '../../../core/contracts/events.dart';
import 'circuit_ecs_components.dart';
import 'gauss_solve_system.dart';

/// 过载检测系统 —— 检查含额定功率的实体是否超过安全阈值。
///
/// 这是现有 OverloadBulbRule 的 ECS 化版本。
/// 每 tick 遍历所有含 [BurnoutComponent] + [RatedPowerComponent] 的实体，
/// 若实际功率超过额定功率的 1.5 倍，则生成烧毁事件。
///
/// 事件由 [EventApplySystem] 消费，修改对应实体的 BurnoutComponent 状态。
class OverloadCheckSystem extends EcsSystem {
  /// 过载阈值倍数。
  /// 实际功率超过 额定功率 × 此倍数 时判定为烧毁。
  static const double overloadThreshold = 1.5;

  /// 本 tick 生成的反应事件列表。
  final List<ReactionEvent> events = [];

  /// 实体 ID → 求解后实际功率（W）的映射。
  /// 优先级：手动通过 [setPowerResults] 注入的值 > [SolveResultResource] 自动读取。
  final Map<int, double> perEntityPower = {};

  @override
  SystemStage get stage => SystemStage.postProcess;

  @override
  Set<String> get after => {'LightingStateSystem'};

  @override
  void update(EcsWorld world, {double dt = 0.0}) {
    events.clear();

    // 若外部未注入功率，自动从 [SolveResultResource] 读取 perComponent.power。
    if (perEntityPower.isEmpty && world is EcsResource) {
      final solveResult = world.getResource<SolveResultResource>();
      if (solveResult != null) {
        for (final entry in solveResult.perComponent.entries) {
          perEntityPower[entry.key] = entry.value.power.abs();
        }
      }
    }

    // 联合查询：必须同时包含 BurnoutComponent 和 RatedPowerComponent。
    for (final (id, burnout, rated)
        in world.query2<BurnoutComponent, RatedPowerComponent>()) {
      // 已烧毁的实体不再重复检测。
      if (burnout.destroyed) continue;

      // 额定功率无效时跳过。
      if (rated.ratedPower <= 0) continue;

      // 获取实际功率（来自求解结果）。
      final actualPower = perEntityPower[id];
      if (actualPower == null) continue;

      // 计算阈值并判定。
      final threshold = rated.ratedPower * overloadThreshold;
      if (actualPower <= threshold) continue;

      // 生成烧毁注释事件（用于 UI 显示）。
      events.add(
        AnnotateEvent(
          sourceRuleId: 'ecs/overload-check',
          targetId: id.toString(),
          annotation: {
            'destroyed': true,
            'reason': '过载烧毁',
            'actualPower': actualPower,
            'ratedPower': rated.ratedPower,
          },
        ),
      );

      // 生成状态突变事件（修改组件数据）。
      events.add(
        MutateEvent(
          sourceRuleId: 'ecs/overload-check',
          targetId: id.toString(),
          mutation: {
            'destroyed': true,
            'resistance': double.infinity,
            'actualPower': actualPower,
          },
          reason:
              '实际功率 ${actualPower.toStringAsFixed(2)}W '
              '超过额定功率 ${rated.ratedPower.toStringAsFixed(2)}W 的 $overloadThreshold 倍',
        ),
      );
    }

    if (world is EcsResource) {
      world.getResource<EventQueueResource>()?.enqueueAll(events);
    }
  }

  /// 手动注入实体功率映射（可选）。
  /// 调用后下次 [update] 不会从 [SolveResultResource] 再次自动读取，
  /// 直到 [perEntityPower] 被 [clearManualPowers] 清空。
  void setPowerResults(Map<int, double> powers) {
    perEntityPower
      ..clear()
      ..addAll(powers);
  }

  /// 清除手动注入的功率，让下个 tick 自动从 SolveResultResource 读取。
  void clearManualPowers() {
    perEntityPower.clear();
  }
}
