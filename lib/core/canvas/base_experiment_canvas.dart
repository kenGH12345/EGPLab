/// Base class for all experiment canvases — unified rendering pipeline.
library;

import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/experiment_provider.dart';
import '../../widgets/component_widget.dart';
import '../ecs/ecs_index.dart';
import '../interactive/coordinate_space.dart';
import '../interactive/gesture_kind.dart';
import '../interactive/gesture_router.dart';
import '../interactive/hover_policy.dart';
import '../interactive/interactive_element.dart';
import '../interactive/interactive_element_protocol.dart';
import 'canvas_render_config.dart';

/// Signal type for interaction events bubbling up from the canvas layer.
typedef OnInteractionCallback = void Function(String action, {int? targetEntityId, Map<String, Object?> payload});

abstract class BaseExperimentCanvas extends StatefulWidget {
  final EcsWorld world;
  final CanvasRenderConfig config;

  const BaseExperimentCanvas({
    super.key,
    required this.world,
    required this.config,
  });

  /// Painters rendered first (bottom layer). Typically CustomPaint widgets.
  @protected
  List<Widget> buildPainters(BuildContext context, ExperimentProvider provider);

  /// Per-entity positioned widgets. Default implementation uses
  /// ComponentWidget.fromEntity with PositionComponent-based placement.
  @protected
  List<Widget> buildEntityWidgets(
    BuildContext context,
    ExperimentProvider provider,
  ) {
    return provider.components.map((entity) {
      final pos = entity.get<PositionComponent>();
      if (pos == null) return const SizedBox.shrink();
      return Positioned(
        left: pos.x,
        top: pos.y,
        child: ComponentWidget.fromEntity(entity: entity),
      );
    }).toList();
  }

  /// Overlay widgets rendered last (top layer): badges, labels, TIR warnings.
  @protected
  List<Widget> buildOverlayWidgets(
    BuildContext context,
    ExperimentProvider provider,
  ) =>
      const [];

  /// Optional control panel on the right side. Return null for no panel.
  @protected
  Widget? buildControlPanel(BuildContext context, ExperimentProvider provider) =>
      null;

  /// Coordinate space for this canvas. Default is screen coordinates.
  /// Subclasses (e.g. lever) can override to declare rotated/polar spaces.
  @protected
  CoordinateSpace get coordinateSpace => const ScreenCoordinateSpace();

  /// Hover highlight policy for this canvas. Default: highlight only self.
  @protected
  HoverPolicy get hoverPolicy => const HoverPolicy();

  /// Optional: return an [InteractiveElementProtocol] snapshot for the
  /// current frame so that [buildInteractiveLayer] can wire up
  /// [GestureRouter].  Return null to disable structured interaction.
  @protected
  InteractiveElementProtocol? buildInteractiveSnapshot(
    BuildContext context,
    ExperimentProvider provider,
  ) =>
      null;

  @override
  State<BaseExperimentCanvas> createState() => _BaseExperimentCanvasState();
}

class _BaseExperimentCanvasState extends State<BaseExperimentCanvas> {
  late final GestureRouter _router;
  InteractiveElement? _activeDragElement;
  Offset? _lastDragPosition;

  @override
  void initState() {
    super.initState();
    _router = GestureRouter(
      coordinateSpace: widget.coordinateSpace,
    );
  }

  @override
  void didUpdateWidget(covariant BaseExperimentCanvas old) {
    super.didUpdateWidget(old);
    if (old.coordinateSpace != widget.coordinateSpace) {
      _router.coordinateSpace = widget.coordinateSpace;
    }
  }

  void _onPointerEvent(PointerEvent event, ExperimentProvider provider) {
    final snapshot = widget.buildInteractiveSnapshot(context, provider);
    if (snapshot == null) return;

    final elements = snapshot.discoverInteractiveElements();

    switch (event) {
      case PointerDownEvent d:
        final dragTarget = _router.hitTestElements(
          elements: elements,
          gesture: GestureKind.dragStart,
          screenPosition: d.localPosition,
        );
        if (dragTarget != null) {
          _activeDragElement = dragTarget;
          _lastDragPosition = d.localPosition;
          _router.routeToElement(
            element: dragTarget,
            gesture: GestureKind.dragStart,
            screenPosition: d.localPosition,
            localPosition: d.localPosition,
          );
          return;
        }
        _router.routeFromElements(
          elements: elements,
          gesture: GestureKind.tap,
          screenPosition: d.localPosition,
          localPosition: d.localPosition,
        );
      case PointerMoveEvent m when _activeDragElement != null && m.buttons != 0:
        final previous = _lastDragPosition ?? m.localPosition;
        _lastDragPosition = m.localPosition;
        _router.routeToElement(
          element: _activeDragElement!,
          gesture: GestureKind.dragUpdate,
          screenPosition: m.localPosition,
          localPosition: m.localPosition,
          delta: m.localPosition - previous,
        );
      case PointerUpEvent u:
        _endDrag(u.localPosition);
      case PointerCancelEvent c:
        _endDrag(c.localPosition);
      case PointerEvent e when e.kind == PointerDeviceKind.mouse && e.buttons == 0:
        _router.routeFromElements(
          elements: elements,
          gesture: GestureKind.hoverEnter,
          screenPosition: e.localPosition,
          localPosition: e.localPosition,
          isEnter: true,
        );
    }
  }

  void _endDrag(Offset position) {
    final dragTarget = _activeDragElement;
    if (dragTarget == null) return;

    _router.routeToElement(
      element: dragTarget,
      gesture: GestureKind.dragEnd,
      screenPosition: position,
      localPosition: position,
    );
    _activeDragElement = null;
    _lastDragPosition = null;
  }

  void _routeToDomain(
    InteractiveElement element,
    String action,
    ExperimentProvider provider,
  ) {
    final payload = <String, Object?>{
      'elementId': element.id.fullId,
      'role': element.role.name,
      ...element.metadata,
    };
    final entityId = element.metadata['entityId'] as int?;
    provider.dispatchInteraction(
      action,
      target: entityId,
      payload: payload,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<ExperimentProvider>(
      builder: (context, provider, _) {
        _router.onEvent = (event, element) {
          final handled = provider.dispatchInteractionEvent(event, element);
          if (!handled) {
            _routeToDomain(element, event.gesture.name, provider);
          }
        };

        final hasInteraction = widget.buildInteractiveSnapshot(context, provider) != null;

        final canvasContent = Stack(
          children: [
            ...widget.buildPainters(context, provider),
            ...widget.buildEntityWidgets(context, provider),
            if (hasInteraction)
              Positioned.fill(
                child: Listener(
                  onPointerDown: (e) => _onPointerEvent(e, provider),
                  onPointerMove: (e) => _onPointerEvent(e, provider),
                  onPointerUp: (e) => _onPointerEvent(e, provider),
                  onPointerCancel: (e) => _onPointerEvent(e, provider),
                  onPointerHover: (e) => _onPointerEvent(e, provider),
                  behavior: HitTestBehavior.translucent,
                  child: MouseRegion(
                    onHover: (e) => _onPointerEvent(e, provider),
                    onExit: (e) => _router.clearHover(screenPosition: e.localPosition),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ...widget.buildOverlayWidgets(context, provider),
          ],
        );

        final Widget sizedCanvas = widget.config.useFixedSize
            ? SizedBox(
                width: widget.config.canvasWidth,
                height: widget.config.canvasHeight,
                child: canvasContent,
              )
            : canvasContent;

        final interactiveCanvas = InteractiveViewer(
          boundaryMargin: const EdgeInsets.all(64),
          minScale: widget.config.minScale,
          maxScale: widget.config.maxScale,
          child: sizedCanvas,
        );

        final panel = widget.buildControlPanel(context, provider);
        if (panel != null) {
          return Row(
            children: [
              Expanded(child: interactiveCanvas),
              Material(child: panel),
            ],
          );
        }

        return interactiveCanvas;
      },
    );
  }

  @override
  void dispose() {
    super.dispose();
  }
}
