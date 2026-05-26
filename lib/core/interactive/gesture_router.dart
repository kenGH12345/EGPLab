import 'package:flutter/painting.dart';
import 'coordinate_space.dart';
import 'gesture_kind.dart';
import 'interaction_event.dart';
import 'interactive_element.dart';
import 'interactive_element_protocol.dart';

/// Routes raw screen-space gestures to interactive elements.
///
/// Lifecycle:
/// 1. Receive gesture + screen coordinates from GestureDetector
/// 2. Query InteractiveElementProtocol for current-frame elements
/// 3. Transform screen coordinates → domain coordinate space
/// 4. Hit test against each element's hitBox
/// 5. Build structured InteractionEvent and emit via [onEvent]
class GestureRouter {
  final InteractiveElementProtocol? elementSource;
  CoordinateSpace coordinateSpace;
  void Function(InteractionEvent event, InteractiveElement element)? onEvent;
  InteractiveElement? _hoveredElement;

  GestureRouter({
    this.elementSource,
    this.coordinateSpace = const ScreenCoordinateSpace(),
    this.onEvent,
  });

  /// Main entry point. Requires [elementSource] to be non-null.
  void route({
    required GestureKind gesture,
    required Offset screenPosition,
    Offset? delta,
    Offset? localPosition,
    bool? isEnter,
  }) {
    if (elementSource == null || onEvent == null) return;
    routeFromElements(
      elements: elementSource!.discoverInteractiveElements(),
      gesture: gesture,
      screenPosition: screenPosition,
      delta: delta,
      localPosition: localPosition,
      isEnter: isEnter,
    );
  }

  /// Entry point when elements are passed externally (e.g. updated per frame).
  InteractiveElement? routeFromElements({
    required List<InteractiveElement> elements,
    required GestureKind gesture,
    required Offset screenPosition,
    Offset? delta,
    Offset? localPosition,
    bool? isEnter,
  }) {
    final spacePosition = coordinateSpace.screenToSpace(screenPosition);
    final hit = hitTestElements(
      elements: elements,
      gesture: gesture,
      screenPosition: screenPosition,
    );

    if (gesture == GestureKind.hoverEnter) {
      _routeHover(
        hit: hit,
        screenPosition: screenPosition,
        spacePosition: spacePosition,
        localPosition: localPosition,
      );
      return hit;
    }

    if (hit == null) return null;

    routeToElement(
      element: hit,
      gesture: gesture,
      screenPosition: screenPosition,
      localPosition: localPosition,
      delta: delta,
      isEnter: isEnter,
    );
    return hit;
  }

  InteractiveElement? hitTestElements({
    required List<InteractiveElement> elements,
    required GestureKind gesture,
    required Offset screenPosition,
  }) {
    final spacePosition = coordinateSpace.screenToSpace(screenPosition);

    return elements
        .where((e) =>
            e.supportedGestures.contains(gesture) &&
            coordinateSpace.hitTest(spacePosition, e.hitBox))
        .lastOrNull;
  }

  void routeToElement({
    required InteractiveElement element,
    required GestureKind gesture,
    required Offset screenPosition,
    Offset? delta,
    Offset? localPosition,
    bool? isEnter,
  }) {
    if (!element.supportedGestures.contains(gesture)) return;

    final spacePosition = coordinateSpace.screenToSpace(screenPosition);
    final event = _buildEvent(
      gesture: gesture,
      target: element,
      screenPosition: screenPosition,
      spacePosition: spacePosition,
      localPosition: localPosition ?? spacePosition,
      delta: delta,
      isEnter: isEnter,
    );

    if (event != null && onEvent != null) {
      onEvent!(event, element);
    }
  }

  void clearHover({required Offset screenPosition}) {
    final previous = _hoveredElement;
    if (previous == null) return;
    _hoveredElement = null;
    routeToElement(
      element: previous,
      gesture: GestureKind.hoverExit,
      screenPosition: screenPosition,
      isEnter: false,
    );
  }

  void _routeHover({
    required InteractiveElement? hit,
    required Offset screenPosition,
    required Offset spacePosition,
    Offset? localPosition,
  }) {
    final previous = _hoveredElement;
    if (previous == hit) return;

    if (previous != null) {
      final exitEvent = _buildEvent(
        gesture: GestureKind.hoverExit,
        target: previous,
        screenPosition: screenPosition,
        spacePosition: spacePosition,
        localPosition: localPosition,
        isEnter: false,
      );
      if (exitEvent != null && onEvent != null) {
        onEvent!(exitEvent, previous);
      }
    }

    _hoveredElement = hit;
    if (hit == null) return;

    final enterEvent = _buildEvent(
      gesture: GestureKind.hoverEnter,
      target: hit,
      screenPosition: screenPosition,
      spacePosition: spacePosition,
      localPosition: localPosition,
      isEnter: true,
    );
    if (enterEvent != null && onEvent != null) {
      onEvent!(enterEvent, hit);
    }
  }

  InteractionEvent? _buildEvent({
    required GestureKind gesture,
    required InteractiveElement target,
    required Offset screenPosition,
    required Offset spacePosition,
    Offset? localPosition,
    Offset? delta,
    bool? isEnter,
  }) {
    switch (gesture) {
      case GestureKind.tap:
        return TapEvent(
          target: target.id,
          screenPosition: screenPosition,
          metadata: target.metadata,
        );
      case GestureKind.dragStart:
        return DragStartEvent(
          target: target.id,
          screenPosition: screenPosition,
          localPosition: localPosition ?? spacePosition,
          metadata: target.metadata,
        );
      case GestureKind.dragUpdate:
        return DragUpdateEvent(
          target: target.id,
          screenPosition: screenPosition,
          localPosition: localPosition ?? spacePosition,
          delta: delta ?? Offset.zero,
          metadata: target.metadata,
        );
      case GestureKind.dragEnd:
        return DragEndEvent(
          target: target.id,
          screenPosition: screenPosition,
          localPosition: localPosition ?? spacePosition,
          metadata: target.metadata,
        );
      case GestureKind.hoverEnter:
        return HoverEvent(
          target: target.id,
          screenPosition: screenPosition,
          isEnter: true,
          metadata: target.metadata,
        );
      case GestureKind.hoverExit:
        return HoverEvent(
          target: target.id,
          screenPosition: screenPosition,
          isEnter: false,
          metadata: target.metadata,
        );
      case GestureKind.longPress:
        // Long press currently maps to tap semantics; can be extended later.
        return TapEvent(
          target: target.id,
          screenPosition: screenPosition,
          metadata: target.metadata,
        );
    }
  }
}
