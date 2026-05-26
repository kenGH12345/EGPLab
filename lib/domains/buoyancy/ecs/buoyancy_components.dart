/// Buoyancy domain ECS components.
///
/// FluidComponent and BuoyantBodyComponent are user-facing (declared via YAML
/// + AssemblySpec). BuoyancyResultComponent is a transient produced by
/// BuoyancyEquilibriumSystem and consumed by ResultWriteSystem; it lives in
/// Dart only (system-internal handshake).
library;

import '../../../core/ecs/ecs_index.dart';

/// A fluid medium (e.g. water) — describes density and gravity.
class FluidComponent extends IEcsComponent {
  /// Fluid density in kg/m^3 (water ~ 1000).
  final double density;

  /// Gravitational acceleration in m/s^2 (Earth ~ 9.8).
  final double gravity;

  const FluidComponent({
    this.density = 1000.0, // Source: physics.json buoyancy.constants water_density
    this.gravity = 9.8,    // Source: physics.json buoyancy.constants g_acceleration
  });
}

/// Environmental constants for the buoyancy domain.
///
/// Registered as a singleton ECS component via YAML or instantiated with defaults.
/// [gravity] and [density] are Intrinsic parameters (§3.5) — they do not change
/// when other parameters change and are the single source of truth for physical
/// constants in the buoyancy domain, per §3.6 SSOT principle.
class BuoyancyEnvironmentComponent extends IEcsComponent {
  /// Gravitational acceleration in m/s² (Earth ~ 9.8).
  /// Source: physics.json buoyancy.constants g_acceleration
  final double gravity;

  /// Water density in kg/m³ (water ~ 1000.0).
  /// Source: physics.json buoyancy.constants water_density
  final double density;

  const BuoyancyEnvironmentComponent({
    this.gravity = 9.8,     // Source: physics.json buoyancy.constants g_acceleration
    this.density = 1000.0,  // Source: physics.json buoyancy.constants water_density
  });
}

/// A solid body fully or partially immersed in a [FluidComponent].
class BuoyantBodyComponent extends IEcsComponent {
  /// Intrinsic material density in kg/m^3.
  ///
  /// Density is an intensive property — it does NOT change when the body's
  /// volume or mass changes. This field is the single source of truth for
  /// density; [averageDensity] reads from it.
  ///
  /// When not provided, falls back to mass/volume (legacy behavior).
  final double density;

  /// Body mass in kg.
  final double mass;

  /// Body volume in m^3.
  final double volume;

  /// Whether the body is fully or partially submerged.
  /// `'full'` = entirely below the fluid surface (default for Phase B).
  /// `'partial'` = floating; volume submerged equals the buoyant equilibrium.
  ///
  /// Note: this field is advisory only — the solver dynamically determines
  /// floating/sinking based on density comparison (ρ_body vs ρ_fluid).
  @Deprecated('Solver now dynamically determines submergence via density comparison')
  final String submergence;

  /// Vertical velocity in m/s (positive = downward).
  /// Used by [BuoyancyDynamicsSystem] for Newton's 2nd law dynamics.
  double velocity;

  /// Vertical acceleration in m/s² (positive = downward).
  /// Computed by [BuoyancyDynamicsSystem] as a = F_net / m.
  double acceleration;

  BuoyantBodyComponent({
    required this.density,
    required this.mass,
    required this.volume,
    this.velocity = 0.0,
    this.acceleration = 0.0,
    @Deprecated('Solver now dynamically determines submergence') this.submergence = 'full',
  });

  /// Derive a new BuoyantBodyComponent by changing volume while preserving
  /// the intrinsic density. Mass is auto-computed as ρ × V (§3.5 derived).
  ///
  /// This factory replaces the inline physics calculation that used to live
  /// in `BuoyancyCanvas._commitBodyVolume` (P0-2 fix, 2026-05-22).
  /// Canvas code should call this factory instead of computing mass directly,
  /// so that the m = ρ × V physics rule lives in the domain layer
  /// (§4.5.4 atomic rendering + §4.5.5 EGPSpace separation).
  factory BuoyantBodyComponent.withVolume(
    BuoyantBodyComponent old,
    double newVolume,
  ) {
    return BuoyantBodyComponent(
      density: old.density,
      mass: old.density * newVolume,
      volume: newVolume,
      // ignore: deprecated_member_use_from_same_package
      submergence: old.submergence,
    );
  }

  /// Convenience: average body density.
  /// Reads from the explicit [density] field — the single source of truth.
  double get averageDensity => density;

  // --------------------------------------------------------------------------
  // Default values for UI slider initialization (source: physics.json buoyancy.parameters)
  // These are NOT physical constants — they are sensible experiment defaults
  // chosen from the validated [min, max] range for interactive exploration.
  // --------------------------------------------------------------------------
  static const double defaultDensity = 500.0; // physics.json buoyancy.parameters[density] range [1, 25000], mid-low for demo
  static const double defaultVolume = 0.001; // physics.json buoyancy.parameters[volume] range [1e-9, 1000], = 1000 cm³ for demo
}

/// Per-tick solve output produced by BuoyancyEquilibriumSystem.
/// Consumed by ResultWriteSystem to build a domain-public result map.
///
/// Field history:
/// - Phase B (T-6): buoyantForce / netForce / verticalState (full submergence only).
/// - T-13: added displacedVolume / displacedWeight / submergedFraction with
///   safe defaults (0 / 0 / 1.0) for backward compatibility. Phase B callers
///   that omit them get the legacy "fully submerged, no Archimedes overlay"
///   behavior bit-identically.
/// - T-14 (planned): partial-submergence solver branch will populate the
///   new fields; the equation F_b ≈ W_displaced becomes the user-visible
///   teaching anchor.
class BuoyancyResultComponent extends IEcsComponent {
  /// Buoyant force magnitude in Newtons (always >= 0).
  final double buoyantForce;

  /// Net force in Newtons; positive = upward, negative = downward.
  final double netForce;

  /// Vertical state: `'sinking'`, `'rising'`, `'floating'`.
  final String verticalState;

  /// Volume of fluid displaced by the body, in m^3 (>= 0).
  /// Default 0 = "no Archimedes data captured" (Phase B behavior).
  final double displacedVolume;

  /// Weight of the displaced fluid in Newtons (>= 0).
  /// Default 0 = "no Archimedes data captured".
  /// Archimedes' principle: at equilibrium displacedWeight ≈ buoyantForce.
  final double displacedWeight;

  /// Fraction of body volume below the fluid surface, in [0.0, 1.0].
  /// Default 1.0 = "fully submerged" (Phase B legacy behavior).
  /// 0.0 = entirely above surface; (0,1) = floating partially submerged.
  final double submergedFraction;

  const BuoyancyResultComponent({
    required this.buoyantForce,
    required this.netForce,
    required this.verticalState,
    this.displacedVolume = 0.0,
    this.displacedWeight = 0.0,
    this.submergedFraction = 1.0,
  });
}

/// Scene geometry configuration for render-coordinate computation.
///
/// Registered as an ECS Resource by the Canvas during initialization.
/// The BuoyancyResultWriteSystem reads this to compute render coordinates
/// (objRenderX, objRenderY) directly in the ECS layer, eliminating the
/// need for Canvas-side physics position calculation.
class BuoyancySceneConfig {
  /// Base water surface Y (before dynamic adjustment from displaced volume).
  final double baseWaterSurfaceY;

  /// Container bottom Y coordinate.
  final double containerBottomY;

  /// Container left X coordinate.
  final double containerLeft;

  /// Container right X coordinate.
  final double containerRight;

  /// Container depth in the Z-axis (meters, for water-rise calculation).
  /// Used to convert displaced volume into water-level rise:
  /// rise = totalDisplacedVolume / (containerWidth * containerDepth).
  final double containerDepth;

  /// Bottom padding in render pixels.
  final double bottomPadding;

  /// Maximum arrow length in render pixels.
  final double maxArrowLen;

  /// Arrow length scale factor (pixels per Newton).
  final double arrowLenScale;

  const BuoyancySceneConfig({
    double waterSurfaceY = 200.0,
    this.containerBottomY = 580.0,
    this.containerLeft = 40.0,
    this.containerRight = 740.0,
    this.containerDepth = 0.3,
    this.bottomPadding = 4.0,
    this.maxArrowLen = 80.0,
    this.arrowLenScale = 1.5,
  }) : baseWaterSurfaceY = waterSurfaceY;
}
