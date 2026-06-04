/// Circuit domain canvas — renders the live ECS world (components + wires)
/// inside an InteractiveViewer.
///
/// Migrated from standalone StatelessWidget to BaseExperimentCanvas subclass
/// in T-5. Uses `useFixedSize: false` so the canvas expands to fill
/// available space (consistent with original CircuitCanvas behavior).
///
/// Physics info panel rendered via [buildOverlayWidgets].
/// Control panel via [buildControlPanel].
///
/// **SRP refactoring**: InfoPanel, ControlPanel, FormulaOverlay, and data
/// holder classes extracted to [circuit_info_panel.dart] and
/// [circuit_control_panel.dart]. This file retains only the core Canvas
/// assembly logic and CustomPainters.
library;

import 'package:flutter/material.dart';

import '../../../core/canvas/base_experiment_canvas.dart';
import '../../../core/canvas/canvas_render_config.dart';
import '../../../core/canvas/physics_draw.dart';
import '../../../core/canvas/translated_painter.dart';
import '../../../core/interactive/interactive_element.dart';
import '../../../core/interactive/interactive_element_protocol.dart';
import '../../../providers/experiment_provider.dart';
import '../ecs/circuit_ecs_components.dart';
import '../ecs/gauss_solve_system.dart';
import '../ecs/lighting_state_component.dart';
import 'circuit_control_panel.dart';
import 'circuit_info_panel.dart';
import 'circuit_render_snapshot.dart';

class CircuitCanvas extends BaseExperimentCanvas {
  CircuitCanvas({super.key, required super.world})
      : super(
          config: CanvasRenderConfig(
            minScale: 0.1,
            maxScale: 5.0,
            useFixedSize: false,
          ),
        );

  @override
  Rect? contentBounds(ExperimentProvider provider) {
    final snap = CircuitRenderSnapshot.fromProvider(provider);
    return _contentBounds(snap);
  }

  /// Compute axis-aligned bounding box of all renderable content.
  static Rect _contentBounds(CircuitRenderSnapshot snap) {
    var minX = double.infinity;
    var minY = double.infinity;
    var maxX = -double.infinity;
    var maxY = -double.infinity;
    const w = 50.0, h = 40.0;
    const vw = 40.0, vh = 50.0; // vertical battery bounding box (swapped)
    for (final c in snap.components) {
      final cw = (c.kind == ComponentKind.battery && c.isVertical) ? vw : w;
      final ch = (c.kind == ComponentKind.battery && c.isVertical) ? vh : h;
      final px = c.position.dx, py = c.position.dy;
      if (px < minX) minX = px;
      if (py < minY) minY = py;
      if (px + cw > maxX) maxX = px + cw;
      if (py + ch > maxY) maxY = py + ch;
    }
    for (final wire in snap.wires) {
      for (final p in wire.points) {
        if (p.dx < minX) minX = p.dx;
        if (p.dy < minY) minY = p.dy;
        if (p.dx > maxX) maxX = p.dx;
        if (p.dy > maxY) maxY = p.dy;
      }
    }
    if (minX.isInfinite) return Rect.zero;
    return Rect.fromLTRB(minX, minY, maxX, maxY);
  }

  @override
  List<Widget> buildPainters(
    BuildContext context,
    ExperimentProvider provider, {
    Offset contentCenterOffset = Offset.zero,
  }) {
    final snap = CircuitRenderSnapshot.fromProvider(provider);
    final off = contentCenterOffset;
    return [
      CustomPaint(
        painter: TranslatedPainter(wrap: _ConnectionPainter(snap.wires), offset: off),
        size: Size.infinite,
      ),
      CustomPaint(
        painter: TranslatedPainter(wrap: _CircuitComponentPainter(snap), offset: off),
        size: Size.infinite,
      ),
    ];
  }

  @override
  List<Widget> buildEntityWidgets(
    BuildContext context,
    ExperimentProvider provider, {
    Offset contentCenterOffset = Offset.zero,
  }) {
    final snap = CircuitRenderSnapshot.fromProvider(provider);
    final off = contentCenterOffset;
    return snap.components
        .where((c) => c.kind == ComponentKind.switch_)
        .map((comp) {
      return Positioned(
        left: comp.position.dx + off.dx,
        top: comp.position.dy + off.dy,
        child: GestureDetector(
          // 延迟 toggleSwitch 到 addPostFrameCallback，避免在 onTap gesture
          // 回调期间同步调用 notifyListeners() 导致 Consumer 重建，触发
          // mouse_tracker 的 !_debugDuringDeviceUpdate 断言。
          onTap: () {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              provider.toggleSwitch(comp.id);
            });
          },
          behavior: HitTestBehavior.opaque,
          child: SizedBox(width: 50, height: 40),
        ),
      );
    }).toList();
  }

  @override
  List<Widget> buildOverlayWidgets(
    BuildContext context,
    ExperimentProvider provider,
  ) {
    final solveResult =
        provider.world.getResource<SolveResultResource>() ??
        SolveResultResource.empty();

    final voltages = <CircuitVoltageInfo>[];
    final resistances = <CircuitResistanceInfo>[];
    final bulbs = <CircuitBulbInfo>[];

    for (final entity in provider.components) {
      final v = entity.get<VoltageSourceComponent>();
      if (v != null) {
        final comp = solveResult.perComponent[entity.id];
        voltages.add(CircuitVoltageInfo(
          entityId: entity.id,
          emf: v.voltage,
          internalR: v.internalResistance,
          actualV: comp?.voltage,
          actualI: comp?.current,
          actualP: comp?.power,
        ));
      }

      final r = entity.get<ResistanceComponent>();
      final rated = entity.get<RatedPowerComponent>();
      final comp = solveResult.perComponent[entity.id];

      // 独立电阻元件（不含 RatedPowerComponent，如电阻器）。
      // 灯泡同时有 ResistanceComponent + RatedPowerComponent，不出现在这里。
      if (r != null && rated == null) {
        final sw = entity.get<SwitchComponent>();
        final burnout = entity.get<BurnoutComponent>();
        resistances.add(CircuitResistanceInfo(
          entityId: entity.id,
          resistance: r.resistance,
          isOpen: sw?.isOpen,
          isDestroyed: burnout?.destroyed ?? false,
          ratedPower: null,
          actualV: comp?.voltage,
          actualI: comp?.current,
          actualP: comp?.power,
        ));
      }

      // 灯泡（同时有 ResistanceComponent + RatedPowerComponent）
      if (rated != null && r != null) {
        final lighting = entity.get<LightingStateComponent>();
        bulbs.add(CircuitBulbInfo(
          entityId: entity.id,
          ratedPower: rated.ratedPower,
          resistance: r.resistance,
          state: lighting?.state ?? LightingState.off,
          brightness: lighting?.brightness ?? 0.0,
          actualPower: comp?.power,
        ));
      }
    }

    return [
      Positioned(
        left: 12,
        top: 8,
        child: CircuitFormulaOverlay(result: solveResult),
      ),
      Positioned(
        right: 12,
        top: 12,
        child: CircuitInfoPanel(
          voltages: voltages,
          resistances: resistances,
          bulbs: bulbs,
          nodeVoltages: solveResult.nodeVoltages,
        ),
      ),
    ];
  }

  @override
  Widget? buildControlPanel(BuildContext context, ExperimentProvider provider) {
    return CircuitControlPanel(provider: provider);
  }

  @override
  InteractiveElementProtocol? buildInteractiveSnapshot(
    BuildContext context,
    ExperimentProvider provider, {
    Offset contentCenterOffset = Offset.zero,
  }) {
    final snap = CircuitRenderSnapshot.fromProvider(provider);
    if (contentCenterOffset == Offset.zero) return snap;
    return _OffsetSnapshot(snap, contentCenterOffset);
  }
}

/// Custom painter for circuit connection wires.
///
/// Consumes pre-computed [WireSegment]s from [CircuitRenderSnapshot].
/// Zero ECS knowledge — all orthogonal path computation happens in
/// [CircuitRenderSnapshot.fromProvider].
class _ConnectionPainter extends CustomPainter {
  final List<WireSegment> wires;
  const _ConnectionPainter(this.wires);

  @override
  void paint(Canvas canvas, Size size) {
    if (wires.isEmpty) return;

    // 线样式：不透明黑色，3px 宽度，确保在各种背景下可见
    final wirePaint = Paint()
      ..color = const Color(0xFF0F172A) // slate-900，不透明
      ..strokeWidth = 3.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final nodePaint = Paint()..color = const Color(0xFF16A34A); // 绿色节点

    for (final wire in wires) {
      // Draw wire path
      canvas.save();
      final path = Path()..moveTo(wire.points[0].dx, wire.points[0].dy);
      for (final p in wire.points.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, wirePaint);
      canvas.restore();

      // Draw green dots at intermediate joints (L-shaped corners)
      if (wire.points.length > 2) {
        for (var i = 1; i < wire.points.length - 1; i++) {
          canvas.drawCircle(wire.points[i], 3.0, nodePaint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ConnectionPainter old) {
    if (wires.length != old.wires.length) return true;
    for (var i = 0; i < wires.length; i++) {
      if (wires[i] != old.wires[i]) return true;
    }
    return false;
  }
}

/// Custom painter for circuit component symbols.
///
/// Consumes [CircuitRenderSnapshot] — zero ECS/Provider knowledge.
/// Render-state decoupled via the EGPSpace RenderSnapshot pattern.
class _CircuitComponentPainter extends CustomPainter {
  final CircuitRenderSnapshot snapshot;

  const _CircuitComponentPainter(this.snapshot);

  @override
  void paint(Canvas canvas, Size size) {
    for (final comp in snapshot.components) {
      switch (comp.kind) {
        case ComponentKind.bulb:
          PhysicsDraw.drawBulb(
            canvas,
            comp.position,
            BulbOpts(
              state: comp.lightingState,
              brightness: comp.brightness,
            ),
          );
        case ComponentKind.switch_:
          PhysicsDraw.drawSwitch(
            canvas,
            comp.position,
            SwitchOpts(isClosed: !comp.isOpen),
          );
        case ComponentKind.battery:
          PhysicsDraw.drawBattery(
            canvas,
            comp.position,
            BatteryOpts(voltage: comp.voltage, vertical: comp.isVertical),
          );
        case ComponentKind.resistor:
          PhysicsDraw.drawResistor(
            canvas,
            comp.position,
            ResistorOpts(resistance: comp.resistance),
          );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CircuitComponentPainter old) =>
      old.snapshot != snapshot;
}

/// Wraps a [CircuitRenderSnapshot] and translates all interactive hit-boxes
/// by [offset] so they align with canvas-translated content.
class _OffsetSnapshot implements InteractiveElementProtocol {
  final CircuitRenderSnapshot _inner;
  final Offset offset;

  const _OffsetSnapshot(this._inner, this.offset);

  @override
  List<InteractiveElement> discoverInteractiveElements() {
    return _inner.discoverInteractiveElements().map((e) {
      return InteractiveElement(
        id: e.id,
        hitBox: Rect.fromCenter(
          center: Offset(e.hitBox.center.dx + offset.dx,
                         e.hitBox.center.dy + offset.dy),
          width: e.hitBox.width,
          height: e.hitBox.height,
        ),
        supportedGestures: e.supportedGestures,
        role: e.role,
        metadata: Map.unmodifiable(e.metadata),
      );
    }).toList();
  }
}
