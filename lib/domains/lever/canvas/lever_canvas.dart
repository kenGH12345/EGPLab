/// Lever domain canvas — real visualization with parameter control panel.
///
/// Renders on multiple CustomPaint surfaces (one per element type,
/// §4.5.4.4 compliant):
///   1. A horizontal beam (stroked line) tilted by `tiltDegrees` around the
///      pivot point.
///   2. A triangular fulcrum below the pivot — fixed reference frame.
///   3. Each `WeightComponent` as a labeled square hanging straight down
///      from its anchor on the (tilted) beam, with a downward gravity arrow
///      whose length encodes mass.
///   4. A status header showing `balanceState`, leftMoment, rightMoment, and
///      netMoment so users see the lever-law equation alongside the picture.
///   5. Physics parameter overlay (weight details, torque breakdown).
///
/// Migrated to BaseExperimentCanvas in T-7. Uses fixed 800x600 size.
/// Status badge and physics info are rendered via [buildOverlayWidgets].
/// Control panel via [buildControlPanel].

library;

import 'package:flutter/material.dart';

import '../../../core/canvas/canvas.dart';
import '../../../core/canvas/experiment_formula_overlay.dart';
import '../../../core/ecs/ecs_index.dart';
import '../../../core/interactive/interactive_element_protocol.dart';
import '../../../providers/experiment_provider.dart';
import '../ecs/lever_components.dart';
import '../ecs/lever_systems.dart';
import 'lever_render_snapshot.dart';

class LeverCanvas extends BaseExperimentCanvas {
  LeverCanvas({super.key, required super.world})
      : super(config: CanvasRenderConfig());

  @override
  List<Widget> buildPainters(BuildContext context, ExperimentProvider provider) {
    final snapshot = LeverRenderSnapshot.fromProvider(provider);
    if (snapshot.beamReport == null) return const [];

    return [
      // Fulcrum — fixed reference frame (not tilted)
      CustomPaint(
        painter: _FulcrumPainter(snapshot: snapshot),
        size: const Size(800, 600),
      ),
      // Beam + tick marks + weights — tilted coordinate system
      CustomPaint(
        painter: _BeamPainter(snapshot: snapshot),
        size: const Size(800, 600),
      ),
      CustomPaint(
        painter: _TickMarksPainter(snapshot: snapshot),
        size: const Size(800, 600),
      ),
      CustomPaint(
        painter: _WeightPainter(snapshot: snapshot),
        size: const Size(800, 600),
      ),
      // Conceptual aids — force arrows (F₁, F₂) + moment labels (M₁, M₂)
      AidTransitionOpacity(
        visible: provider.viewRuntimeState.isCategoryVisible('lever'),
        duration: provider.viewRuntimeState.aidTransitionDuration,
        child: CustomPaint(
          painter: _ForceArrowAidPainter(
            snapshot: snapshot,
            viewRuntimeState: provider.viewRuntimeState,
          ),
          size: const Size(800, 600),
        ),
      ),
      // Conceptual aids — arm dashed lines (L₁, L₂) + length labels
      AidTransitionOpacity(
        visible: provider.viewRuntimeState.isCategoryVisible('lever'),
        duration: provider.viewRuntimeState.aidTransitionDuration,
        child: CustomPaint(
          painter: _ArmDashedAidPainter(
            snapshot: snapshot,
            viewRuntimeState: provider.viewRuntimeState,
          ),
          size: const Size(800, 600),
        ),
      ),
      // Fulcrum marker (screen coords, not tilted)
      AidTransitionOpacity(
        visible: provider.viewRuntimeState.isAidVisible('lever/fulcrum_marker'),
        duration: provider.viewRuntimeState.aidTransitionDuration,
        child: CustomPaint(
          painter: _FulcrumMarkerPainter(
            snapshot: snapshot,
            viewRuntimeState: provider.viewRuntimeState,
          ),
          size: const Size(800, 600),
        ),
      ),
      if (provider.viewRuntimeState.forceAnalysisEnabled)
        CustomPaint(
          painter: ForceAnalysisPainter(
            resource: provider.world.getResource<ForceAnalysisResource>() ??
                const ForceAnalysisResource.empty(),
          ),
          size: const Size(800, 600),
        ),
      if (provider.viewRuntimeState.motionTraceEnabled)
        CustomPaint(
          painter: MotionTracePainter(
            resource: provider.world.getResource<MotionTraceResource>() ??
                const MotionTraceResource.empty(),
          ),
          size: const Size(800, 600),
        ),
    ];
  }

  @override
  List<Widget> buildEntityWidgets(
    BuildContext context,
    ExperimentProvider provider,
  ) =>
      const [];

  @override
  List<Widget> buildOverlayWidgets(
    BuildContext context,
    ExperimentProvider provider,
  ) {
    final snapshot = LeverRenderSnapshot.fromProvider(provider);
    final beam = snapshot.entities.where((e) => e.kind == LeverComponentKind.beam).firstOrNull;

    return [
      Positioned(
        left: 12,
        top: 8,
        child: _LeverFormulaOverlay(snapshot: snapshot),
      ),
      Positioned(
        left: 12,
        top: 70,
        child: _StatusBadge(snapshot: snapshot),
      ),
      if (beam != null)
        Positioned(
          right: 12,
          top: 12,
          child: _PhysicsInfoPanel(
            snapshot: snapshot,
          ),
        ),
    ];
  }

  @override
  Widget? buildControlPanel(BuildContext context, ExperimentProvider provider) {
    return LeverControlPanel(provider: provider);
  }

  @override
  InteractiveElementProtocol? buildInteractiveSnapshot(
    BuildContext context,
    ExperimentProvider provider,
  ) {
    return LeverRenderSnapshot.fromProvider(provider);
  }
}

class _StatusBadge extends StatelessWidget {
  final LeverRenderSnapshot snapshot;
  const _StatusBadge({required this.snapshot});

  @override
  Widget build(BuildContext context) {
    final hasBeam = snapshot.entities.any((e) => e.kind == LeverComponentKind.beam);
    if (!hasBeam) {
      return const _Pill(
        text: 'No beam in scene — add a LeverBeamComponent to start.',
        color: Colors.grey,
      );
    }
    final color = switch (snapshot.balanceState) {
      'balanced' => Colors.green,
      'left_heavy' => Colors.deepOrange,
      'right_heavy' => Colors.indigo,
      _ => Colors.grey,
    };
    final label = switch (snapshot.balanceState) {
      'balanced' => '⚖ Balanced',
      'left_heavy' => '◀ Left Heavy',
      'right_heavy' => 'Right Heavy ▶',
      _ => snapshot.balanceState,
    };
    final txt =
        '$label\n'
        'τ_left  = ${snapshot.leftMoment.toStringAsFixed(2)} N·m\n'
        'τ_right = ${snapshot.rightMoment.toStringAsFixed(2)} N·m\n'
        'Δτ      = ${snapshot.netMoment.toStringAsFixed(2)} N·m';
    return _Pill(text: txt, color: color);
  }
}

class _PhysicsInfoPanel extends StatelessWidget {
  final LeverRenderSnapshot snapshot;

  const _PhysicsInfoPanel({
    required this.snapshot,
  });

  @override
  Widget build(BuildContext context) {
    final beam = snapshot.entities.where((e) => e.kind == LeverComponentKind.beam).firstOrNull;
    if (beam == null) return const SizedBox.shrink();

    final weightLines = <String>[];
    for (var i = 0; i < snapshot.weightReports.length; i++) {
      final wr = snapshot.weightReports[i];
      weightLines.add(
        'W${i + 1}(${wr.side}): m=${wr.mass.toStringAsFixed(1)} kg  '
        'd=${wr.armM.toStringAsFixed(2)} m  '
        'τ=${wr.torqueNm.toStringAsFixed(2)} N·m',
      );
    }

    final lines = [
      'L = ${beam.length.toStringAsFixed(2)} m',
      'pivot = ${beam.pivotX.toStringAsFixed(2)} m',
      'left arm = ${beam.leftArmMax.toStringAsFixed(2)} m',
      'right arm = ${beam.rightArmMax.toStringAsFixed(2)} m',
      'g = ${snapshot.gravity.toStringAsFixed(2)} m/s²',
      if (weightLines.isNotEmpty) '─── Weights ───',
      ...weightLines,
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.brown.shade50.withValues(alpha: 0.92),
        border: Border.all(color: Colors.brown.shade300, width: 1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        lines.join('\n'),
        style: TextStyle(
          color: Colors.brown.shade800,
          fontSize: 10,
          fontWeight: FontWeight.w500,
          height: 1.4,
          fontFamily: 'monospace',
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final String text;
  final Color color;
  const _Pill({required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        border: Border.all(color: color, width: 1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          height: 1.3,
        ),
      ),
    );
  }
}

/// Beam-only painter — draws the tilted beam line.
/// Consumes [LeverRenderSnapshot] — zero ECS/Provider knowledge.
/// Render-state decoupled via EGPSpace RenderSnapshot pattern.
class _BeamPainter extends CustomPainter {
  final LeverRenderSnapshot snapshot;

  const _BeamPainter({required this.snapshot});

  @override
  void paint(Canvas canvas, Size size) {
    final beamReport = snapshot.beamReport;
    if (beamReport == null) return;

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.translate(snapshot.sceneConfig.pivotScreenX, snapshot.sceneConfig.baselineY);
    canvas.rotate(snapshot.tiltRadians);

    PhysicsDraw.drawBeam(canvas, BeamOpts(
      leftX: beamReport.leftEndOffset,
      rightX: beamReport.rightEndOffset,
    ));

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BeamPainter old) =>
      old.snapshot != snapshot;
}

/// Tick marks painter — draws evenly spaced marks along the tilted beam.
class _TickMarksPainter extends CustomPainter {
  final LeverRenderSnapshot snapshot;

  const _TickMarksPainter({required this.snapshot});

  @override
  void paint(Canvas canvas, Size size) {
    final beamReport = snapshot.beamReport;
    if (beamReport == null) return;

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.translate(snapshot.sceneConfig.pivotScreenX, snapshot.sceneConfig.baselineY);
    canvas.rotate(snapshot.tiltRadians);

    PhysicsDraw.drawTickMarks(canvas, TickMarksOpts(
      leftX: beamReport.leftEndOffset,
      length: beamReport.lengthM,
      pixelsPerUnit: snapshot.sceneConfig.pixelsPerMeter,
    ));

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TickMarksPainter old) =>
      old.snapshot != snapshot;
}

/// Weight painter — draws all weights using pre-computed [WeightReport] data.
/// Zero clamp logic — all boundary constraints live in LeverResultWriteSystem.
class _WeightPainter extends CustomPainter {
  final LeverRenderSnapshot snapshot;

  const _WeightPainter({required this.snapshot});

  @override
  void paint(Canvas canvas, Size size) {
    final beamReport = snapshot.beamReport;
    if (beamReport == null) return;
    if (snapshot.weightReports.isEmpty) return;

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.translate(snapshot.sceneConfig.pivotScreenX, snapshot.sceneConfig.baselineY);
    canvas.rotate(snapshot.tiltRadians);

    final config = snapshot.sceneConfig;

    for (final wr in snapshot.weightReports) {
      // Rope
      PhysicsDraw.drawRope(canvas, RopeOpts(
        from: Offset(wr.xOnBeam, 3),
        to: Offset(wr.xOnBeam, config.ropeLength),
      ));

      // Weight block — side length from WeightReport (already clamped in System)
      final side = wr.weightSide;
      PhysicsDraw.drawBlock(canvas,
        Offset(wr.xOnBeam - side / 2, config.ropeLength),
        BlockOpts(
          width: side,
          height: side,
          label: side >= 14
              ? '${wr.mass.toStringAsFixed(wr.mass < 1 ? 2 : 1)} kg'
              : null,
        ),
      );

      // Gravity arrow — length from WeightReport (already clamped in System)
      if (wr.arrowLength > 3) {
        final arrowStartY = config.ropeLength + side + 4;
        PhysicsDraw.drawForceArrow(canvas, ForceArrowOpts(
          from: Offset(wr.xOnBeam, arrowStartY),
          to: Offset(wr.xOnBeam, arrowStartY + wr.arrowLength),
          color: Colors.red,
          strokeWidth: 1.6,
          headLength: 6,
          headWidth: 4,
        ));
      }
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _WeightPainter old) =>
      old.snapshot != snapshot;
}

/// Fulcrum painter — draws the fixed triangular support.
/// Not tilted — stays in the reference frame.
class _FulcrumPainter extends CustomPainter {
  final LeverRenderSnapshot snapshot;

  const _FulcrumPainter({required this.snapshot});

  @override
  void paint(Canvas canvas, Size size) {
    if (snapshot.beamReport == null) return;

    PhysicsDraw.drawFulcrum(canvas, FulcrumOpts(
      cx: snapshot.sceneConfig.pivotScreenX,
      cy: snapshot.sceneConfig.baselineY,
    ));
  }

  @override
  bool shouldRepaint(covariant _FulcrumPainter old) =>
      old.snapshot != snapshot;
}

/// Force arrow aid painter — draws force arrows (F₁, F₂) and moment
/// labels (M₁, M₂) in the tilted beam coordinate system.
///
/// One CustomPainter per element type — §4.5.4.4 compliant.
/// Visibility controlled by [ExperimentViewRuntimeState].
class _ForceArrowAidPainter extends CustomPainter {
  final LeverRenderSnapshot snapshot;
  final ExperimentViewRuntimeState? viewRuntimeState;

  const _ForceArrowAidPainter({
    required this.snapshot,
    this.viewRuntimeState,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final aid = snapshot.conceptualAid;
    if (aid == null) return;

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.translate(snapshot.sceneConfig.pivotScreenX, snapshot.sceneConfig.baselineY);
    canvas.rotate(snapshot.tiltRadians);

    // Force arrow F1 (left weight, red)
    if (ConceptualAidFilter.isVisible('lever/force_arrow_F1', viewRuntimeState)) {
      PhysicsDraw.drawForceArrow(canvas, ForceArrowOpts(
        from: aid.leftForceFrom,
        to: aid.leftForceTo,
        color: Colors.red,
        label: 'F₁=${aid.leftForceN.toStringAsFixed(1)}N',
        strokeWidth: 2.0,
        headLength: 8,
        headWidth: 5,
      ));
    }

    // Force arrow F2 (right weight, blue)
    if (ConceptualAidFilter.isVisible('lever/force_arrow_F2', viewRuntimeState)) {
      PhysicsDraw.drawForceArrow(canvas, ForceArrowOpts(
        from: aid.rightForceFrom,
        to: aid.rightForceTo,
        color: Colors.blue,
        label: 'F₂=${aid.rightForceN.toStringAsFixed(1)}N',
        strokeWidth: 2.0,
        headLength: 8,
        headWidth: 5,
      ));
    }

    // Moment labels M₁ and M₂ — displayed near force arrows
    if (ConceptualAidFilter.isVisible('lever/force_arrow_L1', viewRuntimeState) &&
        ConceptualAidFilter.isVisible('lever/arm_dashed_L1', viewRuntimeState)) {
      final m1 = aid.leftForceN * aid.leftArmM;
      PhysicsDraw.drawCenteredLabel(canvas,
        Offset(aid.leftForceFrom.dx - 30, aid.leftForceTo.dy + 12),
        CenteredLabelOpts(
          text: 'M₁=${m1.toStringAsFixed(2)}',
          color: Colors.red,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      );
    }
    if (ConceptualAidFilter.isVisible('lever/force_arrow_L2', viewRuntimeState) &&
        ConceptualAidFilter.isVisible('lever/arm_dashed_L2', viewRuntimeState)) {
      final m2 = aid.rightForceN * aid.rightArmM;
      PhysicsDraw.drawCenteredLabel(canvas,
        Offset(aid.rightForceFrom.dx + 30, aid.rightForceTo.dy + 12),
        CenteredLabelOpts(
          text: 'M₂=${m2.toStringAsFixed(2)}',
          color: Colors.blue,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ForceArrowAidPainter old) =>
      old.snapshot != snapshot ||
      old.viewRuntimeState != viewRuntimeState;
}

/// Arm dashed line aid painter — draws arm dashed lines (L₁, L₂) and
/// length labels in the tilted beam coordinate system.
///
/// One CustomPainter per element type — §4.5.4.4 compliant.
/// Visibility controlled by [ExperimentViewRuntimeState].
class _ArmDashedAidPainter extends CustomPainter {
  final LeverRenderSnapshot snapshot;
  final ExperimentViewRuntimeState? viewRuntimeState;

  const _ArmDashedAidPainter({
    required this.snapshot,
    this.viewRuntimeState,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final aid = snapshot.conceptualAid;
    if (aid == null) return;

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.translate(snapshot.sceneConfig.pivotScreenX, snapshot.sceneConfig.baselineY);
    canvas.rotate(snapshot.tiltRadians);

    // Arm dashed line L1 (left, red)
    if (ConceptualAidFilter.isVisible('lever/arm_dashed_L1', viewRuntimeState)) {
      PhysicsDraw.drawDashedLine(canvas, DashedLineOpts(
        from: aid.leftArmFrom,
        to: aid.leftArmTo,
        color: Colors.red.withValues(alpha: 0.7),
        strokeWidth: 1.5,
        dashLength: 6,
        gapLength: 4,
      ));
      PhysicsDraw.drawCenteredLabel(canvas,
        Offset(
          (aid.leftArmFrom.dx + aid.leftArmTo.dx) / 2,
          -14,
        ),
        CenteredLabelOpts(
          text: 'L₁=${aid.leftArmM.toStringAsFixed(2)}m',
          color: Colors.red,
          fontSize: 11,
        ),
      );
    }

    // Arm dashed line L2 (right, blue)
    if (ConceptualAidFilter.isVisible('lever/arm_dashed_L2', viewRuntimeState)) {
      PhysicsDraw.drawDashedLine(canvas, DashedLineOpts(
        from: aid.rightArmFrom,
        to: aid.rightArmTo,
        color: Colors.blue.withValues(alpha: 0.7),
        strokeWidth: 1.5,
        dashLength: 6,
        gapLength: 4,
      ));
      PhysicsDraw.drawCenteredLabel(canvas,
        Offset(
          (aid.rightArmFrom.dx + aid.rightArmTo.dx) / 2,
          -14,
        ),
        CenteredLabelOpts(
          text: 'L₂=${aid.rightArmM.toStringAsFixed(2)}m',
          color: Colors.blue,
          fontSize: 11,
        ),
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ArmDashedAidPainter old) =>
      old.snapshot != snapshot ||
      old.viewRuntimeState != viewRuntimeState;
}

/// Fulcrum marker painter — draws a small circle marker at the fulcrum
/// point in screen coordinates (not tilted).
class _FulcrumMarkerPainter extends CustomPainter {
  final LeverRenderSnapshot snapshot;
  final ExperimentViewRuntimeState? viewRuntimeState;

  const _FulcrumMarkerPainter({
    required this.snapshot,
    this.viewRuntimeState,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (!ConceptualAidFilter.isVisible('lever/fulcrum_marker', viewRuntimeState)) {
      return;
    }
    final aid = snapshot.conceptualAid;
    if (aid == null) return;

    final paint = Paint()
      ..color = Colors.amber.shade700
      ..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..color = Colors.amber.shade900
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    canvas.drawCircle(aid.fulcrumCenter, 5, paint);
    canvas.drawCircle(aid.fulcrumCenter, 5, strokePaint);

    PhysicsDraw.drawCenteredLabel(canvas,
      Offset(aid.fulcrumCenter.dx, aid.fulcrumCenter.dy + 18),
      CenteredLabelOpts(
        text: 'O',
        color: Colors.amber.shade900,
        fontSize: 13,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  @override
  bool shouldRepaint(covariant _FulcrumMarkerPainter old) =>
      old.snapshot != snapshot ||
      old.viewRuntimeState != viewRuntimeState;
}

// ── Lever Control Panel ──

class LeverControlPanel extends ExperimentControlPanel {
  const LeverControlPanel({super.key, required super.provider});

  @override
  LeverControlPanelState createState() => LeverControlPanelState();
}

class LeverControlPanelState
    extends ExperimentControlPanelState<LeverControlPanel> {
  @override
  String get panelTitle => '杠杆（杠杆平衡条件）';

  @override
  Color get accentColor => Colors.amber;

  @override
  String? get principleDescription => '杠杆平衡时，动力与动力臂的乘积等于阻力与阻力臂的乘积';

  @override
  String? get principleFormula => 'F₁ × L₁ = F₂ × L₂';

  @override
List<String> get conditionRules => ['ΣM = 0 → 平衡', 'ΣM > 0 → 左重下沉（逆时针）', 'ΣM < 0 → 右重下沉（顺时针）'];

  @override
  List<ParameterSliderConfig> buildParameterSliders() {
    final beam = _firstBeam();
    final leftWeight = _weightOnSide(left: true);
    final rightWeight = _weightOnSide(left: false);

    return [
      ParameterSliderConfig(
        label: '梁长度 L',
        unit: 'm',
        min: 0.5,
        max: 3.0,
        divisions: 50,
        initialValue: beam?.length ?? 1.0,
        displayDecimals: 2,
        onCommit: _commitBeamLength,
        color: Colors.brown,
        formula: 'L (梁总长)',
      ),
      ParameterSliderConfig(
        label: '支点位置',
        unit: 'm',
        min: 0.1,
        max: (beam?.length ?? 1.0) - 0.1,
        divisions: 50,
        initialValue: beam?.pivotX ?? 0.5,
        displayDecimals: 2,
        onCommit: _commitPivotX,
        color: Colors.grey,
        formula: 'O (支点位置)',
      ),
      ParameterSliderConfig(
        label: '左侧质量 m₁',
        unit: 'kg',
        min: 0.1,
        max: 20.0,
        divisions: 39,
        initialValue: leftWeight?.mass ?? 2.0,
        displayDecimals: 1,
        onCommit: (v) => _commitWeightMass(v, left: true),
        color: Colors.red,
        formula: 'm₁ × g × L₁',
      ),
      ParameterSliderConfig(
        label: '左侧力臂 L₁',
        unit: 'm',
        min: 0.0,
        max: (beam?.leftArmMax ?? 0.5),
        divisions: 50,
        initialValue: leftWeight != null
            ? (beam != null ? (beam.pivotX - leftWeight.anchorX).abs() : 0.3)
            : 0.3,
        displayDecimals: 2,
        onCommit: (v) => _commitWeightAnchor(v, left: true),
        color: Colors.red,
        formula: 'L₁ = |O − m₁|',
      ),
      ParameterSliderConfig(
        label: '右侧质量 m₂',
        unit: 'kg',
        min: 0.1,
        max: 20.0,
        divisions: 39,
        initialValue: rightWeight?.mass ?? 3.0,
        displayDecimals: 1,
        onCommit: (v) => _commitWeightMass(v, left: false),
        color: Colors.blue,
        formula: 'm₂ × g × L₂',
      ),
      ParameterSliderConfig(
        label: '右侧力臂 L₂',
        unit: 'm',
        min: 0.0,
        max: (beam?.rightArmMax ?? 0.5),
        divisions: 50,
        initialValue: rightWeight != null
            ? (beam != null ? (rightWeight.anchorX - beam.pivotX).abs() : 0.2)
            : 0.2,
        displayDecimals: 2,
        onCommit: (v) => _commitWeightAnchor(v, left: false),
        color: Colors.blue,
        formula: 'L₂ = |m₂ − O|',
      ),
    ];
  }

  @override
  List<DerivedQuantityConfig> buildDerivedQuantities() {
    final result =
        widget.provider.world.getResource<LeverSolveResult>() ??
        LeverSolveResult.empty();
    final reports = result.weightReports;
    final leftReport = reports.where((r) => r.side == 'L').firstOrNull;
    final rightReport = reports.where((r) => r.side == 'R').firstOrNull;
    if (leftReport == null || rightReport == null) return const [];

    final torqueLeft = leftReport.torqueNm;
    final torqueRight = rightReport.torqueNm;
    final diff = (torqueLeft - torqueRight).abs();
    final balanced = diff < 0.01;

    return [
      DerivedQuantityConfig(
        label: '左力矩 M₁',
        unit: 'N·m',
        value: torqueLeft.toStringAsFixed(2),
        color: Colors.red,
        formula: 'M₁ = m₁ × g × L₁',
      ),
      DerivedQuantityConfig(
        label: '右力矩 M₂',
        unit: 'N·m',
        value: torqueRight.toStringAsFixed(2),
        color: Colors.blue,
        formula: 'M₂ = m₂ × g × L₂',
      ),
      DerivedQuantityConfig(
        label: '力矩差 |M₁−M₂|',
        unit: 'N·m',
        value: diff.toStringAsFixed(2),
        color: balanced ? Colors.green : Colors.orange,
        formula: '|M₁ − M₂|',
      ),
      DerivedQuantityConfig(
        label: '平衡状态',
        unit: '',
        value: balanced ? '平衡 ✓' : '不平衡 ✗',
        color: balanced ? Colors.green : Colors.red,
        formula: 'M₁ = M₂ → 平衡',
      ),
    ];
  }

  LeverBeamComponent? _firstBeam() {
    for (final e in widget.provider.components) {
      final b = e.get<LeverBeamComponent>();
      if (b != null) return b;
    }
    return null;
  }

  EcsEntity? _firstBeamEntity() {
    for (final e in widget.provider.components) {
      if (e.has<LeverBeamComponent>()) return e;
    }
    return null;
  }

  WeightComponent? _weightOnSide({required bool left}) {
    final beam = _firstBeam();
    if (beam == null) return null;
    for (final e in widget.provider.components) {
      final w = e.get<WeightComponent>();
      if (w == null) continue;
      if (left && w.anchorX < beam.pivotX) return w;
      if (!left && w.anchorX >= beam.pivotX) return w;
    }
    return null;
  }

  EcsEntity? _weightEntityOnSide({required bool left}) {
    final beam = _firstBeam();
    if (beam == null) return null;
    for (final e in widget.provider.components) {
      final w = e.get<WeightComponent>();
      if (w == null) continue;
      if (left && w.anchorX < beam.pivotX) return e;
      if (!left && w.anchorX >= beam.pivotX) return e;
    }
    return null;
  }

  void _commitBeamLength(double length) {
    final entity = _firstBeamEntity();
    if (entity == null) return;
    final beam = entity.get<LeverBeamComponent>();
    if (beam == null) return;
    final clampedPivot = beam.pivotX.clamp(0.1, length - 0.1);
    widget.provider.world.replaceComponent<LeverBeamComponent>(
      entity.id,
      LeverBeamComponent(length: length, pivotX: clampedPivot),
    );
    widget.provider.tick();
  }

  void _commitPivotX(double pivotX) {
    final entity = _firstBeamEntity();
    if (entity == null) return;
    final beam = entity.get<LeverBeamComponent>();
    if (beam == null) return;
    widget.provider.world.replaceComponent<LeverBeamComponent>(
      entity.id,
      LeverBeamComponent(length: beam.length, pivotX: pivotX),
    );
    widget.provider.tick();
  }

  void _commitWeightMass(double mass, {required bool left}) {
    final entity = _weightEntityOnSide(left: left);
    if (entity == null) return;
    final w = entity.get<WeightComponent>();
    if (w == null) return;
    widget.provider.world.replaceComponent<WeightComponent>(
      entity.id,
      WeightComponent(mass: mass, anchorX: w.anchorX),
    );
    widget.provider.tick();
  }

  void _commitWeightAnchor(double armLength, {required bool left}) {
    final beam = _firstBeam();
    if (beam == null) return;
    final entity = _weightEntityOnSide(left: left);
    if (entity == null) return;
    final w = entity.get<WeightComponent>();
    if (w == null) return;
    final anchorX = left
        ? (beam.pivotX - armLength).clamp(0.0, beam.pivotX)
        : (beam.pivotX + armLength).clamp(beam.pivotX, beam.length);
    widget.provider.world.replaceComponent<WeightComponent>(
      entity.id,
      WeightComponent(mass: w.mass, anchorX: anchorX),
    );
    widget.provider.tick();
  }
}

class _LeverFormulaOverlay extends StatelessWidget {
  final LeverRenderSnapshot snapshot;

  const _LeverFormulaOverlay({required this.snapshot});

  @override
  Widget build(BuildContext context) {
    final balanced = snapshot.netMoment.abs() < 0.01;

    return ExperimentFormulaOverlay(
      config: FormulaOverlayConfig(
        title: '杠杆（杠杆平衡条件）',
        formula: 'F₁ × L₁ = F₂ × L₂',
        accentColor: Colors.amber,
        conditions: const [
      ConditionRule('ΣM=0→平衡', Colors.green),
      ConditionRule('ΣM>0→左重下沉（逆时针）', Colors.orange),
      ConditionRule('ΣM<0→右重下沉（顺时针）', Colors.red),
        ],
        metrics: [
          MetricEntry(label: 'M₁=', value: '${snapshot.leftMoment.toStringAsFixed(2)} N·m', valueColor: Colors.red),
          MetricEntry(label: 'M₂=', value: '${snapshot.rightMoment.toStringAsFixed(2)} N·m', valueColor: Colors.blue),
          MetricEntry(label: '状态=', value: balanced ? '平衡 ✓' : '不平衡 ✗', valueColor: balanced ? Colors.green : Colors.red),
        ],
      ),
    );
  }
}
