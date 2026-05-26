import 'assembly.dart';

/// Sealed base class for all reaction events.
/// Dart 3 sealed classes enable exhaustive pattern matching.
sealed class ReactionEvent {
  final String sourceRuleId;
  final String? reason;

  const ReactionEvent({required this.sourceRuleId, this.reason});
}

/// Spawn a new component via factory data map.
final class SpawnEvent extends ReactionEvent {
  final String kind;
  final Map<String, dynamic> props;
  final ComponentAnchor? anchor;

  const SpawnEvent({
    required super.sourceRuleId,
    required this.kind,
    this.props = const {},
    this.anchor,
    super.reason,
  });
}

/// Remove an existing component from the world.
final class RemoveEvent extends ReactionEvent {
  final String targetId;

  const RemoveEvent({
    required super.sourceRuleId,
    required this.targetId,
    super.reason,
  });
}

/// Mutate component properties (non-destructive update).
final class MutateEvent extends ReactionEvent {
  final String targetId;
  final Map<String, dynamic> mutation;

  const MutateEvent({
    required super.sourceRuleId,
    required this.targetId,
    required this.mutation,
    super.reason,
  });
}

/// Annotate a component with UI hints or metadata (does not change behavior).
final class AnnotateEvent extends ReactionEvent {
  final String targetId;
  final Map<String, dynamic> annotation;

  const AnnotateEvent({
    required super.sourceRuleId,
    required this.targetId,
    required this.annotation,
    super.reason,
  });
}
