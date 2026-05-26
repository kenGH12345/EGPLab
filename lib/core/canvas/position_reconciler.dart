/// Position Reconciler — unified boundary constraint + lerp animation
/// for all experiment canvases with physical entity displacement.
///
/// Subclasses of [BaseExperimentCanvas] override two hooks:
/// - [boundaryFor] → boundary rect per entity (null = no constraint)
/// - [animationFor] → lerp config per entity (null = snap, no animation)
///
/// The reconciler clamps positions within boundaries and interpolates
/// toward target positions each frame, producing smooth visual transitions.
library;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:provider/provider.dart';

import '../../providers/experiment_provider.dart';
import '../ecs/ecs_index.dart';
import 'base_experiment_canvas.dart';

/// Animation configuration for a single entity's position transition.
///
/// Returned by [BaseExperimentCanvas.animationFor] to control how
/// an entity's visual position approaches its ECS target position.
class AnimationConfig {
  /// Lerp factor per frame (0.0 = frozen, 1.0 = instant snap).
  final double lerpSpeed;

  /// If the remaining distance is below this threshold, snap to target.
  final double snapThreshold;

  /// If true, disable lerp animation for dynamics-driven entities.
  /// When enabled, the reconciler will snap directly to the target
  /// position instead of interpolating, allowing physics engines
  /// (e.g., Forge2D) to control entity movement directly.
  ///
  /// This should be set to true for experiments where the ECS
  /// PositionComponent is already being driven by a physics solver.
  final bool disableForDynamics;

  const AnimationConfig({
    this.lerpSpeed = 0.10,
    this.snapThreshold = 0.5,
    this.disableForDynamics = false,
  });
}

/// Intermediate reconciled position data produced per entity per frame.
class _ReconciledEntry {
  final EcsEntity entity;
  final double x;
  final double y;
  final bool stillAnimating;

  const _ReconciledEntry(
      this.entity, this.x, this.y, this.stillAnimating);
}

/// Mixin that provides boundary-aware position reconciliation with
/// smooth lerp animation. Designed to be mixed into [BaseExperimentCanvas]
/// subclasses that need physical entity displacement constraints.
///
/// Usage:
/// ```dart
/// class MyCanvas extends BaseExperimentCanvas with PositionReconciler {
///   @override
///   Rect? boundaryFor(EcsEntity entity) => const Rect.fromLTRB(40, 0, 740, 580);
///
///   @override
///   AnimationConfig? animationFor(EcsEntity entity) =>
///       const AnimationConfig(lerpSpeed: 0.10);
/// }
/// ```
mixin PositionReconciler on BaseExperimentCanvas {
  /// Animated Y state per entity ID (frame-to-frame continuity).
  static final Map<int, double> _animatedY = {};

  /// Animated X state per entity ID (frame-to-frame continuity).
  static final Map<int, double> _animatedX = {};

  /// Override to provide a boundary rect for [entity].
  /// Entity position (x, y) will be clamped so the entity stays within
  /// this rect accounting for its VisualComponent size.
  /// Return null to disable boundary constraint for this entity.
  @protected
  Rect? boundaryFor(EcsEntity entity) => null;

  /// Override to provide animation config for [entity].
  /// Return null to disable lerp animation (instant snap).
  @protected
  AnimationConfig? animationFor(EcsEntity entity) => null;

  /// Reconcile positions for all entities: apply boundary constraints
  /// and lerp animation. Returns a list of entities with virtual positions.
  List<EcsEntity> reconcilePositions(List<EcsEntity> entities) {
    final results = <_ReconciledEntry>[];
    bool anyAnimating = false;

    for (final e in entities) {
      final pos = e.get<PositionComponent>();
      final visual = e.get<VisualComponent>();
      if (pos == null) {
        results.add(_ReconciledEntry(e, 0, 0, false));
        continue;
      }

      final double w = visual?.width ?? 64.0;
      final double h = visual?.height ?? 64.0;
      final bounds = boundaryFor(e);
      final animCfg = animationFor(e);

      double targetX = pos.x;
      double targetY = pos.y;

      // Guard against NaN positions (e.g. from uninitialized ECS state).
      if (targetX.isNaN) targetX = 0.0;
      if (targetY.isNaN) targetY = 0.0;

      // Clamp target within boundary (entity must fit inside).
      if (bounds != null) {
        final maxX = bounds.right - w;
        final maxY = bounds.bottom - h;
        // When entity is larger than boundary, degenerate to center.
        if (maxX >= bounds.left) {
          targetX = targetX.clamp(bounds.left, maxX);
        } else {
          targetX = (bounds.left + bounds.right - w) / 2;
        }
        if (maxY >= bounds.top) {
          targetY = targetY.clamp(bounds.top, maxY);
        } else {
          targetY = (bounds.top + bounds.bottom - h) / 2;
        }
      }

      double finalX;
      double finalY;
      bool stillAnimating = false;

      if (animCfg == null) {
        // No animation config → snap.
        finalX = targetX;
        finalY = targetY;
        _animatedX[e.id] = finalX;
        _animatedY[e.id] = finalY;
      } else if (animCfg.disableForDynamics) {
        // disableForDynamics=true → skip lerp, snap directly.
        // This allows physics engines (e.g., Forge2D) to control
        // entity movement without interference from lerp animation.
        finalX = targetX;
        finalY = targetY;
        _animatedX[e.id] = finalX;
        _animatedY[e.id] = finalY;
      } else {
        final prevX = _animatedX[e.id];
        final prevY = _animatedY[e.id];

        // First frame → snap to target.
        if (prevX == null || prevY == null) {
          finalX = targetX;
          finalY = targetY;
        } else {
          // Lerp X.
          final dx = targetX - prevX;
          if (dx.abs() <= animCfg.snapThreshold) {
            finalX = targetX;
          } else {
            finalX = prevX + dx * animCfg.lerpSpeed;
            stillAnimating = true;
          }

          // Lerp Y.
          final dy = targetY - prevY;
          if (dy.abs() <= animCfg.snapThreshold) {
            finalY = targetY;
          } else {
            finalY = prevY + dy * animCfg.lerpSpeed;
            stillAnimating = true;
          }
        }

        // Final clamp after lerp (lerp can overshoot).
        if (bounds != null) {
          final maxX = bounds.right - w;
          final maxY = bounds.bottom - h;
          if (maxX >= bounds.left) {
            finalX = finalX.clamp(bounds.left, maxX);
          }
          if (maxY >= bounds.top) {
            finalY = finalY.clamp(bounds.top, maxY);
          }
        }

        _animatedX[e.id] = finalX;
        _animatedY[e.id] = finalY;

        if (stillAnimating) anyAnimating = true;
      }

      results.add(_ReconciledEntry(e, finalX, finalY, stillAnimating));
    }

    // Store the anyAnimating flag for the driver widget.
    _lastFrameAnimating = anyAnimating;

    return results.map((r) {
      if (r.entity.get<PositionComponent>()?.x == r.x &&
          r.entity.get<PositionComponent>()?.y == r.y) {
        return r.entity;
      }
      return EntityWithVirtualPosition(
        r.entity,
        PositionComponent(x: r.x, y: r.y),
      );
    }).toList();
  }

  /// Whether any entity was still animating in the last reconciliation pass.
  bool _lastFrameAnimating = false;

  /// Build overlay that drives animation frames when entities are moving.
  /// Add this to your [buildOverlayWidgets] list.
  Widget buildAnimationDriver() {
    return _ReconcilerAnimationDriver(
      animatedX: _animatedX,
      animatedY: _animatedY,
      isAnimating: () => _lastFrameAnimating,
    );
  }

  /// Clear animation state (call on experiment reset / load).
  void resetAnimation() {
    _animatedX.clear();
    _animatedY.clear();
  }
}

/// Invisible widget that drives animation frames while entities are
/// still moving toward their target positions.
class _ReconcilerAnimationDriver extends StatefulWidget {
  final Map<int, double> animatedX;
  final Map<int, double> animatedY;
  final bool Function() isAnimating;

  const _ReconcilerAnimationDriver({
    required this.animatedX,
    required this.animatedY,
    required this.isAnimating,
  });

  @override
  State<_ReconcilerAnimationDriver> createState() =>
      _ReconcilerAnimationDriverState();
}

class _ReconcilerAnimationDriverState
    extends State<_ReconcilerAnimationDriver>
    with SingleTickerProviderStateMixin {
  late Ticker _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _ticker.start();
  }

  void _onTick(Duration elapsed) {
    if (widget.isAnimating()) {
      final provider = context.read<ExperimentProvider>();
      provider.tick();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// Entity wrapper that replaces PositionComponent with a virtual position.
/// Used by the reconciler to present animated/clamped positions to the
/// rendering pipeline without mutating the ECS world state.
class EntityWithVirtualPosition extends EcsEntity {
  final EcsEntity _base;
  final PositionComponent _virtualPos;

  EntityWithVirtualPosition(this._base, this._virtualPos) : super(_base.id) {
    for (final c in _base.components) {
      if (c is! PositionComponent) {
        attach(c);
      }
    }
    attach(_virtualPos);
  }
}
