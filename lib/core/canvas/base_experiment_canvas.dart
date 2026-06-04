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
import '../interactive/element_id.dart';
import '../interactive/gesture_router.dart';
import '../interactive/hover_policy.dart';
import '../interactive/interactive_element.dart';
import '../interactive/interactive_element_protocol.dart';
import '../interactive/highlight_manager.dart';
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
  ///
  /// [contentCenterOffset] is pre-computed from [contentBounds] and the
  /// viewport size captured by [LayoutBuilder]. The offset equals
  /// `viewportCenter - bounds.center` so the content center lands at
  /// the middle of the visible viewport area.
  ///
  /// Subclasses that render via [CustomPaint] should apply this inside
  /// each painter using `canvas.translate(offset.dx, offset.dy)`.
  @protected
  List<Widget> buildPainters(
    BuildContext context,
    ExperimentProvider provider, {
    Offset contentCenterOffset = Offset.zero,
  });

  /// Per-entity positioned widgets. Default implementation uses
  /// [ComponentWidget.fromEntity] with [PositionComponent]-based placement.
  ///
  /// [contentCenterOffset] should be added to each [Positioned.left/top]
  /// so entity hit-boxes align with the translated canvas content.
  @protected
  List<Widget> buildEntityWidgets(
    BuildContext context,
    ExperimentProvider provider, {
    Offset contentCenterOffset = Offset.zero,
  }) {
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

  /// Return the axis-aligned bounding box of all renderable **content**
  /// (painters + entity widgets + interaction layer).
  ///
  /// When a non-null value is returned, [BaseExperimentCanvas] computes
  /// `viewportCenter - bounds.center` (viewport size from [LayoutBuilder])
  /// and exposes it via [contentCenterOffset]. Subclasses that need
  /// auto-centering should read this offset and apply it in their painters
  /// (via [canvas.translate]) and positioned widgets.
  ///
  /// This two-step design (base computes → subclass applies) is intentional:
  /// each domain has a different rendering pipeline (CustomPaint vs widgets),
  /// so the offset application must happen at the painter/widget level,
  /// NOT via a widget-level [Transform.translate] which fights
  /// [InteractiveViewer]'s viewport coordinate system.
  ///
  /// Default returns `null` → no auto-centering (legacy behaviour).
  @protected
  Rect? contentBounds(ExperimentProvider provider) => null;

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
  ///
  /// [contentCenterOffset] should be applied to all hit-box positions so
  /// tap/drag targets align with visually translated canvas content.
  @protected
  InteractiveElementProtocol? buildInteractiveSnapshot(
    BuildContext context,
    ExperimentProvider provider, {
    Offset contentCenterOffset = Offset.zero,
  }) =>
      null;

  @override
  State<BaseExperimentCanvas> createState() => _BaseExperimentCanvasState();
}

class _BaseExperimentCanvasState extends State<BaseExperimentCanvas> {
  late final GestureRouter _router;
  late final HighlightManager _highlightManager;
  InteractiveElement? _activeDragElement;
  Offset? _lastDragPosition;

  /// Cached centering offset recomputed each build from [contentBounds].
  /// Subclasses receive this via the [contentCenterOffset] parameter
  /// in [buildPainters], [buildEntityWidgets], [buildInteractiveSnapshot].
  Offset _contentCenterOffset = Offset.zero;

  /// Viewport size captured via [LayoutBuilder] around the canvas [Stack].
  /// Used to compute centering offset: offset = viewportCenter - contentCenter.
  Size? _viewportSize;

  /// 画布布局代数计数器：每次 Provider 通知变更后递增，作为
  /// LayoutBuilder 的 key 的一部分。解决 ObjectKey(world) 在 world
  /// 内部资源变更（如 ConnectionLinesResource 生成）时无法触发
  /// LayoutBuilder.builder 重跑的问题。
  ///
  /// 原方案：ObjectKey(provider.world) — 只在 world 实例替换时重建，
  ///   对 tick() 内 notifiyListeners() 无效（same world, same constraints）。
  /// 新方案：_layoutGeneration 在 Consumer.builder 内递增，
  ///   确保每次 ECS 状态变更都触发 Canvas 重绘。
  int _layoutGeneration = 0;

  /// Deferred hover state to avoid !__debugDuringDeviceUpdate assert.
  /// Consumed via [_flushHoverState] in post-frame callback.
  ElementId? _pendingHoverId;
  bool _pendingClear = false;
  bool _flushScheduled = false;

  /// Cached data for deferred hover gesture routing (avoids setState
  /// during device update phase).
  List<InteractiveElement>? _pendingHoverElements;
  Offset? _pendingHoverPosition;

  @override
  void initState() {
    super.initState();
    _router = GestureRouter(
      coordinateSpace: widget.coordinateSpace,
    );
    _highlightManager = HighlightManager(policy: widget.hoverPolicy);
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
        final hovered = _router.hitTestElements(
          elements: elements,
          gesture: GestureKind.hoverEnter,
          screenPosition: e.localPosition,
        );
        if (hovered != null) {
          _pendingHoverId = hovered.id;
        } else {
          _pendingClear = true;
        }
        // Cache elements + position for deferred routing in post-frame.
        _pendingHoverElements = elements;
        _pendingHoverPosition = e.localPosition;
        // Defer both highlight update AND gesture routing to post-frame
        // to avoid !debugDuringDeviceUpdate assertion in mouse_tracker.
        _scheduleHoverFlush();
    }
  }

  void _scheduleHoverFlush() {
    if (_flushScheduled) return;
    _flushScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _flushScheduled = false;
      _flushHoverState();
    });
  }

  void _flushHoverState() {
    if (_pendingClear) {
      _pendingClear = false;
      _highlightManager.clear();
    } else if (_pendingHoverId != null) {
      _highlightManager.onHover(_pendingHoverId!);
      _pendingHoverId = null;
    }
    // Deferred hover gesture routing (avoids setState during device update).
    final elems = _pendingHoverElements;
    final pos = _pendingHoverPosition;
    if (elems != null && pos != null) {
      _pendingHoverElements = null;
      _pendingHoverPosition = null;
      _router.routeFromElements(
        elements: elems,
        gesture: GestureKind.hoverEnter,
        screenPosition: pos,
        localPosition: pos,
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
        // 延迟 onEvent 到 addPostFrameCallback，避免在 pointer event
        // 处理期间同步调用 notifyListeners() 导致 Consumer 重建，触发
        // mouse_tracker 的 !_debugDuringDeviceUpdate 断言。
        _router.onEvent = (event, element) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            final handled = provider.dispatchInteractionEvent(event, element);
            if (!handled) {
              _routeToDomain(element, event.gesture.name, provider);
            }
          });
        };

        // 每次 Provider 通知变更后自增布局代数，使 LayoutBuilder key 变化，
        // 强制重跑 builder → buildPainters/buildEntityWidgets 获取最新数据。
        _layoutGeneration++;

        // Compute auto-centering offset from content bounds and viewport size.
        // Offset = viewportCenter - contentBounds.center so content lands
        // in the middle of the visible area.
        final bounds = widget.contentBounds(provider);
        _contentCenterOffset =
            (bounds != null && !bounds.isEmpty && _viewportSize != null)
                ? Offset(_viewportSize!.width / 2, _viewportSize!.height / 2) -
                    bounds.center
                : Offset.zero;

        final hasInteraction =
            widget.buildInteractiveSnapshot(context, provider,
                contentCenterOffset: _contentCenterOffset) !=
                null;

        // LayoutBuilder captures the actual viewport size so centering
        // can account for available space (not just content bounds).
        //
        // Key = 世界实例哈希 + 画布布局代数计数器。
        // _layoutGeneration 在每次 Consumer 重建时自增，确保 ECS
        // 内部资源变更（如 ConnectionLinesResource 生成）也会触发
        // LayoutBuilder.builder 重跑，解决线/组件渲染不更新的问题。
        final canvasContent = LayoutBuilder(
          key: ValueKey('canvas_${identityHashCode(provider.world)}_$_layoutGeneration'),
          builder: (bc, constraints) {
            // Update viewport size for next frame's centering calculation.
            if (_viewportSize != constraints.biggest) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted || !constraints.biggest.isFinite) return;
                setState(() => _viewportSize = constraints.biggest);
              });
            }
            return Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: [
                ...widget.buildPainters(context, provider,
                    contentCenterOffset: _contentCenterOffset),
                ...widget.buildEntityWidgets(context, provider,
                    contentCenterOffset: _contentCenterOffset),
                if (hasInteraction)
                  Positioned.fill(
                    child: Listener(
                      onPointerDown: (e) => _onPointerEvent(e, provider),
                      onPointerMove: (e) => _onPointerEvent(e, provider),
                      onPointerUp: (e) => _onPointerEvent(e, provider),
                      onPointerCancel: (e) => _onPointerEvent(e, provider),
                      onPointerHover: (e) => _onPointerEvent(e, provider),
                      behavior: HitTestBehavior.translucent,
                    ),
                  ),
                ...widget.buildOverlayWidgets(context, provider),
              ],
            );
          },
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
    _highlightManager.dispose();
    super.dispose();
  }
}
