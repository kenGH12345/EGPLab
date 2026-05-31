import 'package:flutter/material.dart';

import '../../../core/canvas/physics_draw.dart';
import '../../../core/canvas/snapshot_delta.dart';
import '../../../core/ecs/ecs_index.dart';
import '../../../core/interactive/interactive.dart';
import '../../../providers/experiment_provider.dart';
import '../ecs/circuit_ecs_components.dart';
import '../ecs/connection_system.dart';
import '../ecs/lighting_state_component.dart';

/// Build an orthogonal (Manhattan) wire path between two points.
///
/// If start and end share the same x or y, returns a straight line.
/// Otherwise, routes via a single L-elbow whose corner sits at the
/// left-most endpoint's column and the other endpoint's row. The vertical
/// run therefore hugs the left-most column (the battery's left vertical edge
/// in a rectangular loop) and the horizontal run hugs the target row,
/// yielding one corner instead of a mid-span Z dog-leg. The corner is
/// direction-independent (same result whether called start→end or end→start).
List<Offset> buildOrthogonalWirePath(Offset start, Offset end) {
  if (start.dx == end.dx || start.dy == end.dy) return [start, end];

  final left = start.dx <= end.dx ? start : end;
  final right = identical(left, start) ? end : start;
  return [start, Offset(left.dx, right.dy), end];
}

/// Component kind — mirrors the render-dispatch priority in _CircuitComponentPainter.
///
/// RatedPower > Switch > VoltageSource > Resistance (same order as paint()).
enum ComponentKind { bulb, switch_, battery, resistor }

/// Per-entity render data extracted from ECS components.
///
/// Immutable snapshot consumed by [_CircuitComponentPainter].
/// Fields are co-product: only the subset relevant to [kind] is populated.
class ComponentSnapshot {
  final int id;
  final Offset position;
  final ComponentKind kind;
  final bool isVertical;

  // Battery data
  final double voltage;

  // Resistor data
  final double resistance;

  // Switch data
  final bool isOpen;

  // Bulb data
  final DrawLightingState lightingState;
  final double brightness;

  const ComponentSnapshot({
    required this.id,
    required this.position,
    required this.kind,
    this.isVertical = false,
    this.voltage = 0.0,
    this.resistance = 0.0,
    this.isOpen = true,
    this.lightingState = DrawLightingState.off,
    this.brightness = 0.0,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ComponentSnapshot &&
          id == other.id &&
          position == other.position &&
          kind == other.kind &&
          isVertical == other.isVertical &&
          voltage == other.voltage &&
          resistance == other.resistance &&
          isOpen == other.isOpen &&
          lightingState == other.lightingState &&
          brightness == other.brightness;

  @override
  int get hashCode => Object.hash(
        id, position, kind, isVertical, voltage, resistance, isOpen, lightingState, brightness,
      );
}

/// Pre-computed orthogonal wire segment for [_ConnectionPainter].
///
/// Points are computed once during snapshot extraction (via [buildOrthogonalWirePath]),
/// so the painter only needs to iterate and draw — zero ECS knowledge.
class WireSegment {
  final List<Offset> points;

  const WireSegment(this.points);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! WireSegment) return false;
    if (points.length != other.points.length) return false;
    for (var i = 0; i < points.length; i++) {
      if (points[i] != other.points[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(points);
}

/// Immutable render snapshot for the entire circuit canvas.
///
/// Extracted once per frame in [CircuitCanvas.buildPainters] via [fromProvider].
/// Both [_CircuitComponentPainter] and [_ConnectionPainter] consume this
/// instead of holding a reference to [ExperimentProvider] — achieving
/// render-state decoupling (EGPSpace RenderSnapshot pattern).
///
/// Mixin [InteractiveElementProtocol] so the Canvas interaction layer can
/// discover switch/bulb/battery/resistor elements without hard-circuit-specific
/// hit-test logic.
class CircuitRenderSnapshot
    implements InteractiveElementProtocol, DiffableRenderSnapshot<CircuitRenderSnapshot> {
  final List<ComponentSnapshot> components;
  final List<WireSegment> wires;

  const CircuitRenderSnapshot({
    required this.components,
    required this.wires,
  });

  @override
  List<InteractiveElement> discoverInteractiveElements() {
    final targets = <InteractiveElement>[];
    for (final c in components) {
      final role = switch (c.kind) {
        ComponentKind.switch_ => ElementRole.controlHandle,
        _ => ElementRole.physicalBody,
      };
      final gestures = switch (c.kind) {
        ComponentKind.switch_ => {GestureKind.tap, GestureKind.hoverEnter, GestureKind.hoverExit},
        _ => {GestureKind.tap, GestureKind.hoverEnter, GestureKind.hoverExit},
      };
      targets.add(InteractiveElement(
        id: ElementId(domain: 'circuit', localId: 'component_${c.id}'),
        hitBox: Rect.fromCenter(center: c.position, width: 44, height: 44),
        supportedGestures: gestures,
        role: role,
        metadata: {
          'entityId': c.id,
          'kind': c.kind.name,
          'voltage': c.voltage,
          'resistance': c.resistance,
          'isOpen': c.isOpen,
          'brightness': c.brightness,
        },
      ));
    }
    return targets;
  }

  @override
  SnapshotDelta diffFrom(CircuitRenderSnapshot? previous) {
    if (previous == null) {
      return SnapshotDelta([
        ...components.map(
          (c) => SnapshotDeltaEntry(
            key: 'component/${c.id}',
            kind: SnapshotChangeKind.added,
          ),
        ),
        ...List.generate(wires.length, (i) => SnapshotDeltaEntry(
          key: 'wire/$i',
          kind: SnapshotChangeKind.added,
        )),
      ]);
    }

    final entries = <SnapshotDeltaEntry>[];

    // Components — diff by id
    final prevById = {for (final c in previous.components) c.id: c};
    final currById = {for (final c in components) c.id: c};
    final keys = <int>{...prevById.keys, ...currById.keys}.toList()..sort();
    for (final id in keys) {
      entries.add(SnapshotDeltaEntry(
        key: 'component/$id',
        kind: prevById[id] == null
            ? SnapshotChangeKind.added
            : currById[id] == null
                ? SnapshotChangeKind.removed
                : prevById[id] == currById[id]
                    ? SnapshotChangeKind.unchanged
                    : SnapshotChangeKind.updated,
      ));
    }

    // Wires — index-based diff (wires have no stable ID)
    final maxWires = wires.length > previous.wires.length
        ? wires.length
        : previous.wires.length;
    for (var i = 0; i < maxWires; i++) {
      final prev = i < previous.wires.length ? previous.wires[i] : null;
      final curr = i < wires.length ? wires[i] : null;
      entries.add(SnapshotDeltaEntry(
        key: 'wire/$i',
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

  /// Extract a snapshot from the current ECS world state.
  ///
  /// Field mapping is aligned with `_CircuitComponentPainter.shouldRepaint`
  /// and `paint()` — every field compared in shouldRepaint MUST appear here.
  factory CircuitRenderSnapshot.fromProvider(ExperimentProvider provider) {
    final components = <ComponentSnapshot>[];

    for (final entity in provider.components) {
      final pos = entity.get<PositionComponent>();
      if (pos == null) continue;

      final kind = _resolveKind(entity);
      if (kind == null) continue;

      components.add(ComponentSnapshot(
        id: entity.id,
        position: Offset(pos.x, pos.y),
        kind: kind,
        isVertical: entity.get<OrientationComponent>()?.orientation ==
            ComponentOrientation.vertical,
        voltage: entity.get<VoltageSourceComponent>()?.voltage ?? 0.0,
        resistance: entity.get<ResistanceComponent>()?.resistance ?? 0.0,
        isOpen: entity.get<SwitchComponent>()?.isOpen ?? true,
        lightingState: _mapLightingState(
          entity.get<LightingStateComponent>()?.state,
        ),
        brightness: entity.get<LightingStateComponent>()?.brightness ?? 0.0,
      ));
    }

    final linesResource =
        provider.world.getResource<ConnectionLinesResource>() ??
        ConnectionLinesResource.empty();

    final wires = linesResource.lines.map((line) {
      final points = buildOrthogonalWirePath(
        Offset(line.x1, line.y1),
        Offset(line.x2, line.y2),
      );
      return WireSegment(points);
    }).toList();

    return CircuitRenderSnapshot(components: components, wires: wires);
  }

  /// Resolve component kind by the same priority as _CircuitComponentPainter.paint().
  static ComponentKind? _resolveKind(EcsEntity entity) {
    if (entity.get<RatedPowerComponent>() != null) return ComponentKind.bulb;
    if (entity.get<SwitchComponent>() != null) return ComponentKind.switch_;
    if (entity.get<VoltageSourceComponent>() != null) return ComponentKind.battery;
    if (entity.get<ResistanceComponent>() != null) return ComponentKind.resistor;
    return null;
  }

  static DrawLightingState _mapLightingState(LightingState? state) {
    return switch (state) {
      LightingState.normal => DrawLightingState.normal,
      LightingState.overload => DrawLightingState.overload,
      LightingState.destroyed => DrawLightingState.destroyed,
      _ => DrawLightingState.off,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! CircuitRenderSnapshot) return false;
    if (components.length != other.components.length) return false;
    if (wires.length != other.wires.length) return false;
    for (var i = 0; i < components.length; i++) {
      if (components[i] != other.components[i]) return false;
    }
    for (var i = 0; i < wires.length; i++) {
      if (wires[i] != other.wires[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
        Object.hashAll(components),
        Object.hashAll(wires),
      );
}
