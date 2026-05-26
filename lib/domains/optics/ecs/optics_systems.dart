/// Optics domain solver pipeline.
///
/// Three systems sharing a transient ray-segment list (per architecture §11.5):
/// 1. RayEmitSystem         — emits initial ray from each LightSource
/// 2. RayIntersectionSystem — finds nearest mirror/refractive surface hit
/// 3. ReflectionSystem      — applies law of reflection / Snell's refraction
///
/// Why 3 systems (three-axis matrix):
/// - Axis 1: source-shape vs intersection-algo vs physics-law are 3 distinct
///   evolution reasons (e.g. swapping point→parallel source must NOT touch
///   intersection or reflection code).
/// - Axis 2 DCD: medium — segments flow through but each system has clearly
///   bounded inputs/outputs.
/// - Axis 3: each is testable by injecting a small fixture (start segment +
///   surface) without mocking the others.
///
/// Phase C handles reflection only; refraction (Phase D / T-12) is added by
/// extending ReflectionSystem to dispatch on RefractiveSurfaceComponent.
library;

import 'dart:math' as math;
import 'dart:ui';

import '../../../core/ecs/ecs_index.dart';
import 'optics_components.dart';

/// Internal mutable list resource — shared between the 3 optics systems.
class _RayWorkspace {
  final List<LightSegment> segments = [];
  bool totalInternalReflection = false;

  /// Conceptual aid data for each hit point (normal, angles).
  final List<ConceptualAidData> conceptualAids = [];

  /// Pending segments awaiting an intersection test. Acts as a small queue
  /// so reflected rays can spawn additional rays (capped at [maxBounces]).
  final List<_PendingRay> pending = [];

  void reset() {
    segments.clear();
    pending.clear();
    totalInternalReflection = false;
    conceptualAids.clear();
  }
}

class _PendingRay {
  final double x;
  final double y;
  final double dirRad; // angle in radians
  final double maxDist;
  final int bouncesLeft;
  final String kind;

  const _PendingRay({
    required this.x,
    required this.y,
    required this.dirRad,
    required this.maxDist,
    required this.bouncesLeft,
    required this.kind,
  });
}

/// Maximum reflection/refraction depth to avoid runaway loops.
const int kMaxRayBounces = 8;

/// 1. Seed initial rays from every LightSource into the pending queue.
class RayEmitSystem extends EcsSystem {
  @override
  SystemStage get stage => SystemStage.simulation;

  @override
  void update(EcsWorld world, {double dt = 0.0}) {
    final w = world as EcsResourceWorld;
    var ws = w.getResource<_RayWorkspace>();
    if (ws == null) {
      ws = _RayWorkspace();
      w.setResource<_RayWorkspace>(ws);
    }
    ws.reset();

    for (final (_, light, pos)
        in world.query2<LightSourceComponent, PositionComponent>()) {
      ws.pending.add(
        _PendingRay(
          x: pos.x,
          y: pos.y,
          dirRad: light.directionDeg * math.pi / 180.0,
          maxDist: light.maxDistance,
          bouncesLeft: kMaxRayBounces,
          kind: 'incident',
        ),
      );
    }
  }
}

/// 2. Trace each pending ray against all mirrors / refractive surfaces;
///    spawn reflected (and Phase D refracted) follow-up rays.
class RayIntersectionSystem extends EcsSystem {
  @override
  SystemStage get stage => SystemStage.solver;

  @override
  Set<String> get after => {'RayEmitSystem'};

  @override
  void update(EcsWorld world, {double dt = 0.0}) {
    final w = world as EcsResourceWorld;
    final ws = w.getResource<_RayWorkspace>();
    if (ws == null) return;

    final mirrors = world
        .query1<MirrorComponent>()
        .map((tup) => tup.$2)
        .toList();
    final refractive = world
        .query1<RefractiveSurfaceComponent>()
        .map((tup) => tup.$2)
        .toList();

    while (ws.pending.isNotEmpty) {
      final ray = ws.pending.removeAt(0);
      final hit = _findNearestHit(ray, mirrors, refractive);

      if (hit == null) {
        // No surface intersected within maxDist: draw straight to maxDist.
        final ex = ray.x + math.cos(ray.dirRad) * ray.maxDist;
        final ey = ray.y + math.sin(ray.dirRad) * ray.maxDist;
        ws.segments.add(
          LightSegment(x1: ray.x, y1: ray.y, x2: ex, y2: ey, kind: ray.kind),
        );
        continue;
      }

      // Draw segment from origin to hit point.
      ws.segments.add(
        LightSegment(
          x1: ray.x,
          y1: ray.y,
          x2: hit.px,
          y2: hit.py,
          kind: ray.kind,
        ),
      );

      if (ray.bouncesLeft <= 0) continue;

      // Spawn reflected ray. Reflection law: theta_out = -theta_in across the
      // surface normal. We compute it inline since the math is small.
      final reflectedDir = _reflectDirection(ray.dirRad, hit.normalRad);

      // Record conceptual aid data for this hit point.
      final incidenceAngleDeg = _angleBetweenRayAndNormal(ray.dirRad, hit.normalRad);
      final reflectionAngleDeg = _angleBetweenRayAndNormal(reflectedDir, hit.normalRad);
      ws.conceptualAids.add(ConceptualAidData(
        px: hit.px,
        py: hit.py,
        normalRad: hit.normalRad,
        incidentDirRad: ray.dirRad,
        reflectedDirRad: reflectedDir,
        incidenceAngleDeg: incidenceAngleDeg,
        reflectionAngleDeg: reflectionAngleDeg,
        isRefractive: hit.isRefractive,
      ));

      // Nudge origin slightly off the surface to avoid re-intersecting it.
      final epsilon = 0.01;
      final ox = hit.px + math.cos(reflectedDir) * epsilon;
      final oy = hit.py + math.sin(reflectedDir) * epsilon;

      ws.pending.add(
        _PendingRay(
          x: ox,
          y: oy,
          dirRad: reflectedDir,
          maxDist: ray.maxDist,
          bouncesLeft: ray.bouncesLeft - 1,
          kind: 'reflected',
        ),
      );

      // Phase D: refraction. If hit is a refractive surface, also spawn a
      // refracted ray (Snell's law). Total internal reflection sets the flag.
      if (hit.isRefractive) {
        final refracted = _refractDirection(
          ray.dirRad,
          hit.normalRad,
          1.0, // Source: physics.json optics.constants n_air (air refractive index)
          hit.refractiveIndex,
        );
        if (refracted == null) {
          ws.totalInternalReflection = true;
        } else {
          // Refracted ray enters the medium; nudge into the surface.
          final rx = hit.px - math.cos(hit.normalRad) * epsilon;
          final ry = hit.py - math.sin(hit.normalRad) * epsilon;
          ws.pending.add(
            _PendingRay(
              x: rx,
              y: ry,
              dirRad: refracted,
              maxDist: ray.maxDist,
              bouncesLeft: ray.bouncesLeft - 1,
              kind: 'refracted',
            ),
          );
        }
      }
    }
  }

  _Hit? _findNearestHit(
    _PendingRay ray,
    List<MirrorComponent> mirrors,
    List<RefractiveSurfaceComponent> refractive,
  ) {
    _Hit? best;
    for (final m in mirrors) {
      final h = _segmentHit(
        ray,
        m.x1,
        m.y1,
        m.x2,
        m.y2,
        isRefractive: false,
        refractiveIndex: 1.0, // Non-refractive: mirror has n=1.0 (no medium change)
      );
      if (h != null && (best == null || h.t < best.t)) best = h;
    }
    for (final r in refractive) {
      final h = _segmentHit(
        ray,
        r.x1,
        r.y1,
        r.x2,
        r.y2,
        isRefractive: true,
        refractiveIndex: r.refractiveIndex,
      );
      if (h != null && (best == null || h.t < best.t)) best = h;
    }
    return best;
  }

  /// Ray-vs-segment intersection. Returns hit info or null.
  _Hit? _segmentHit(
    _PendingRay ray,
    double sx1,
    double sy1,
    double sx2,
    double sy2, {
    required bool isRefractive,
    required double refractiveIndex,
  }) {
    final rdx = math.cos(ray.dirRad);
    final rdy = math.sin(ray.dirRad);
    final sdx = sx2 - sx1;
    final sdy = sy2 - sy1;

    final denom = rdx * sdy - rdy * sdx;
    if (denom.abs() < 1e-9) return null; // parallel

    final dx = sx1 - ray.x;
    final dy = sy1 - ray.y;
    final t = (dx * sdy - dy * sdx) / denom; // along ray
    final u = (dx * rdy - dy * rdx) / denom; // along segment

    if (t < 1e-6 || t > ray.maxDist) return null;
    if (u < 0 || u > 1) return null;

    final px = ray.x + rdx * t;
    final py = ray.y + rdy * t;

    // Surface normal: rotate segment direction +90° (canvas y-down means
    // the choice of side doesn't matter for reflection magnitude).
    final segLen = math.sqrt(sdx * sdx + sdy * sdy);
    final nx = -sdy / segLen;
    final ny = sdx / segLen;
    final normalRad = math.atan2(ny, nx);

    return _Hit(
      px: px,
      py: py,
      t: t,
      normalRad: normalRad,
      isRefractive: isRefractive,
      refractiveIndex: refractiveIndex,
    );
  }

  /// Reflect a ray direction across a surface normal.
  static double _reflectDirection(double rayDir, double normalDir) {
    // r = d - 2(d·n)n  in unit-vector form.
    final rx = math.cos(rayDir);
    final ry = math.sin(rayDir);
    final nx = math.cos(normalDir);
    final ny = math.sin(normalDir);
    final dot = rx * nx + ry * ny;
    final outX = rx - 2 * dot * nx;
    final outY = ry - 2 * dot * ny;
    return math.atan2(outY, outX);
  }

  /// Compute the acute angle (degrees) between a ray direction and the
  /// surface normal. Always returns a value in [0, 90].
  static double _angleBetweenRayAndNormal(double rayDir, double normalDir) {
    final rx = math.cos(rayDir);
    final ry = math.sin(rayDir);
    final nx = math.cos(normalDir);
    final ny = math.sin(normalDir);
    var cosAngle = (rx * nx + ry * ny).abs();
    if (cosAngle > 1.0) cosAngle = 1.0;
    return math.acos(cosAngle) * 180.0 / math.pi;
  }

  /// Snell's law: returns refracted direction or null on total internal reflection.
  static double? _refractDirection(
    double rayDir,
    double normalDir,
    double n1,
    double n2,
  ) {
    final rx = math.cos(rayDir);
    final ry = math.sin(rayDir);
    final nx = math.cos(normalDir);
    final ny = math.sin(normalDir);
    var cosThetaI = -(rx * nx + ry * ny);
    var nxL = nx;
    var nyL = ny;
    if (cosThetaI < 0) {
      cosThetaI = -cosThetaI;
      nxL = -nx;
      nyL = -ny;
    }
    final eta = n1 / n2;
    final sin2T = eta * eta * (1 - cosThetaI * cosThetaI);
    if (sin2T > 1.0) return null; // total internal reflection
    final cosThetaT = math.sqrt(1 - sin2T);
    final tx = eta * rx + (eta * cosThetaI - cosThetaT) * nxL;
    final ty = eta * ry + (eta * cosThetaI - cosThetaT) * nyL;
    return math.atan2(ty, tx);
  }
}

class _Hit {
  final double px;
  final double py;
  final double t;
  final double normalRad;
  final bool isRefractive;
  final double refractiveIndex;

  const _Hit({
    required this.px,
    required this.py,
    required this.t,
    required this.normalRad,
    required this.isRefractive,
    required this.refractiveIndex,
  });
}

/// 3. Publish the workspace's segment list as a domain-public resource.
class OpticsResultWriteSystem extends EcsSystem {
  @override
  SystemStage get stage => SystemStage.postProcess;

  @override
  Set<String> get after => {'RayIntersectionSystem'};

  @override
  void update(EcsWorld world, {double dt = 0.0}) {
    final w = world as EcsResourceWorld;
    final ws = w.getResource<_RayWorkspace>();
    if (ws == null) {
      w.setResource<OpticsSolveResult>(OpticsSolveResult.empty());
      return;
    }

    // Motion trace — sample each light source position per tick
    var traceResource = w.getResource<MotionTraceResource>() ??
        const MotionTraceResource.empty();
    for (final (eid, _, pos)
        in world.query2<LightSourceComponent, PositionComponent>()) {
      traceResource = traceResource.append(
        'optics/light_$eid',
        Offset(pos.x, pos.y),
        maxPoints: MotionTraceResource.defaultMaxPoints,
      );
    }
    w.setResource<MotionTraceResource>(traceResource);

    w.setResource<OpticsSolveResult>(
      OpticsSolveResult(
        segments: List.unmodifiable(ws.segments),
        totalInternalReflection: ws.totalInternalReflection,
        conceptualAids: List.unmodifiable(ws.conceptualAids),
      ),
    );
  }
}
