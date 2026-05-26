import 'dart:math' as math;
import 'dart:ui';

import '../../../core/canvas/snapshot_delta.dart';
import '../../../core/interactive/element_id.dart';
import '../../../core/interactive/element_role.dart';
import '../../../core/interactive/gesture_kind.dart';
import '../../../core/interactive/interactive_element.dart';
import '../../../core/interactive/interactive_element_protocol.dart';
import '../../../providers/experiment_provider.dart';
import '../ecs/lever_components.dart';
import '../ecs/lever_systems.dart';

/// Conceptual aid render snapshot for the lever domain.
///
/// Carries pre-computed force arrow, arm dashed line and fulcrum marker
/// geometry so Canvas just draws (EGPSpace §4.5.5).
class LeverConceptualAidSnapshot {
  final Offset leftForceFrom;
  final Offset leftForceTo;
  final double leftForceN;
  final Offset rightForceFrom;
  final Offset rightForceTo;
  final double rightForceN;
  final Offset leftArmFrom;
  final Offset leftArmTo;
  final double leftArmM;
  final Offset rightArmFrom;
  final Offset rightArmTo;
  final double rightArmM;
  final Offset fulcrumCenter;

  const LeverConceptualAidSnapshot({
    required this.leftForceFrom,
    required this.leftForceTo,
    required this.leftForceN,
    required this.rightForceFrom,
    required this.rightForceTo,
    required this.rightForceN,
    required this.leftArmFrom,
    required this.leftArmTo,
    required this.leftArmM,
    required this.rightArmFrom,
    required this.rightArmTo,
    required this.rightArmM,
    required this.fulcrumCenter,
  });

  factory LeverConceptualAidSnapshot.fromData(LeverConceptualAidData d) =>
      LeverConceptualAidSnapshot(
        leftForceFrom: d.leftForceFrom,
        leftForceTo: d.leftForceTo,
        leftForceN: d.leftForceN,
        rightForceFrom: d.rightForceFrom,
        rightForceTo: d.rightForceTo,
        rightForceN: d.rightForceN,
        leftArmFrom: d.leftArmFrom,
        leftArmTo: d.leftArmTo,
        leftArmM: d.leftArmM,
        rightArmFrom: d.rightArmFrom,
        rightArmTo: d.rightArmTo,
        rightArmM: d.rightArmM,
        fulcrumCenter: d.fulcrumCenter,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LeverConceptualAidSnapshot &&
          leftForceFrom == other.leftForceFrom &&
          leftForceTo == other.leftForceTo &&
          leftForceN == other.leftForceN &&
          rightForceFrom == other.rightForceFrom &&
          rightForceTo == other.rightForceTo &&
          rightForceN == other.rightForceN &&
          leftArmFrom == other.leftArmFrom &&
          leftArmTo == other.leftArmTo &&
          leftArmM == other.leftArmM &&
          rightArmFrom == other.rightArmFrom &&
          rightArmTo == other.rightArmTo &&
          rightArmM == other.rightArmM &&
          fulcrumCenter == other.fulcrumCenter;

  @override
  int get hashCode => Object.hash(
        leftForceFrom, leftForceTo, leftForceN,
        rightForceFrom, rightForceTo, rightForceN,
        leftArmFrom, leftArmTo, leftArmM,
        rightArmFrom, rightArmTo, rightArmM,
        fulcrumCenter,
      );
}

/// Component kind — mirrors the render-dispatch priority in element painters.
enum LeverComponentKind { beam, weight, fulcrum }

/// Per-entity render data extracted from ECS components for the lever domain.
///
/// Immutable snapshot consumed by element painters.
/// Only the subset of ECS data needed for painting is included.
class LeverEntitySnapshot {
  final int id;
  final LeverComponentKind kind;

  // Beam data
  final double length;
  final double pivotX;
  final double leftArmMax;
  final double rightArmMax;

  // Weight data
  final double mass;
  final double anchorX;

  const LeverEntitySnapshot({
    required this.id,
    required this.kind,
    this.length = 0.0,
    this.pivotX = 0.0,
    this.leftArmMax = 0.0,
    this.rightArmMax = 0.0,
    this.mass = 0.0,
    this.anchorX = 0.0,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LeverEntitySnapshot &&
          id == other.id &&
          kind == other.kind &&
          length == other.length &&
          pivotX == other.pivotX &&
          leftArmMax == other.leftArmMax &&
          rightArmMax == other.rightArmMax &&
          mass == other.mass &&
          anchorX == other.anchorX;

  @override
  int get hashCode => Object.hash(
        id, kind, length, pivotX, leftArmMax, rightArmMax, mass, anchorX,
      );
}

/// Immutable render snapshot for the entire lever canvas.
///
/// Extracted once per frame via [fromProvider]. Painters consume this
/// instead of holding references to ECS components — achieving
/// render-state decoupling (EGPSpace RenderSnapshot pattern).
///
/// Contains pre-computed render data from [LeverSolveResult] so that
/// Canvas does zero boundary clamp or coordinate calculation (§4.5.4).
class LeverRenderSnapshot
    implements InteractiveElementProtocol, DiffableRenderSnapshot<LeverRenderSnapshot> {
  final List<LeverEntitySnapshot> entities;
  final double tiltDegrees;
  final String balanceState;
  final double leftMoment;
  final double rightMoment;
  final double netMoment;

  /// Pre-computed beam render data from System (zero clamp in Canvas).
  final BeamReport? beamReport;

  /// Pre-computed weight render data from System (zero clamp in Canvas).
  final List<WeightReport> weightReports;

  /// Scene configuration for rendering.
  final LeverSceneConfig sceneConfig;

  /// Pre-computed tilt angle in radians (avoid repeated sin/cos in Painters).
  final double tiltRadians;

  /// Pre-computed conceptual aid data (force arrows, arm dashed lines,
  /// fulcrum marker per physics.json conceptualAids).
  final LeverConceptualAidSnapshot? conceptualAid;

  /// Gravitational acceleration used in calculations (m/s²).
  /// Propagated from LeverEnvironmentComponent → LeverSolveResult → here,
  /// so Canvas never hardcodes gravity (§3.5 Single Source of Truth).
  final double gravity;

  const LeverRenderSnapshot({
    required this.entities,
    required this.tiltDegrees,
    required this.balanceState,
    required this.leftMoment,
    required this.rightMoment,
    required this.netMoment,
    this.beamReport,
    this.weightReports = const [],
    this.sceneConfig = const LeverSceneConfig(),
    required this.tiltRadians,
    this.conceptualAid,
    this.gravity = 9.8, // Source: physics.json lever.constants g_acceleration
  });

  @override
  List<InteractiveElement> discoverInteractiveElements() {
    final elements = <InteractiveElement>[];
    final beamEntity = entities.where((e) => e.kind == LeverComponentKind.beam).firstOrNull;
    final beam = beamReport;
    if (beamEntity != null && beam != null) {
      final centerX = sceneConfig.pivotScreenX +
          (beam.leftEndOffset + beam.rightEndOffset) / 2;
      elements.add(InteractiveElement(
        id: ElementId(domain: 'lever', localId: 'beam_${beamEntity.id}'),
        hitBox: Rect.fromCenter(
          center: Offset(centerX, sceneConfig.baselineY),
          width: (beam.rightEndOffset - beam.leftEndOffset).abs() + 20,
          height: 24,
        ),
        supportedGestures: {
          GestureKind.tap,
          GestureKind.hoverEnter,
          GestureKind.hoverExit,
        },
        role: ElementRole.referenceLine,
        metadata: {
          'entityId': beamEntity.id,
          'length': beam.lengthM,
          'pivotX': beam.pivotXM,
        },
      ));
    }

    for (final report in weightReports) {
      elements.add(InteractiveElement(
        id: ElementId(domain: 'lever', localId: 'weight_${report.id}'),
        hitBox: Rect.fromCenter(
          center: Offset(
            sceneConfig.pivotScreenX + report.xOnBeam,
            sceneConfig.baselineY + sceneConfig.ropeLength + report.weightSide / 2,
          ),
          width: report.weightSide + 12,
          height: report.weightSide + sceneConfig.ropeLength + 12,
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
          'entityId': report.id,
          'mass': report.mass,
          'anchorX': report.clampedAnchorM,
          'xOnBeam': report.xOnBeam,
        },
      ));
    }
    return elements;
  }

  @override
  SnapshotDelta diffFrom(LeverRenderSnapshot? previous) {
    if (previous == null) {
      return SnapshotDelta([
        const SnapshotDeltaEntry(key: 'tilt', kind: SnapshotChangeKind.added),
        const SnapshotDeltaEntry(key: 'balance', kind: SnapshotChangeKind.added),
        ...entities.map(
          (e) => SnapshotDeltaEntry(
            key: 'entity/${e.id}',
            kind: SnapshotChangeKind.added,
          ),
        ),
      ]);
    }

    final entries = <SnapshotDeltaEntry>[];

    if (tiltDegrees != previous.tiltDegrees) {
      entries.add(const SnapshotDeltaEntry(key: 'tilt', kind: SnapshotChangeKind.updated));
    } else {
      entries.add(const SnapshotDeltaEntry(key: 'tilt', kind: SnapshotChangeKind.unchanged));
    }

    if (balanceState != previous.balanceState ||
        leftMoment != previous.leftMoment ||
        rightMoment != previous.rightMoment) {
      entries.add(const SnapshotDeltaEntry(key: 'balance', kind: SnapshotChangeKind.updated));
    } else {
      entries.add(const SnapshotDeltaEntry(key: 'balance', kind: SnapshotChangeKind.unchanged));
    }

    final prevById = {for (final e in previous.entities) e.id: e};
    final currById = {for (final e in entities) e.id: e};
    final keys = <int>{...prevById.keys, ...currById.keys}.toList()..sort();

    for (final id in keys) {
      final prev = prevById[id];
      final curr = currById[id];
      entries.add(SnapshotDeltaEntry(
        key: 'entity/$id',
        kind: prev == null
            ? SnapshotChangeKind.added
            : curr == null
                ? SnapshotChangeKind.removed
                : prev == curr
                    ? SnapshotChangeKind.unchanged
                    : SnapshotChangeKind.updated,
      ));
    }

    return SnapshotDelta(entries);
  }

  factory LeverRenderSnapshot.fromProvider(ExperimentProvider provider) {
    final entities = <LeverEntitySnapshot>[];

    for (final entity in provider.components) {
      final beam = entity.get<LeverBeamComponent>();
      if (beam != null) {
        entities.add(LeverEntitySnapshot(
          id: entity.id,
          kind: LeverComponentKind.beam,
          length: beam.length,
          pivotX: beam.pivotX,
          leftArmMax: beam.leftArmMax,
          rightArmMax: beam.rightArmMax,
        ));
        continue;
      }

      final weight = entity.get<WeightComponent>();
      if (weight != null) {
        entities.add(LeverEntitySnapshot(
          id: entity.id,
          kind: LeverComponentKind.weight,
          mass: weight.mass,
          anchorX: weight.anchorX,
        ));
      }
    }

    final result =
        provider.world.getResource<LeverSolveResult>() ??
        LeverSolveResult.empty();

    final sceneConfig =
        provider.world.getResource<LeverSceneConfig>() ??
        const LeverSceneConfig();

    final tiltDeg = result.tiltDegrees;

    return LeverRenderSnapshot(
      entities: entities,
      tiltDegrees: tiltDeg,
      balanceState: result.balanceState,
      leftMoment: result.leftMoment,
      rightMoment: result.rightMoment,
      netMoment: result.netMoment,
      beamReport: result.beamReport,
      weightReports: result.weightReports,
      sceneConfig: sceneConfig,
      tiltRadians: tiltDeg * math.pi / 180.0,
      conceptualAid: result.conceptualAid != null
          ? LeverConceptualAidSnapshot.fromData(result.conceptualAid!)
          : null,
      gravity: result.gravity,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! LeverRenderSnapshot) return false;
    if (entities.length != other.entities.length) return false;
    if (tiltDegrees != other.tiltDegrees) return false;
    if (tiltRadians != other.tiltRadians) return false;
    if (balanceState != other.balanceState) return false;
    if (leftMoment != other.leftMoment) return false;
    if (rightMoment != other.rightMoment) return false;
    if (netMoment != other.netMoment) return false;
    if (beamReport != other.beamReport) return false;
    if (conceptualAid != other.conceptualAid) return false;
    if (weightReports.length != other.weightReports.length) return false;
    for (var i = 0; i < entities.length; i++) {
      if (entities[i] != other.entities[i]) return false;
    }
    for (var i = 0; i < weightReports.length; i++) {
      if (weightReports[i] != other.weightReports[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
        Object.hashAll(entities),
        tiltDegrees,
        tiltRadians,
        balanceState,
        leftMoment,
        rightMoment,
        netMoment,
        beamReport,
        conceptualAid,
        Object.hashAll(weightReports),
      );
}
