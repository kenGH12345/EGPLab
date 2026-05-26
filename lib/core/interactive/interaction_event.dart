import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'element_id.dart';
import 'gesture_kind.dart';

/// Base class for all structured interaction events.
/// Replaces the legacy String-based `dispatchInteraction(action, target, payload)` protocol
/// with compile-time type-safe event types.
@immutable
abstract class InteractionEvent {
  final ElementId target;
  final GestureKind gesture;
  final Offset screenPosition;
  final Map<String, Object?> metadata;

  const InteractionEvent({
    required this.target,
    required this.gesture,
    required this.screenPosition,
    this.metadata = const {},
  });
}

/// Single tap / click on an interactive element.
class TapEvent extends InteractionEvent {
  const TapEvent({
    required super.target,
    required super.screenPosition,
    super.metadata,
  }) : super(gesture: GestureKind.tap);
}

/// Drag gesture started on an element.
class DragStartEvent extends InteractionEvent {
  /// Position in the domain's coordinate space (after CoordinateSpace transformation).
  final Offset localPosition;

  const DragStartEvent({
    required super.target,
    required super.screenPosition,
    required this.localPosition,
    super.metadata,
  }) : super(gesture: GestureKind.dragStart);
}

/// Drag gesture updated while pointer is moving.
class DragUpdateEvent extends InteractionEvent {
  /// Position in the domain's coordinate space.
  final Offset localPosition;

  /// Delta between this update and the previous one, in coordinate space.
  final Offset delta;

  const DragUpdateEvent({
    required super.target,
    required super.screenPosition,
    required this.localPosition,
    required this.delta,
    super.metadata,
  }) : super(gesture: GestureKind.dragUpdate);
}

/// Drag gesture ended (pointer lifted or cancelled).
class DragEndEvent extends InteractionEvent {
  /// Final position in the domain's coordinate space.
  final Offset localPosition;

  const DragEndEvent({
    required super.target,
    required super.screenPosition,
    required this.localPosition,
    super.metadata,
  }) : super(gesture: GestureKind.dragEnd);
}

/// Hover enter or exit on an element.
class HoverEvent extends InteractionEvent {
  final bool isEnter;

  const HoverEvent({
    required super.target,
    required super.screenPosition,
    required this.isEnter,
    super.metadata,
  }) : super(
          gesture: isEnter ? GestureKind.hoverEnter : GestureKind.hoverExit,
        );
}
