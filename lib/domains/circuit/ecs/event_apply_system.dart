import '../../../core/contracts/events.dart';
import '../../../core/ecs/event_queue_resource.dart';
import '../../../core/ecs/ecs_system.dart';
import '../../../core/ecs/ecs_world.dart';
import 'circuit_ecs_components.dart';

/// 事件应用系统 —— 把上游 system 生成的 [ReactionEvent] 应用到 ECS 实体上。
///
/// 阶段：[SystemStage.postProcess]，必须在 OverloadCheckSystem 之后执行。
class EventApplySystem extends EcsSystem {
  int appliedCount = 0;

  @override
  SystemStage get stage => SystemStage.postProcess;

  @override
  Set<String> get after => {'OverloadCheckSystem'};

  @override
  void update(EcsWorld world, {double dt = 0.0}) {
    appliedCount = 0;
    if (world is! EcsResource) return;

    final queue = world.getResource<EventQueueResource>();
    if (queue == null || queue.isEmpty) return;

    for (final event in queue.drain()) {
      if (event is! MutateEvent) continue;

      final entityId = int.tryParse(event.targetId);
      if (entityId == null) continue;
      final entity = world.getEntity(entityId);
      if (entity == null) continue;

      if (event.mutation['destroyed'] == true) {
        final actualPower = (event.mutation['actualPower'] as num?)?.toDouble();
        final burnout = entity.get<BurnoutComponent>();
        world.replaceComponent<BurnoutComponent>(
          entityId,
          burnout == null
              ? BurnoutComponent(destroyed: true, actualPower: actualPower)
              : burnout.copyWith(destroyed: true, actualPower: actualPower),
        );
        appliedCount++;
      }
    }
  }
}
