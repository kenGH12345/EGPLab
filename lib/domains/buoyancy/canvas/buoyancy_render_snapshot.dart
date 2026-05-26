import 'package:flutter/material.dart';

import '../../../core/canvas/snapshot_delta.dart';
import '../../../core/ecs/ecs_index.dart';
import '../../../core/interactive/element_id.dart';
import '../../../core/interactive/element_role.dart';
import '../../../core/interactive/gesture_kind.dart';
import '../../../core/interactive/interactive_element.dart';
import '../../../core/interactive/interactive_element_protocol.dart';
import '../../../providers/experiment_provider.dart';
import '../ecs/buoyancy_components.dart';
import '../ecs/buoyancy_systems.dart';

/// Conceptual aid render snapshot for a single buoyant body.
///
/// Carries pre-computed force arrow geometry so Canvas just draws
/// (EGPSpace §4.5.5: System computes, Canvas consumes).
class BuoyancyConceptualAidSnapshot {
  final Offset bodyCenter;
  final Offset buoyancyArrowTip;
  final Offset gravityArrowTip;
  final double buoyantForceN;
  final double weightN;

  const BuoyancyConceptualAidSnapshot({
    required this.bodyCenter,
    required this.buoyancyArrowTip,
    required this.gravityArrowTip,
    required this.buoyantForceN,
    required this.weightN,
  });

  factory BuoyancyConceptualAidSnapshot.fromData(BuoyancyConceptualAidData d) =>
      BuoyancyConceptualAidSnapshot(
        bodyCenter: d.bodyCenter,
        buoyancyArrowTip: d.buoyancyArrowTip,
        gravityArrowTip: d.gravityArrowTip,
        buoyantForceN: d.buoyantForceN,
        weightN: d.weightN,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BuoyancyConceptualAidSnapshot &&
          bodyCenter == other.bodyCenter &&
          buoyancyArrowTip == other.buoyancyArrowTip &&
          gravityArrowTip == other.gravityArrowTip &&
          buoyantForceN == other.buoyantForceN &&
          weightN == other.weightN;

  @override
  int get hashCode => Object.hash(
        bodyCenter, buoyancyArrowTip, gravityArrowTip, buoyantForceN, weightN,
      );
}

/// Per-entity render data extracted from ECS components for the buoyancy domain.
///
/// Immutable snapshot consumed by [_ForceArrowPainter].
/// Only the subset of ECS data needed for painting is included.
class BuoyantBodySnapshot {
  final int id;
  final Offset position;
  final double width;
  final double height;
  final double buoyantForce;
  final double weight;
  final String verticalState;
  final BuoyancyConceptualAidSnapshot? conceptualAid;

  const BuoyantBodySnapshot({
    required this.id,
    required this.position,
    this.width = 64.0,
    this.height = 64.0,
    required this.buoyantForce,
    required this.weight,
    required this.verticalState,
    this.conceptualAid,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BuoyantBodySnapshot &&
          id == other.id &&
          position == other.position &&
          width == other.width &&
          height == other.height &&
          buoyantForce == other.buoyantForce &&
          weight == other.weight &&
          verticalState == other.verticalState &&
          conceptualAid == other.conceptualAid;

  @override
  int get hashCode => Object.hash(
        id, position, width, height, buoyantForce, weight, verticalState, conceptualAid,
      );
}

/// Immutable render snapshot for the entire buoyancy canvas.
///
/// Extracted once per frame via [fromProvider]. Painters consume this
/// instead of holding references to ECS components — achieving
/// render-state decoupling (EGPSpace RenderSnapshot pattern).
class BuoyancyRenderSnapshot
    implements InteractiveElementProtocol, DiffableRenderSnapshot<BuoyancyRenderSnapshot> {
  final double waterSurfaceY;
  final double dynamicWaterSurfaceY;
  final List<BuoyantBodySnapshot> bodies;
  final BuoyancySceneConfig sceneConfig;

  const BuoyancyRenderSnapshot({
    required this.waterSurfaceY,
    this.dynamicWaterSurfaceY = 200.0,
    required this.bodies,
    required this.sceneConfig,
  });

  @override
  List<InteractiveElement> discoverInteractiveElements() {
    final elements = <InteractiveElement>[];
    for (final body in bodies) {
      elements.add(InteractiveElement(
        id: ElementId(domain: 'buoyancy', localId: 'body_${body.id}'),
        hitBox: Rect.fromCenter(
          center: body.position + Offset(body.width / 2, body.height / 2),
          width: body.width + 12,
          height: body.height + 12,
        ),
        supportedGestures: {
          GestureKind.dragStart,
          GestureKind.dragUpdate,
          GestureKind.dragEnd,
          GestureKind.tap,
          GestureKind.hoverEnter,
          GestureKind.hoverExit,
        },
        role: ElementRole.physicalBody,
        metadata: {
          'entityId': body.id,
          'buoyantForce': body.buoyantForce,
          'weight': body.weight,
          'verticalState': body.verticalState,
        },
      ));
    }
    return elements;
  }

  @override
  SnapshotDelta diffFrom(BuoyancyRenderSnapshot? previous) {
    if (previous == null) {
      return SnapshotDelta(
        bodies.map(
          (body) => SnapshotDeltaEntry(
            key: 'body/${body.id}',
            kind: SnapshotChangeKind.added,
          ),
        ),
      );
    }

    final previousById = {
      for (final body in previous.bodies) body.id: body,
    };
    final currentById = {
      for (final body in bodies) body.id: body,
    };
    final keys = <int>{...previousById.keys, ...currentById.keys}.toList()
      ..sort();

    return SnapshotDelta(keys.map((id) {
      final previousBody = previousById[id];
      final currentBody = currentById[id];
      final kind = previousBody == null
          ? SnapshotChangeKind.added
          : currentBody == null
              ? SnapshotChangeKind.removed
              : previousBody == currentBody
                  ? SnapshotChangeKind.unchanged
                  : SnapshotChangeKind.updated;
      return SnapshotDeltaEntry(key: 'body/$id', kind: kind);
    }));
  }

  factory BuoyancyRenderSnapshot.fromProvider(
    ExperimentProvider provider,
    double waterSurfaceY, {
    Map<int, Offset>? reconciledPositions,
  }) {
    final result =
        provider.world.getResource<BuoyancySolveResult>() ??
        BuoyancySolveResult.empty();

    final sceneConfig =
        provider.world.getResource<BuoyancySceneConfig>() ??
        const BuoyancySceneConfig();

    final bodies = <BuoyantBodySnapshot>[];

    for (final entity in provider.components) {
      final body = entity.get<BuoyantBodyComponent>();
      if (body == null) continue;

      final visual = entity.get<VisualComponent>();
      final report = result.reports[entity.id];

      // Prefer reconciled (lerp-animated) position when available;
      // fall back to system-computed target position from report.
      final pos = reconciledPositions?[entity.id] ??
          (report != null
              ? Offset(report.objRenderX, report.objRenderY)
              : Offset.zero);

      bodies.add(BuoyantBodySnapshot(
        id: entity.id,
        position: pos,
        width: visual?.width ?? 64.0,
        height: visual?.height ?? 64.0,
        buoyantForce: report?.buoyantForce ?? 0.0,
        weight: report?.weight ?? 0.0,
        verticalState: report?.verticalState ?? 'sinking',
        conceptualAid: report?.conceptualAid != null
            ? BuoyancyConceptualAidSnapshot.fromData(report!.conceptualAid!)
            : null,
      ));
    }

    // Determine dynamic water surface from the first body's report,
    // or fall back to static waterSurfaceY.
    double dynamicWSY = waterSurfaceY;
    if (bodies.isNotEmpty) {
      final firstReport = result.reports[bodies.first.id];
      if (firstReport != null) {
        dynamicWSY = firstReport.dynamicWaterSurfaceY;
      }
    }

    return BuoyancyRenderSnapshot(
      waterSurfaceY: waterSurfaceY,
      dynamicWaterSurfaceY: dynamicWSY,
      bodies: bodies,
      sceneConfig: sceneConfig,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! BuoyancyRenderSnapshot) return false;
    if (waterSurfaceY != other.waterSurfaceY) return false;
    if (dynamicWaterSurfaceY != other.dynamicWaterSurfaceY) return false;
    if (sceneConfig != other.sceneConfig) return false;
    if (bodies.length != other.bodies.length) return false;
    for (var i = 0; i < bodies.length; i++) {
      if (bodies[i] != other.bodies[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(waterSurfaceY, dynamicWaterSurfaceY, sceneConfig, Object.hashAll(bodies));
}
