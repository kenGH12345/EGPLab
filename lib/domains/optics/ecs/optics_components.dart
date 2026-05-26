/// Optics domain ECS components.
///
/// User-facing (YAML-configured):
/// - LightSourceComponent: emits rays from a point with given direction
/// - MirrorComponent: a flat reflective surface
/// - RefractiveSurfaceComponent: a flat refractive interface (Phase D)
/// - ScreenComponent: detects rays that hit it
///
/// Environment (physical constants SSOT per §3.6):
/// - OpticsEnvironmentComponent: gravitational-field-independent optical constants
///
/// Transient (Dart-only, system handshake):
/// - LightSegmentComponent: a single ray segment with start/end + state
library;

import '../../../core/ecs/ecs_index.dart';

/// Physical constants for the optics domain (§3.6 SSOT).
/// All optical constant values must be sourced from physics.json optics.constants.
class OpticsEnvironmentComponent extends IEcsComponent {
  /// Refractive index of air (dimensionless).
  /// Source: physics.json optics.constants n_air
  final double nAir;

  const OpticsEnvironmentComponent({this.nAir = 1.0}); // Source: physics.json optics.constants n_air
}

/// A point light emitting one ray in a given direction (degrees from +x axis).
class LightSourceComponent extends IEcsComponent {
  /// Direction of emission in degrees (0 = right, 90 = down — matches canvas).
  final double directionDeg;

  /// Maximum ray travel distance in pixels (prevents infinite tracing).
  final double maxDistance;

  const LightSourceComponent({
    this.directionDeg = 0.0,
    this.maxDistance = 800.0,
  });
}

/// A flat reflective surface defined by two endpoints (canvas coordinates).
class MirrorComponent extends IEcsComponent {
  final double x1;
  final double y1;
  final double x2;
  final double y2;

  const MirrorComponent({
    required this.x1,
    required this.y1,
    required this.x2,
    required this.y2,
  });
}

/// A flat refractive interface (Phase D). Light hitting it splits into a
/// refracted ray (Snell's law) and a reflected ray.
class RefractiveSurfaceComponent extends IEcsComponent {
  final double x1;
  final double y1;
  final double x2;
  final double y2;

  /// Refractive index of the medium the ray enters (e.g. water = 1.33).
  /// Source side is assumed to be n=1 (air) for simplicity.
  /// Source: physics.json optics.constants n_water
  final double refractiveIndex;

  const RefractiveSurfaceComponent({
    required this.x1,
    required this.y1,
    required this.x2,
    required this.y2,
    this.refractiveIndex = 1.33, // Source: physics.json optics.constants n_water
  });
}

/// A passive detector — Phase C+ extension placeholder.
class ScreenComponent extends IEcsComponent {
  final double x1;
  final double y1;
  final double x2;
  final double y2;

  const ScreenComponent({
    required this.x1,
    required this.y1,
    required this.x2,
    required this.y2,
  });
}

/// Transient ray-segment produced by RayEmitSystem / ReflectionSystem.
/// Exposed as a list resource to the canvas for rendering.
class LightSegment {
  final double x1;
  final double y1;
  final double x2;
  final double y2;

  /// Origin classification: `'incident'`, `'reflected'`, `'refracted'`.
  final String kind;

  const LightSegment({
    required this.x1,
    required this.y1,
    required this.x2,
    required this.y2,
    this.kind = 'incident',
  });
}

/// Conceptual aid data for a single ray-surface hit point.
///
/// Carries the geometric information needed to render normal lines,
/// incidence angle arcs, and reflection angle arcs — the three
/// conceptualAids declared in physics.json for optics_reflection.
class ConceptualAidData {
  /// Hit point (incident point on the surface).
  final double px;
  final double py;

  /// Surface normal direction in radians.
  final double normalRad;

  /// Incident ray direction in radians (incoming ray angle).
  final double incidentDirRad;

  /// Reflected ray direction in radians.
  final double reflectedDirRad;

  /// Incidence angle in degrees (between incident ray and normal).
  final double incidenceAngleDeg;

  /// Reflection angle in degrees (between reflected ray and normal).
  final double reflectionAngleDeg;

  /// Whether this hit was on a refractive surface (vs mirror).
  final bool isRefractive;

  const ConceptualAidData({
    required this.px,
    required this.py,
    required this.normalRad,
    required this.incidentDirRad,
    required this.reflectedDirRad,
    required this.incidenceAngleDeg,
    required this.reflectionAngleDeg,
    required this.isRefractive,
  });
}

/// Per-tick public output of the optics solver pipeline.
class OpticsSolveResult {
  final List<LightSegment> segments;

  /// True when total internal reflection occurred at any refractive surface
  /// (used by experiments to highlight the phenomenon).
  final bool totalInternalReflection;

  /// Conceptual aid data for each ray-surface hit point (normal lines,
  /// incidence/reflection angle arcs).
  final List<ConceptualAidData> conceptualAids;

  const OpticsSolveResult({
    required this.segments,
    this.totalInternalReflection = false,
    this.conceptualAids = const [],
  });

  factory OpticsSolveResult.empty() => const OpticsSolveResult(segments: []);
}
