/// Lever domain ECS components.
///
/// LeverBeamComponent and WeightComponent are user-facing (declared via YAML
/// + AssemblySpec). LeverResultComponent is a transient produced by
/// LeverEquilibriumSystem and consumed by LeverResultWriteSystem; it lives
/// in Dart only (system-internal handshake — principles §C8).
library;

import '../../../core/ecs/ecs_index.dart';

/// A rigid horizontal beam supported by a fulcrum.
///
/// `length` and `pivotX` are both measured in meters, with the origin at
/// the left end of the beam. `pivotX ∈ [0, length]` defines where the
/// fulcrum sits — moving the pivot turns the beam from a balance scale
/// (pivotX = length/2) into an asymmetric lever (pivotX ≠ length/2).
class LeverBeamComponent extends IEcsComponent {
  /// Total beam length in meters (> 0).
  final double length;

  /// Pivot/fulcrum offset from the left end in meters, in [0, length].
  final double pivotX;

  const LeverBeamComponent({required this.length, required this.pivotX});

  /// Maximum lever-arm length on the left side of the pivot (always >= 0).
  double get leftArmMax => pivotX;

  /// Maximum lever-arm length on the right side of the pivot (always >= 0).
  double get rightArmMax => length - pivotX;
}

/// A point-mass weight hanging from the beam at offset `anchorX`.
///
/// `anchorX` is measured from the left end of the beam (same coordinate
/// frame as `LeverBeamComponent.pivotX`). A weight whose `anchorX` equals
/// the pivot produces zero torque — the educational meaning is direct:
/// "right at the pivot, no rotation effect".
class WeightComponent extends IEcsComponent {
  /// Mass in kg (> 0).
  final double mass;

  /// Anchor offset from the left end of the beam in meters, in [0, length].
  final double anchorX;

  const WeightComponent({required this.mass, required this.anchorX});
}

/// Environmental constants for the lever domain.
///
/// Registered as a singleton ECS component via YAML (`lever_environment`)
/// or instantiated with defaults. [gravity] is an Intrinsic parameter (§3.5)
/// — it does not change when other parameters change and is the single
/// source of truth for gravitational acceleration in the lever domain.
class LeverEnvironmentComponent extends IEcsComponent {
  /// Gravitational acceleration in m/s² (Earth ~ 9.8).
  /// Source: physics.json lever.constants g_acceleration
  final double gravity;

  const LeverEnvironmentComponent({this.gravity = 9.8});
}

/// Transient solver output produced by LeverEquilibriumSystem and consumed
/// by LeverResultWriteSystem. Internal handshake — never exposed to UI;
/// UI sees the public `LeverSolveResult` resource instead.
///
/// Sign convention: `netMoment > 0` ⇒ left side wins (left end tilts down);
/// `netMoment < 0` ⇒ right side wins; `|netMoment| < ε` ⇒ balanced.
class LeverResultComponent extends IEcsComponent {
  /// Total torque from weights left of the pivot, N·m (>= 0).
  /// Left-side weights rotate the beam counter-clockwise (left end down).
  final double leftMoment;

  /// Total torque from weights right of the pivot, N·m (>= 0).
  /// Right-side weights rotate the beam clockwise (right end down).
  final double rightMoment;

  /// Signed net torque: `leftMoment - rightMoment`, N·m.
  final double netMoment;

  /// Discrete state for UI: `'balanced'` / `'left_heavy'` / `'right_heavy'`.
  final String balanceState;

  const LeverResultComponent({
    required this.leftMoment,
    required this.rightMoment,
    required this.netMoment,
    required this.balanceState,
  });
}
