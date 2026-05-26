import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/canvas/snapshot_delta.dart';
import '../../../core/ecs/ecs_index.dart';
import '../../../core/interactive/element_id.dart';
import '../../../core/interactive/element_role.dart';
import '../../../core/interactive/gesture_kind.dart';
import '../../../core/interactive/interactive_element.dart';
import '../../../core/interactive/interactive_element_protocol.dart';
import '../../../providers/experiment_provider.dart';
import '../ecs/optics_components.dart';

/// Immutable render snapshot for a single light source position.
class LightSourceSnapshot {
  final int entityId;
  final Offset position;
  final double directionDeg;
  final double maxDistance;

  const LightSourceSnapshot({
    required this.entityId,
    required this.position,
    required this.directionDeg,
    required this.maxDistance,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LightSourceSnapshot &&
          entityId == other.entityId &&
          position == other.position &&
          directionDeg == other.directionDeg &&
          maxDistance == other.maxDistance;

  @override
  int get hashCode =>
      Object.hash(entityId, position, directionDeg, maxDistance);
}

/// Pre-computed wire segment for ray tracing lines.
///
/// Points are computed once during snapshot extraction,
/// so the painter only needs to iterate and draw — zero ECS knowledge.
class RaySegmentSnapshot {
  final int? entityId;
  final double x1;
  final double y1;
  final double x2;
  final double y2;
  final String kind;

  const RaySegmentSnapshot({
    this.entityId,
    required this.x1,
    required this.y1,
    required this.x2,
    required this.y2,
    this.kind = 'incident',
  });

  Offset get from => Offset(x1, y1);
  Offset get to => Offset(x2, y2);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RaySegmentSnapshot &&
          entityId == other.entityId &&
          x1 == other.x1 &&
          y1 == other.y1 &&
          x2 == other.x2 &&
          y2 == other.y2 &&
          kind == other.kind;

  @override
  int get hashCode => Object.hash(entityId, x1, y1, x2, y2, kind);
}

/// Conceptual aid snapshot for a single ray-surface hit point.
///
/// Carries pre-computed geometry for rendering normal lines and
/// incidence/reflection angle arcs — the three conceptualAids
/// declared in physics.json for optics_reflection.
class ConceptualAidSnapshot {
  final Offset hitPoint;
  final double normalRad;
  final double incidentDirRad;
  final double reflectedDirRad;
  final double incidenceAngleDeg;
  final double reflectionAngleDeg;
  final bool isRefractive;

  const ConceptualAidSnapshot({
    required this.hitPoint,
    required this.normalRad,
    required this.incidentDirRad,
    required this.reflectedDirRad,
    required this.incidenceAngleDeg,
    required this.reflectionAngleDeg,
    required this.isRefractive,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ConceptualAidSnapshot &&
          hitPoint == other.hitPoint &&
          normalRad == other.normalRad &&
          incidentDirRad == other.incidentDirRad &&
          reflectedDirRad == other.reflectedDirRad &&
          incidenceAngleDeg == other.incidenceAngleDeg &&
          reflectionAngleDeg == other.reflectionAngleDeg &&
          isRefractive == other.isRefractive;

  @override
  int get hashCode => Object.hash(
        hitPoint,
        normalRad,
        incidentDirRad,
        reflectedDirRad,
        incidenceAngleDeg,
        reflectionAngleDeg,
        isRefractive,
      );
}

/// Immutable render snapshot for the entire optics canvas.
///
/// Extracted once per frame via [fromProvider]. Painters consume this
/// instead of holding references to ECS components — achieving
/// render-state decoupling (EGPSpace RenderSnapshot pattern).
class OpticsRenderSnapshot
    implements InteractiveElementProtocol, DiffableRenderSnapshot<OpticsRenderSnapshot> {
  final List<LightSourceSnapshot> lightSources;
  final List<RaySegmentSnapshot> segments;
  final List<RaySegmentSnapshot> mirrors;
  final List<RaySegmentSnapshot> refractive;
  final bool totalInternalReflection;
  final List<ConceptualAidSnapshot> conceptualAids;

  const OpticsRenderSnapshot({
    required this.lightSources,
    required this.segments,
    required this.mirrors,
    required this.refractive,
    required this.totalInternalReflection,
    this.conceptualAids = const [],
  });

  factory OpticsRenderSnapshot.fromProvider(ExperimentProvider provider) {
    final lightSources = <LightSourceSnapshot>[];
    for (final (id, light, pos)
        in provider.world.query2<LightSourceComponent, PositionComponent>()) {
      lightSources.add(LightSourceSnapshot(
        entityId: id,
        position: Offset(pos.x, pos.y),
        directionDeg: light.directionDeg,
        maxDistance: light.maxDistance,
      ));
    }

    final mirrors = provider.world
        .query1<MirrorComponent>()
        .map((tup) => RaySegmentSnapshot(
              entityId: tup.$1,
              x1: tup.$2.x1,
              y1: tup.$2.y1,
              x2: tup.$2.x2,
              y2: tup.$2.y2,
              kind: 'mirror',
            ))
        .toList();

    final refractive = provider.world
        .query1<RefractiveSurfaceComponent>()
        .map((tup) => RaySegmentSnapshot(
              entityId: tup.$1,
              x1: tup.$2.x1,
              y1: tup.$2.y1,
              x2: tup.$2.x2,
              y2: tup.$2.y2,
              kind: 'refractive',
            ))
        .toList();

    final result =
        provider.world.getResource<OpticsSolveResult>() ??
        OpticsSolveResult.empty();

    final segments = result.segments
        .map((s) => RaySegmentSnapshot(
              x1: s.x1,
              y1: s.y1,
              x2: s.x2,
              y2: s.y2,
              kind: s.kind,
            ))
        .toList();

    final conceptualAids = result.conceptualAids
        .map((a) => ConceptualAidSnapshot(
              hitPoint: Offset(a.px, a.py),
              normalRad: a.normalRad,
              incidentDirRad: a.incidentDirRad,
              reflectedDirRad: a.reflectedDirRad,
              incidenceAngleDeg: a.incidenceAngleDeg,
              reflectionAngleDeg: a.reflectionAngleDeg,
              isRefractive: a.isRefractive,
            ))
        .toList();

    return OpticsRenderSnapshot(
      lightSources: lightSources,
      segments: segments,
      mirrors: mirrors,
      refractive: refractive,
      totalInternalReflection: result.totalInternalReflection,
      conceptualAids: conceptualAids,
    );
  }

  @override
  List<InteractiveElement> discoverInteractiveElements() {
    final elements = <InteractiveElement>[];
    for (final source in lightSources) {
      elements.add(InteractiveElement(
        id: ElementId(domain: 'optics', localId: 'light_${source.entityId}'),
        hitBox: Rect.fromCenter(
          center: source.position,
          width: 20,
          height: 20,
        ),
        supportedGestures: {
          GestureKind.tap,
          GestureKind.hoverEnter,
          GestureKind.hoverExit,
        },
        role: ElementRole.physicalBody,
        metadata: {
          'entityId': source.entityId,
          'directionDeg': source.directionDeg,
          'maxDistance': source.maxDistance,
        },
      ));
    }
    for (var i = 0; i < mirrors.length; i++) {
      elements.add(_lineElement(
        line: mirrors[i],
        fallbackIndex: i,
        localPrefix: 'mirror',
      ));
    }
    for (var i = 0; i < refractive.length; i++) {
      elements.add(_lineElement(
        line: refractive[i],
        fallbackIndex: i,
        localPrefix: 'refractive',
      ));
    }
    return elements;
  }

  InteractiveElement _lineElement({
    required RaySegmentSnapshot line,
    required int fallbackIndex,
    required String localPrefix,
  }) {
    final center = Offset(
      (line.x1 + line.x2) / 2,
      (line.y1 + line.y2) / 2,
    );
    final length = math.sqrt(
      math.pow(line.x2 - line.x1, 2) +
          math.pow(line.y2 - line.y1, 2),
    );
    final id = line.entityId?.toString() ?? fallbackIndex.toString();

    return InteractiveElement(
      id: ElementId(domain: 'optics', localId: '${localPrefix}_$id'),
      hitBox: Rect.fromCenter(
        center: center,
        width: length + 12,
        height: 20,
      ),
      supportedGestures: {
        GestureKind.tap,
        GestureKind.hoverEnter,
        GestureKind.hoverExit,
      },
      role: ElementRole.referenceLine,
      metadata: {
        'kind': line.kind,
        if (line.entityId != null) 'entityId': line.entityId,
        'x1': line.x1,
        'y1': line.y1,
        'x2': line.x2,
        'y2': line.y2,
      },
    );
  }

  @override
  SnapshotDelta diffFrom(OpticsRenderSnapshot? previous) {
    if (previous == null) {
      return SnapshotDelta([
        ...lightSources.map(
          (s) => SnapshotDeltaEntry(
            key: 'light/${s.entityId}',
            kind: SnapshotChangeKind.added,
          ),
        ),
        ...mirrors.map(
          (m) => SnapshotDeltaEntry(
            key: 'mirror/${m.entityId}',
            kind: SnapshotChangeKind.added,
          ),
        ),
      ]);
    }

    final entries = <SnapshotDeltaEntry>[];

    // Light sources — diff by entityId
    final prevLights = {for (final s in previous.lightSources) s.entityId: s};
    final currLights = {for (final s in lightSources) s.entityId: s};
    final lightKeys = <int>{...prevLights.keys, ...currLights.keys}.toList()
      ..sort();
    for (final id in lightKeys) {
      entries.add(SnapshotDeltaEntry(
        key: 'light/$id',
        kind: prevLights[id] == null
            ? SnapshotChangeKind.added
            : currLights[id] == null
                ? SnapshotChangeKind.removed
                : prevLights[id] == currLights[id]
                    ? SnapshotChangeKind.unchanged
                    : SnapshotChangeKind.updated,
      ));
    }

    // Mirrors — diff by entityId
    final prevMirrors = {for (final m in previous.mirrors) m.entityId: m};
    final currMirrors = {for (final m in mirrors) m.entityId: m};
    final mirrorKeys = <int?>{...prevMirrors.keys, ...currMirrors.keys}.toList();
    for (final id in mirrorKeys) {
      entries.add(SnapshotDeltaEntry(
        key: 'mirror/$id',
        kind: prevMirrors[id] == null
            ? SnapshotChangeKind.added
            : currMirrors[id] == null
                ? SnapshotChangeKind.removed
                : prevMirrors[id] == currMirrors[id]
                    ? SnapshotChangeKind.unchanged
                    : SnapshotChangeKind.updated,
      ));
    }

    // Scalar flags
    if (totalInternalReflection != previous.totalInternalReflection) {
      entries.add(const SnapshotDeltaEntry(
        key: 'totalInternalReflection',
        kind: SnapshotChangeKind.updated,
      ));
    }

    return SnapshotDelta(entries);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! OpticsRenderSnapshot) return false;
    if (lightSources.length != other.lightSources.length) return false;
    if (segments.length != other.segments.length) return false;
    if (mirrors.length != other.mirrors.length) return false;
    if (refractive.length != other.refractive.length) return false;
    if (totalInternalReflection != other.totalInternalReflection) return false;
    if (conceptualAids.length != other.conceptualAids.length) return false;
    for (var i = 0; i < lightSources.length; i++) {
      if (lightSources[i] != other.lightSources[i]) return false;
    }
    for (var i = 0; i < segments.length; i++) {
      if (segments[i] != other.segments[i]) return false;
    }
    for (var i = 0; i < mirrors.length; i++) {
      if (mirrors[i] != other.mirrors[i]) return false;
    }
    for (var i = 0; i < refractive.length; i++) {
      if (refractive[i] != other.refractive[i]) return false;
    }
    for (var i = 0; i < conceptualAids.length; i++) {
      if (conceptualAids[i] != other.conceptualAids[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
        Object.hashAll(lightSources),
        Object.hashAll(segments),
        Object.hashAll(mirrors),
        Object.hashAll(refractive),
        totalInternalReflection,
        Object.hashAll(conceptualAids),
      );
}
