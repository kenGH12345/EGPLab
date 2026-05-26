/// Circuit domain canvas — renders the live ECS world (components + wires)
/// inside an InteractiveViewer.
///
/// Migrated from standalone StatelessWidget to BaseExperimentCanvas subclass
/// in T-5. Uses `useFixedSize: false` so the canvas expands to fill
/// available space (consistent with original CircuitCanvas behavior).
///
/// Physics info panel rendered via [buildOverlayWidgets].
/// Control panel via [buildControlPanel].
library;

import 'package:flutter/material.dart';

import '../../../core/canvas/base_experiment_canvas.dart';
import '../../../core/canvas/canvas_render_config.dart';
import '../../../core/canvas/experiment_control_panel.dart';
import '../../../core/canvas/experiment_formula_overlay.dart';
import '../../../core/canvas/physics_draw.dart';
import '../../../core/interactive/interactive_element_protocol.dart';
import '../../../providers/experiment_provider.dart';
import '../ecs/circuit_ecs_components.dart';
import '../ecs/gauss_solve_system.dart';
import '../ecs/lighting_state_component.dart';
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
  List<Widget> buildPainters(BuildContext context, ExperimentProvider provider) {
    final snapshot = CircuitRenderSnapshot.fromProvider(provider);
    return [
      CustomPaint(
        painter: _ConnectionPainter(snapshot.wires),
        size: Size.infinite,
      ),
      CustomPaint(
        painter: _CircuitComponentPainter(snapshot),
        size: Size.infinite,
      ),
    ];
  }

  @override
  List<Widget> buildEntityWidgets(
    BuildContext context,
    ExperimentProvider provider,
  ) {
    final snapshot = CircuitRenderSnapshot.fromProvider(provider);
    return snapshot.components
        .where((c) => c.kind == ComponentKind.switch_)
        .map((comp) {
      return Positioned(
        left: comp.position.dx,
        top: comp.position.dy,
        child: GestureDetector(
          onTap: () => provider.toggleSwitch(comp.id),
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

    final voltages = <_VoltageInfo>[];
    final resistances = <_ResistanceInfo>[];
    final bulbs = <_BulbInfo>[];

    for (final entity in provider.components) {
      final v = entity.get<VoltageSourceComponent>();
      if (v != null) {
        final comp = solveResult.perComponent[entity.id];
        voltages.add(_VoltageInfo(
          entityId: entity.id,
          emf: v.voltage,
          internalR: v.internalResistance,
          actualV: comp?.voltage,
          actualI: comp?.current,
          actualP: comp?.power,
        ));
      }

      final r = entity.get<ResistanceComponent>();
      if (r != null) {
        final sw = entity.get<SwitchComponent>();
        final burnout = entity.get<BurnoutComponent>();
        final rated = entity.get<RatedPowerComponent>();
        final comp = solveResult.perComponent[entity.id];
        resistances.add(_ResistanceInfo(
          entityId: entity.id,
          resistance: r.resistance,
          isOpen: sw?.isOpen,
          isDestroyed: burnout?.destroyed ?? false,
          ratedPower: rated?.ratedPower,
          actualV: comp?.voltage,
          actualI: comp?.current,
          actualP: comp?.power,
        ));

        if (rated != null) {
          final lighting = entity.get<LightingStateComponent>();
          bulbs.add(_BulbInfo(
            entityId: entity.id,
            ratedPower: rated.ratedPower,
            resistance: r.resistance,
            state: lighting?.state ?? LightingState.off,
            brightness: lighting?.brightness ?? 0.0,
            actualPower: comp?.power,
          ));
        }
      }
    }

    return [
      Positioned(
        left: 12,
        top: 8,
        child: _CircuitFormulaOverlay(result: solveResult),
      ),
      Positioned(
        right: 12,
        top: 12,
        child: _CircuitInfoPanel(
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
    ExperimentProvider provider,
  ) {
    return CircuitRenderSnapshot.fromProvider(provider);
  }
}

// ── Data holders for info panel ──

class _VoltageInfo {
  final int entityId;
  final double emf;
  final double internalR;
  final double? actualV;
  final double? actualI;
  final double? actualP;

  const _VoltageInfo({
    required this.entityId,
    required this.emf,
    required this.internalR,
    this.actualV,
    this.actualI,
    this.actualP,
  });
}

class _ResistanceInfo {
  final int entityId;
  final double resistance;
  final bool? isOpen;
  final bool isDestroyed;
  final double? ratedPower;
  final double? actualV;
  final double? actualI;
  final double? actualP;

  const _ResistanceInfo({
    required this.entityId,
    required this.resistance,
    this.isOpen,
    required this.isDestroyed,
    this.ratedPower,
    this.actualV,
    this.actualI,
    this.actualP,
  });
}

class _BulbInfo {
  final int entityId;
  final double ratedPower;
  final double resistance;
  final LightingState state;
  final double brightness;
  final double? actualPower;

  const _BulbInfo({
    required this.entityId,
    required this.ratedPower,
    required this.resistance,
    required this.state,
    required this.brightness,
    this.actualPower,
  });
}

// ── Info Panel Widget ──

class _CircuitInfoPanel extends StatelessWidget {
  final List<_VoltageInfo> voltages;
  final List<_ResistanceInfo> resistances;
  final List<_BulbInfo> bulbs;
  final Map<String, double> nodeVoltages;

  const _CircuitInfoPanel({
    required this.voltages,
    required this.resistances,
    required this.bulbs,
    required this.nodeVoltages,
  });

  @override
  Widget build(BuildContext context) {
    if (voltages.isEmpty && resistances.isEmpty && bulbs.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.grey.shade50,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: Text('No circuit components in scene',
            style: TextStyle(color: Colors.grey.shade500, fontSize: 11)),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (voltages.isNotEmpty) ...[
          _sectionHeader('电压源', Colors.orange),
          ...voltages.asMap().entries.map((e) => _voltageCard(e.key, e.value)),
        ],
        if (resistances.isNotEmpty) ...[
          _sectionHeader('电阻', Colors.blue),
          ...resistances.asMap().entries.map((e) => _resistanceCard(e.key, e.value)),
        ],
        if (bulbs.isNotEmpty) ...[
          _sectionHeader('灯泡', Colors.amber),
          ...bulbs.asMap().entries.map((e) => _bulbCard(e.key, e.value)),
        ],
        if (nodeVoltages.isNotEmpty) ...[
          _sectionHeader('节点电压', Colors.teal),
          ...nodeVoltages.entries.map((e) => _kvRow(e.key, e.value, 'V', Colors.teal)),
        ],
      ],
    );
  }

  Widget _sectionHeader(String title, Color color) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Row(
        children: [
          Container(width: 3, height: 12, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(1.5))),
          const SizedBox(width: 6),
          Text(title, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.black87)),
        ],
      ),
    );
  }

  Widget _voltageCard(int idx, _VoltageInfo v) {
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.orange.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('V${idx + 1}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
              Text('EMF=${v.emf.toStringAsFixed(1)}V', style: const TextStyle(fontSize: 10, fontFamily: 'monospace')),
            ],
          ),
          if (v.actualV != null) ...[
            const SizedBox(height: 2),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('U=${v.actualV!.toStringAsFixed(2)}V', style: TextStyle(fontSize: 9, color: Colors.grey.shade700, fontFamily: 'monospace')),
                Text('I=${v.actualI!.toStringAsFixed(3)}A', style: TextStyle(fontSize: 9, color: Colors.grey.shade700, fontFamily: 'monospace')),
                Text('P=${v.actualP!.toStringAsFixed(2)}W', style: TextStyle(fontSize: 9, color: Colors.grey.shade700, fontFamily: 'monospace')),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _resistanceCard(int idx, _ResistanceInfo r) {
    var status = '';
    Color statusColor = Colors.blue;
    if (r.isOpen == true) { status = ' [断开]'; statusColor = Colors.grey; }
    if (r.isDestroyed) { status = ' [烧毁]'; statusColor = Colors.red; }

    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: statusColor.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('R${idx + 1}$status', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: statusColor)),
              Text('${r.resistance.toStringAsFixed(1)}Ω', style: const TextStyle(fontSize: 10, fontFamily: 'monospace')),
            ],
          ),
          if (r.actualV != null) ...[
            const SizedBox(height: 2),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('U=${r.actualV!.toStringAsFixed(2)}V', style: TextStyle(fontSize: 9, color: Colors.grey.shade700, fontFamily: 'monospace')),
                Text('I=${r.actualI!.toStringAsFixed(3)}A', style: TextStyle(fontSize: 9, color: Colors.grey.shade700, fontFamily: 'monospace')),
                Text('P=${r.actualP!.toStringAsFixed(2)}W', style: TextStyle(fontSize: 9, color: Colors.grey.shade700, fontFamily: 'monospace')),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _bulbCard(int idx, _BulbInfo b) {
    final stateLabel = switch (b.state) {
      LightingState.off => '熄灭',
      LightingState.normal => '正常',
      LightingState.overload => '过载',
      LightingState.destroyed => '烧毁',
    };
    final stateColor = switch (b.state) {
      LightingState.off => Colors.grey,
      LightingState.normal => Colors.green,
      LightingState.overload => Colors.orange,
      LightingState.destroyed => Colors.red,
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: stateColor.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('B${idx + 1} $stateLabel', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: stateColor)),
              Text('P_rated=${b.ratedPower.toStringAsFixed(1)}W', style: TextStyle(fontSize: 9, fontFamily: 'monospace')),
            ],
          ),
          if (b.actualPower != null) ...[
            const SizedBox(height: 2),
            Text('P_actual=${b.actualPower!.toStringAsFixed(2)}W  brightness=${b.brightness.toStringAsFixed(2)}',
                style: TextStyle(fontSize: 9, color: Colors.grey.shade700, fontFamily: 'monospace')),
          ],
        ],
      ),
    );
  }

  Widget _kvRow(String key, double value, String unit, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(
        children: [
          Container(width: 3, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(1.5))),
          const SizedBox(width: 6),
          Expanded(child: Text(key, style: TextStyle(fontSize: 10, color: Colors.grey.shade700))),
          Text('${value.toStringAsFixed(2)} $unit', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, fontFamily: 'monospace')),
        ],
      ),
    );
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
    for (final wire in wires) {
      PhysicsDraw.drawWire(
        canvas,
        WireOpts(
          points: wire.points,
          color: Colors.black54,
          strokeWidth: 2.0,
        ),
      );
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
            BatteryOpts(voltage: comp.voltage),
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

// ── Circuit Control Panel ──

class CircuitControlPanel extends ExperimentControlPanel {
  const CircuitControlPanel({super.key, required super.provider});

  @override
  CircuitControlPanelState createState() => CircuitControlPanelState();
}

class CircuitControlPanelState
    extends ExperimentControlPanelState<CircuitControlPanel> {
  @override
  String get panelTitle => '电路（欧姆定律）';

  @override
  Color get accentColor => Colors.orange;

  @override
  String? get principleDescription => '导体中的电流与导体两端的电压成正比，与导体的电阻成反比';

  @override
  String? get principleFormula => 'I = U / R';

  @override
  List<String> get conditionRules => ['P = UI = I²R', '串联: R = R₁+R₂', '并联: 1/R = 1/R₁+1/R₂'];
  @override
  List<ParameterSliderConfig> buildParameterSliders() {
    final configs = <ParameterSliderConfig>[];

    final voltageSources = widget.provider.world
        .query1<VoltageSourceComponent>()
        .toList();

    for (var i = 0; i < voltageSources.length; i++) {
      final (id, v) = voltageSources[i];
      final idx = i;
      configs.add(ParameterSliderConfig(
        label: '电压源${idx + 1} EMF',
        unit: 'V',
        min: 0.0,
        max: 24.0,
        divisions: 48,
        initialValue: v.voltage,
        displayDecimals: 1,
        onCommit: (val) => _commitVoltage(id, val),
        color: Colors.orange,
        formula: 'U = EMF − Ir',
      ));
    }

    final resistances = widget.provider.world
        .query1<ResistanceComponent>()
        .toList();

    var rIdx = 0;
    for (final (id, r) in resistances) {
      final sw = widget.provider.world.getEntity(id)?.get<SwitchComponent>();
      final burnout =
          widget.provider.world.getEntity(id)?.get<BurnoutComponent>();
      if (sw != null || burnout != null) continue;

      final idx = rIdx;
      configs.add(ParameterSliderConfig(
        label: '电阻${idx + 1} R',
        unit: 'Ω',
        min: 1.0,
        max: 1000.0,
        divisions: 100,
        initialValue: r.resistance,
        displayDecimals: 0,
        onCommit: (val) => _commitResistance(id, val),
        color: Colors.blue,
        formula: 'I = U / R',
      ));
      rIdx++;
    }

    return configs;
  }

  @override
  List<DerivedQuantityConfig> buildDerivedQuantities() {
    final solveResult =
        widget.provider.world.getResource<SolveResultResource>() ??
        SolveResultResource.empty();

    final results = <DerivedQuantityConfig>[];

    for (final entity in widget.provider.components) {
      final v = entity.get<VoltageSourceComponent>();
      if (v != null) {
        final comp = solveResult.perComponent[entity.id];
        results.add(DerivedQuantityConfig(
          label: 'EMF',
          unit: 'V',
          value: v.voltage.toStringAsFixed(1),
          color: Colors.orange,
          formula: '电动势',
        ));
        if (comp != null) {
          results.add(DerivedQuantityConfig(
            label: '总电流 I',
            unit: 'A',
            value: comp.current.toStringAsFixed(3),
            color: Colors.deepOrange,
            formula: 'I = U / R_total',
          ));
        }
      }

      final r = entity.get<ResistanceComponent>();
      if (r != null && entity.get<SwitchComponent>() == null && !(entity.get<BurnoutComponent>()?.destroyed ?? false)) {
        final comp = solveResult.perComponent[entity.id];
        if (comp != null) {
          results.add(DerivedQuantityConfig(
            label: 'R=${r.resistance.toStringAsFixed(0)}Ω  U',
            unit: 'V',
            value: comp.voltage.toStringAsFixed(2),
            color: Colors.blue,
            formula: 'U = IR',
          ));
        }
      }
    }

    return results;
  }

  void _commitVoltage(int entityId, double voltage) {
    final world = widget.provider.world;
    final entity = world.getEntity(entityId);
    if (entity == null) return;
    final v = entity.get<VoltageSourceComponent>();
    if (v == null) return;
    world.replaceComponent<VoltageSourceComponent>(
      entityId,
      VoltageSourceComponent(
        voltage: voltage,
        internalResistance: v.internalResistance,
      ),
    );
    widget.provider.tick();
  }

  void _commitResistance(int entityId, double resistance) {
    final world = widget.provider.world;
    final entity = world.getEntity(entityId);
    if (entity == null) return;
    final r = entity.get<ResistanceComponent>();
    if (r == null) return;
    world.replaceComponent<ResistanceComponent>(
      entityId,
      ResistanceComponent(resistance: resistance),
    );
    widget.provider.tick();
  }
}

class _CircuitFormulaOverlay extends StatelessWidget {
  final SolveResultResource result;

  const _CircuitFormulaOverlay({required this.result});

  @override
  Widget build(BuildContext context) {
    double totalI = 0;
    double totalV = 0;
    for (final comp in result.perComponent.values) {
      totalI += comp.current.abs();
      totalV += comp.voltage.abs();
    }

    return ExperimentFormulaOverlay(
      config: FormulaOverlayConfig(
        title: '电路（欧姆定律）',
        formula: 'I = U/R',
        accentColor: Colors.orange,
        conditions: const [
          ConditionRule('P=UI=I²R', Colors.deepOrange),
          ConditionRule('串联电阻', Colors.brown),
          ConditionRule('并联电阻', Colors.teal),
        ],
        metrics: [
          MetricEntry(label: 'I=', value: '${totalI.toStringAsFixed(2)} A', valueColor: Colors.orange),
          MetricEntry(label: 'U=', value: '${totalV.toStringAsFixed(1)} V', valueColor: Colors.orange.shade300),
        ],
      ),
    );
  }
}