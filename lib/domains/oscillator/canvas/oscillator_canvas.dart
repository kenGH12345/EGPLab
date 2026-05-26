import 'package:flutter/material.dart';

import '../../../core/canvas/canvas.dart';
import '../../../core/interactive/interactive_element_protocol.dart';
import '../../../providers/experiment_provider.dart';
import '../ecs/oscillator_components.dart';
import '../ecs/oscillator_systems.dart';
import 'oscillator_render_snapshot.dart';

/// Oscillator domain canvas — renders wall, spring, mass block, force
/// arrows, equilibrium line and displacement ruler.
///
/// All positions are pre-computed by [OscillatorResultWriteSystem] and
/// stored in [OscillatorRenderSnapshot]. This canvas is a pure
/// "draw what the snapshot says" layer — no boundary or physics logic
/// lives here (EGPSpace §4.5.5 pattern).
class OscillatorCanvas extends BaseExperimentCanvas {
  OscillatorCanvas({super.key, required super.world})
      : super(config: CanvasRenderConfig());

  @override
  List<Widget> buildPainters(BuildContext context, ExperimentProvider provider) {
    final snapshot = OscillatorRenderSnapshot.fromProvider(provider);

    return [
      CustomPaint(
        painter: _WallPainter(snapshot: snapshot),
        size: Size(snapshot.sceneConfig.canvasWidth, snapshot.sceneConfig.canvasHeight),
      ),
      CustomPaint(
        painter: _SpringPainter(snapshot: snapshot),
        size: Size(snapshot.sceneConfig.canvasWidth, snapshot.sceneConfig.canvasHeight),
      ),
      CustomPaint(
        painter: _MassBlockPainter(snapshot: snapshot),
        size: Size(snapshot.sceneConfig.canvasWidth, snapshot.sceneConfig.canvasHeight),
      ),
      CustomPaint(
        painter: _EquilibriumLinePainter(snapshot: snapshot),
        size: Size(snapshot.sceneConfig.canvasWidth, snapshot.sceneConfig.canvasHeight),
      ),
      CustomPaint(
        painter: _DisplacementRulerPainter(snapshot: snapshot),
        size: Size(snapshot.sceneConfig.canvasWidth, snapshot.sceneConfig.canvasHeight),
      ),
      CustomPaint(
        painter: _ForceArrowPainter(snapshot: snapshot),
        size: Size(snapshot.sceneConfig.canvasWidth, snapshot.sceneConfig.canvasHeight),
      ),
      CustomPaint(
        painter: _InfoOverlayPainter(snapshot: snapshot),
        size: Size(snapshot.sceneConfig.canvasWidth, snapshot.sceneConfig.canvasHeight),
      ),
    ];
  }

  @override
  List<Widget> buildEntityWidgets(BuildContext context, ExperimentProvider provider) {
    return const [];
  }

  @override
  List<Widget> buildOverlayWidgets(BuildContext context, ExperimentProvider provider) {
    return const [];
  }

  @override
  Widget? buildControlPanel(BuildContext context, ExperimentProvider provider) {
    return OscillatorControlPanel(provider: provider);
  }

  @override
  InteractiveElementProtocol? buildInteractiveSnapshot(
    BuildContext context,
    ExperimentProvider provider,
  ) {
    return OscillatorRenderSnapshot.fromProvider(provider);
  }
}

// ─── Element painters (§4.5.4.4 — one Painter per element type) ──────

/// Draws the fixed wall/anchor on the left side.
class _WallPainter extends CustomPainter {
  final OscillatorRenderSnapshot snapshot;
  const _WallPainter({required this.snapshot});

  @override
  void paint(Canvas canvas, Size size) {
    final cfg = snapshot.sceneConfig;
    final wallRect = Rect.fromLTWH(
      cfg.wallX - cfg.wallWidth,
      cfg.equilibriumY - cfg.wallHeight / 2,
      cfg.wallWidth,
      cfg.wallHeight,
    );

    // Wall fill
    canvas.drawRect(wallRect, Paint()..color = const Color(0xFF6D4C41));

    // Wall outline
    canvas.drawRect(
      wallRect,
      Paint()
        ..color = Colors.black87
        ..strokeWidth = 1.5
        ..style = PaintingStyle.stroke,
    );

    // Hatching lines (engineering convention for fixed wall)
    final hatchPaint = Paint()
      ..color = const Color(0xFF4E342E)
      ..strokeWidth = 1.0;
    final hatchSpacing = 6.0;
    for (double y = wallRect.top; y < wallRect.bottom; y += hatchSpacing) {
      canvas.drawLine(
        Offset(wallRect.left, y),
        Offset(wallRect.left + wallRect.width, y + hatchSpacing),
        hatchPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WallPainter old) => old.snapshot != snapshot;
}

/// Draws the spring (zigzag) from the wall attachment point to the mass block.
class _SpringPainter extends CustomPainter {
  final OscillatorRenderSnapshot snapshot;
  const _SpringPainter({required this.snapshot});

  @override
  void paint(Canvas canvas, Size size) {
    final cfg = snapshot.sceneConfig;
    final springStartX = cfg.wallX;
    final springEndX = snapshot.massLeftX;
    final springY = cfg.equilibriumY;

    if (springEndX <= springStartX + 4) return;

    final paint = Paint()
      ..color = const Color(0xFF757575)
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Short horizontal lead from wall
    final leadLength = 8.0;
    canvas.drawLine(
      Offset(springStartX, springY),
      Offset(springStartX + leadLength, springY),
      paint,
    );

    // Short horizontal lead to mass
    canvas.drawLine(
      Offset(springEndX - leadLength, springY),
      Offset(springEndX, springY),
      paint,
    );

    // Zigzag coils
    final coilStartX = springStartX + leadLength;
    final coilEndX = springEndX - leadLength;
    final coilLength = coilEndX - coilStartX;
    if (coilLength <= 0) return;

    final numCoils = cfg.springCoils;
    final segWidth = coilLength / (numCoils * 2);
    final amplitude = cfg.springAmplitude;

    final path = Path();
    path.moveTo(coilStartX, springY);

    for (var i = 0; i < numCoils * 2; i++) {
      final x = coilStartX + segWidth * (i + 1);
      final y = springY + (i.isEven ? -amplitude : amplitude);
      path.lineTo(x, y);
    }

    path.lineTo(coilEndX, springY);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _SpringPainter old) => old.snapshot != snapshot;
}

/// Draws the mass block (rectangular) at the computed displacement position.
class _MassBlockPainter extends CustomPainter {
  final OscillatorRenderSnapshot snapshot;
  const _MassBlockPainter({required this.snapshot});

  @override
  void paint(Canvas canvas, Size size) {
    final cfg = snapshot.sceneConfig;
    final half = cfg.massBlockSide / 2;
    final topLeft = Offset(snapshot.massCenterX - half, snapshot.massCenterY - half);

    PhysicsDraw.drawBlock(canvas, topLeft, BlockOpts(
      width: cfg.massBlockSide,
      height: cfg.massBlockSide,
      fillColor: const Color(0xFF455A64),
      strokeColor: Colors.black87,
      strokeWidth: 1.5,
      label: '${snapshot.m.toStringAsFixed(1)}kg',
      labelColor: Colors.white,
      labelFontSize: 10,
    ));
  }

  @override
  bool shouldRepaint(covariant _MassBlockPainter old) => old.snapshot != snapshot;
}

/// Draws the equilibrium reference line (dashed vertical line at rest position).
class _EquilibriumLinePainter extends CustomPainter {
  final OscillatorRenderSnapshot snapshot;
  const _EquilibriumLinePainter({required this.snapshot});

  @override
  void paint(Canvas canvas, Size size) {
    final cfg = snapshot.sceneConfig;
    final equilibriumX = cfg.wallX + cfg.wallWidth + 200.0;

    PhysicsDraw.drawDashedLine(canvas, DashedLineOpts(
      from: Offset(equilibriumX, cfg.equilibriumY - 60),
      to: Offset(equilibriumX, cfg.equilibriumY + 60),
      color: const Color(0xFF9E9E9E),
      strokeWidth: 1.0,
      dashLength: 4.0,
      gapLength: 3.0,
    ));

    // Label "O" at the top
    PhysicsDraw.drawCenteredLabel(
      canvas,
      Offset(equilibriumX, cfg.equilibriumY - 68),
      const CenteredLabelOpts(
        text: 'O',
        color: Color(0xFF757575),
        fontSize: 11,
      ),
    );
  }

  @override
  bool shouldRepaint(covariant _EquilibriumLinePainter old) => old.snapshot != snapshot;
}

/// Draws the displacement ruler/scale beneath the mass track.
class _DisplacementRulerPainter extends CustomPainter {
  final OscillatorRenderSnapshot snapshot;
  const _DisplacementRulerPainter({required this.snapshot});

  @override
  void paint(Canvas canvas, Size size) {
    final cfg = snapshot.sceneConfig;
    final equilibriumX = cfg.wallX + cfg.wallWidth + 200.0;
    final rulerY = cfg.equilibriumY + cfg.massBlockSide / 2 + 24;
    final halfRange = 0.3 * cfg.pixelsPerMeter; // ±0.3m range

    // Horizontal baseline
    final baselinePaint = Paint()
      ..color = const Color(0xFFBDBDBD)
      ..strokeWidth = 1.0;
    canvas.drawLine(
      Offset(equilibriumX - halfRange, rulerY),
      Offset(equilibriumX + halfRange, rulerY),
      baselinePaint,
    );

    // Tick marks every 0.05m
    final tickPaint = Paint()
      ..color = const Color(0xFF9E9E9E)
      ..strokeWidth = 0.8;
    final step = 0.05 * cfg.pixelsPerMeter;

    for (double dx = -halfRange; dx <= halfRange + 0.1; dx += step) {
      final x = equilibriumX + dx;
      final isMajor = (dx / step).round() % 2 == 0;
      final tickH = isMajor ? 6.0 : 3.0;
      canvas.drawLine(
        Offset(x, rulerY),
        Offset(x, rulerY + tickH),
        tickPaint,
      );

      if (isMajor) {
        final meters = (dx / cfg.pixelsPerMeter);
        PhysicsDraw.drawCenteredLabel(
          canvas,
          Offset(x, rulerY + 14),
          CenteredLabelOpts(
            text: '${meters.toStringAsFixed(2)}m',
            color: const Color(0xFF9E9E9E),
            fontSize: 8,
            fontWeight: FontWeight.normal,
          ),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DisplacementRulerPainter old) => old.snapshot != snapshot;
}

/// Draws force arrows: restoring force F = -kx on the mass block.
class _ForceArrowPainter extends CustomPainter {
  final OscillatorRenderSnapshot snapshot;
  const _ForceArrowPainter({required this.snapshot});

  @override
  void paint(Canvas canvas, Size size) {
    final force = -snapshot.k * snapshot.x; // F = -kx
    final forcePx = PhysicsDraw.scaleForceToPixels(
      force.abs(),
      minPx: 10,
      maxPx: 60,
      forceCeiling: 50.0,
    );

    if (forcePx < 2) return;

    final arrowFrom = Offset(snapshot.massCenterX, snapshot.massCenterY);
    final direction = force > 0 ? 1.0 : -1.0;
    final arrowTo = Offset(
      snapshot.massCenterX + direction * forcePx,
      snapshot.massCenterY,
    );

    PhysicsDraw.drawForceArrow(canvas, ForceArrowOpts(
      from: arrowFrom,
      to: arrowTo,
      color: const Color(0xFFD32F2F),
      strokeWidth: 2.0,
      label: 'F=${force.abs().toStringAsFixed(2)}N',
    ));
  }

  @override
  bool shouldRepaint(covariant _ForceArrowPainter old) => old.snapshot != snapshot;
}

/// Draws info overlay: numerical state values in the top-right corner.
class _InfoOverlayPainter extends CustomPainter {
  final OscillatorRenderSnapshot snapshot;
  const _InfoOverlayPainter({required this.snapshot});

  @override
  void paint(Canvas canvas, Size size) {
    final cfg = snapshot.sceneConfig;
    double y = 20.0;
    final x = cfg.canvasWidth - 180.0;

    void drawLine(String text, {Color color = const Color(0xFF37474F)}) {
      PhysicsDraw.drawCenteredLabel(
        canvas,
        Offset(x + 80, y),
        CenteredLabelOpts(
          text: text,
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w500,
        ),
      );
      y += 16;
    }

    drawLine('t = ${snapshot.t.toStringAsFixed(2)} s');
    drawLine('x = ${snapshot.x.toStringAsFixed(4)} m');
    drawLine('v = ${snapshot.v.toStringAsFixed(4)} m/s');
    drawLine('ω = ${_omega().toStringAsFixed(2)} rad/s');
    drawLine('T = ${_period().toStringAsFixed(3)} s');
    drawLine('KE = ${snapshot.kineticEnergy.toStringAsFixed(4)} J', color: const Color(0xFFE65100));
    drawLine('PE = ${snapshot.potentialEnergy.toStringAsFixed(4)} J', color: const Color(0xFF1565C0));
    drawLine('E  = ${snapshot.totalEnergy.toStringAsFixed(4)} J', color: const Color(0xFF2E7D32));

    // Numerical error: |x_numerical - x_analytical|
    if (snapshot.t > 0) {
      final error = (snapshot.x - snapshot.xAnalytical).abs();
      drawLine('Δx = ${error.toStringAsExponential(2)}', color: const Color(0xFFAD1457));
    }
  }

  double _omega() {
    return snapshot.omega;
  }

  double _period() {
    return snapshot.period;
  }

  @override
  bool shouldRepaint(covariant _InfoOverlayPainter old) => old.snapshot != snapshot;
}

// ─── Control Panel ────────────────────────────────────────────────

class OscillatorControlPanel extends ExperimentControlPanel {
  const OscillatorControlPanel({super.key, required super.provider});

  @override
  OscillatorControlPanelState createState() => OscillatorControlPanelState();
}

class OscillatorControlPanelState
    extends ExperimentControlPanelState<OscillatorControlPanel> {
  @override
  String get panelTitle => '弹簧振子（简谐运动）';

  @override
  Color get accentColor => const Color(0xFF455A64);

  @override
  String? get principleDescription => '弹簧振子做简谐运动：回复力 F = -kx，加速度与位移成正比且方向相反';

  @override
  String? get principleFormula => 'F = -kx,  T = 2π√(m/k)';

  @override
  List<String> get conditionRules => [
    'k 越大，回复力越大，振动越快',
    'm 越大，惯性越大，振动越慢',
    'ω = √(k/m)，周期与振幅无关（等时性）',
  ];

  @override
  List<ParameterSliderConfig> buildParameterSliders() {
    return [
      ParameterSliderConfig(
        label: '弹簧常数 k',
        unit: 'N/m',
        min: 1,
        max: 100,
        divisions: 99,
        initialValue: 10.0,
        onCommit: _commitSpringK,
        color: const Color(0xFF455A64),
        formula: 'F = -kx',
      ),
      ParameterSliderConfig(
        label: '质量 m',
        unit: 'kg',
        min: 0.1,
        max: 10,
        divisions: 99,
        initialValue: 1.0,
        onCommit: _commitMass,
        color: const Color(0xFFE65100),
        formula: 'T = 2π√(m/k)',
      ),
      ParameterSliderConfig(
        label: '初始位移 x₀',
        unit: 'm',
        min: -0.3,
        max: 0.3,
        divisions: 60,
        initialValue: 0.1,
        onCommit: _commitX0,
        color: const Color(0xFF1565C0),
        formula: 'x₀ (初始偏移)',
      ),
    ];
  }

  @override
  List<DerivedQuantityConfig> buildDerivedQuantities() {
    final result = widget.provider.world.getResource<OscillatorSolveResult>() ??
        OscillatorSolveResult.empty();

    final omega = result.omega;
    final period = result.period;

    return [
      DerivedQuantityConfig(
        label: '角频率 ω',
        unit: 'rad/s',
        value: omega.toStringAsFixed(2),
        color: const Color(0xFF455A64),
        formula: 'ω = √(k/m)',
      ),
      DerivedQuantityConfig(
        label: '周期 T',
        unit: 's',
        value: period.toStringAsFixed(3),
        color: const Color(0xFF1565C0),
        formula: 'T = 2π/ω',
      ),
      DerivedQuantityConfig(
        label: '位移 x',
        unit: 'm',
        value: result.x.toStringAsFixed(4),
        color: const Color(0xFF37474F),
        formula: 'x(t)',
      ),
      DerivedQuantityConfig(
        label: '速度 v',
        unit: 'm/s',
        value: result.v.toStringAsFixed(4),
        color: const Color(0xFFE65100),
        formula: 'v = dx/dt',
      ),
      DerivedQuantityConfig(
        label: '回复力 F',
        unit: 'N',
        value: (-result.k * result.x).toStringAsFixed(3),
        color: const Color(0xFFD32F2F),
        formula: 'F = -kx',
      ),
      DerivedQuantityConfig(
        label: '动能 KE',
        unit: 'J',
        value: result.kineticEnergy.toStringAsFixed(4),
        color: const Color(0xFFE65100),
        formula: '½mv²',
      ),
      DerivedQuantityConfig(
        label: '势能 PE',
        unit: 'J',
        value: result.potentialEnergy.toStringAsFixed(4),
        color: const Color(0xFF1565C0),
        formula: '½kx²',
      ),
      DerivedQuantityConfig(
        label: '总能量 E',
        unit: 'J',
        value: result.totalEnergy.toStringAsFixed(4),
        color: const Color(0xFF2E7D32),
        formula: 'KE + PE',
      ),
      DerivedQuantityConfig(
        label: '数值误差 Δx',
        unit: 'm',
        value: (result.x - result.xAnalytical).abs().toStringAsExponential(2),
        color: const Color(0xFFAD1457),
        formula: '|x_num - x_exact|',
      ),
    ];
  }

  void _commitSpringK(double k) {
    _updateParams((old) => SpringParamsComponent(
      k: k,
      m: old.m,
      x0: old.x0,
      v0: old.v0,
      integratorType: old.integratorType,
    ));
  }

  void _commitMass(double m) {
    _updateParams((old) => SpringParamsComponent(
      k: old.k,
      m: m,
      x0: old.x0,
      v0: old.v0,
      integratorType: old.integratorType,
    ));
  }

  void _commitX0(double x0) {
    _updateParams((old) => SpringParamsComponent(
      k: old.k,
      m: old.m,
      x0: x0,
      v0: old.v0,
      integratorType: old.integratorType,
    ));
  }

  void _updateParams(SpringParamsComponent Function(SpringParamsComponent) updater) {
    // Update SpringParamsComponent on ALL entities that carry it,
    // so that the merged params seen by OscillatorDynamicsSystem
    // stay consistent when k/m are split across spring + mass_block entities.
    for (final entity in widget.provider.components) {
      final params = entity.get<SpringParamsComponent>();
      if (params == null) continue;
      final newParams = updater(params);

      widget.provider.world.replaceComponent<SpringParamsComponent>(
        entity.id,
        newParams,
      );

      // Reset state to new initial conditions
      widget.provider.world.replaceComponent<OscillatorStateComponent>(
        entity.id,
        OscillatorStateComponent(x: newParams.x0, v: newParams.v0, t: 0.0),
      );
    }
    widget.provider.tick();
  }
}
