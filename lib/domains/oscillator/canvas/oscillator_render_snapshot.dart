import 'dart:ui';

import '../../../core/canvas/snapshot_delta.dart';
import '../../../core/interactive/element_id.dart';
import '../../../core/interactive/element_role.dart';
import '../../../core/interactive/gesture_kind.dart';
import '../../../core/interactive/interactive_element.dart';
import '../../../core/interactive/interactive_element_protocol.dart';
import '../../../providers/experiment_provider.dart';
import '../ecs/oscillator_components.dart';
import '../ecs/oscillator_systems.dart';

/// Per-entity render data for the oscillator domain.
class OscillatorEntitySnapshot {
  final int id;
  final double k;
  final double m;
  final double x0;
  final double v0;
  final String integratorType;

  const OscillatorEntitySnapshot({
    required this.id,
    this.k = 10.0,
    this.m = 1.0,
    this.x0 = 0.1,
    this.v0 = 0.0,
    this.integratorType = 'rk4',
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OscillatorEntitySnapshot &&
          id == other.id &&
          k == other.k &&
          m == other.m &&
          x0 == other.x0 &&
          v0 == other.v0 &&
          integratorType == other.integratorType;

  @override
  int get hashCode =>
      Object.hash(id, k, m, x0, v0, integratorType);
}

/// Immutable render snapshot for the entire oscillator canvas.
///
/// Extracted once per frame via [fromProvider]. Painters consume this
/// instead of holding references to ECS components — achieving
/// render-state decoupling (EGPSpace RenderSnapshot pattern).
class OscillatorRenderSnapshot
    implements
        InteractiveElementProtocol,
        DiffableRenderSnapshot<OscillatorRenderSnapshot> {
  final List<OscillatorEntitySnapshot> entities;
  final double x;
  final double v;
  final double t;
  final double kineticEnergy;
  final double potentialEnergy;
  final double totalEnergy;
  final String motionState;
  final double k;
  final double m;
  final double xAnalytical;
  final double omega;
  final double period;
  final OscillatorSceneConfig sceneConfig;

  /// Pre-computed mass block center X in screen coords.
  final double massCenterX;

  /// Pre-computed mass block center Y in screen coords.
  final double massCenterY;

  /// Pre-computed mass block left edge X (for spring attachment).
  final double massLeftX;

  const OscillatorRenderSnapshot({
    required this.entities,
    required this.x,
    required this.v,
    required this.t,
    required this.kineticEnergy,
    required this.potentialEnergy,
    required this.totalEnergy,
    required this.motionState,
    required this.k,
    required this.m,
    required this.xAnalytical,
    required this.omega,
    required this.period,
    required this.sceneConfig,
    required this.massCenterX,
    required this.massCenterY,
    required this.massLeftX,
  });

  @override
  List<InteractiveElement> discoverInteractiveElements() {
    return [
      InteractiveElement(
        id: ElementId(domain: 'oscillator', localId: 'mass_block'),
        hitBox: Rect.fromCenter(
          center: Offset(massCenterX, massCenterY),
          width: sceneConfig.massBlockSide + 12,
          height: sceneConfig.massBlockSide + 12,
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
          'x': x,
          'v': v,
          't': t,
        },
      ),
    ];
  }

  @override
  SnapshotDelta diffFrom(OscillatorRenderSnapshot? previous) {
    if (previous == null) {
      return SnapshotDelta([
        const SnapshotDeltaEntry(key: 'state', kind: SnapshotChangeKind.added),
        ...entities.map(
          (e) => SnapshotDeltaEntry(
            key: 'entity/${e.id}',
            kind: SnapshotChangeKind.added,
          ),
        ),
      ]);
    }

    final entries = <SnapshotDeltaEntry>[];

    if (x != previous.x || v != previous.v || t != previous.t) {
      entries.add(
          const SnapshotDeltaEntry(key: 'state', kind: SnapshotChangeKind.updated));
    } else {
      entries.add(const SnapshotDeltaEntry(
          key: 'state', kind: SnapshotChangeKind.unchanged));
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

  factory OscillatorRenderSnapshot.fromProvider(ExperimentProvider provider) {
    final entities = <OscillatorEntitySnapshot>[];

    for (final entity in provider.components) {
      final params = entity.get<SpringParamsComponent>();
      if (params != null) {
        entities.add(OscillatorEntitySnapshot(
          id: entity.id,
          k: params.k,
          m: params.m,
          x0: params.x0,
          v0: params.v0,
          integratorType: params.integratorType,
        ));
      }
    }

    final result = provider.world.getResource<OscillatorSolveResult>() ??
        OscillatorSolveResult.empty();

    final sceneConfig = provider.world.getResource<OscillatorSceneConfig>() ??
        const OscillatorSceneConfig();

    // Compute screen coordinates for the mass block.
    // Equilibrium position = wallX + naturalSpringLength + massBlockSide/2
    // Displacement shifts mass by x * pixelsPerMeter.
    final equilibriumMassCenterX =
        sceneConfig.wallX + sceneConfig.wallWidth + 200.0;
    final displacementPx = result.x * sceneConfig.pixelsPerMeter;
    final massCenterX = equilibriumMassCenterX + displacementPx;
    final massCenterY = sceneConfig.equilibriumY;
    final massLeftX = massCenterX - sceneConfig.massBlockSide / 2;

    return OscillatorRenderSnapshot(
      entities: entities,
      x: result.x,
      v: result.v,
      t: result.t,
      kineticEnergy: result.kineticEnergy,
      potentialEnergy: result.potentialEnergy,
      totalEnergy: result.totalEnergy,
      motionState: result.motionState,
      k: result.k,
      m: result.m,
      xAnalytical: result.xAnalytical,
      omega: result.omega,
      period: result.period,
      sceneConfig: sceneConfig,
      massCenterX: massCenterX,
      massCenterY: massCenterY,
      massLeftX: massLeftX,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! OscillatorRenderSnapshot) return false;
    if (entities.length != other.entities.length) return false;
    if (x != other.x) return false;
    if (v != other.v) return false;
    if (t != other.t) return false;
    if (k != other.k) return false;
    if (m != other.m) return false;
    if (motionState != other.motionState) return false;
    for (var i = 0; i < entities.length; i++) {
      if (entities[i] != other.entities[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
        Object.hashAll(entities),
        x,
        v,
        t,
        k,
        m,
        motionState,
      );
}
