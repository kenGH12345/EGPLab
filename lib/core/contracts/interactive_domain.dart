import '../ecs/ecs_index.dart';

abstract interface class IInteractiveDomain {
  bool dispatchInteraction(
    EcsWorld world,
    String action, {
    int? target,
    Map<String, Object?> payload = const {},
  });

  Map<String, Object?> snapshotResult(EcsWorld world);
}
