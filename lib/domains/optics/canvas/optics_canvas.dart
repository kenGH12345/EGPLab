/// Optics domain canvas — renders surfaces (mirrors / refractive interfaces)
/// and the ray segments produced by the optics solver pipeline.
///
/// Migrated to BaseExperimentCanvas in T-6. Uses fixed 800x600 size.
/// TIR badge and physics info panel rendered via [buildOverlayWidgets].
/// Control panel via [buildControlPanel].
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/canvas/canvas.dart';
import '../../../core/canvas/experiment_formula_overlay.dart';

import '../../../core/ecs/ecs_index.dart';
import '../../../core/interactive/interactive_element_protocol.dart';
import '../../../providers/experiment_provider.dart';
import '../ecs/optics_components.dart';
import 'optics_render_snapshot.dart';

class OpticsCanvas extends BaseExperimentCanvas {
  OpticsCanvas({super.key, required super.world})
      : super(config: CanvasRenderConfig());

  @override
  List<Widget> buildPainters(BuildContext context, ExperimentProvider provider) {
    final snapshot = OpticsRenderSnapshot.fromProvider(provider);

    return [
      // Mirrors — solid grey lines (bottom layer among scene elements)
      CustomPaint(
        painter: _MirrorPainter(mirrors: snapshot.mirrors),
        size: const Size(800, 600),
      ),
      // Refractive surfaces — dashed cyan lines
      CustomPaint(
        painter: _RefractiveSurfacePainter(surfaces: snapshot.refractive),
        size: const Size(800, 600),
      ),
      // Ray segments — colored by kind (incident/reflected/refracted)
      CustomPaint(
        painter: _RaySegmentPainter(segments: snapshot.segments),
        size: const Size(800, 600),
      ),
      // Light sources — filled amber circles (topmost)
      CustomPaint(
        painter: _LightSourcePainter(sources: snapshot.lightSources),
        size: const Size(800, 600),
      ),
      // Conceptual aids — normal lines + angle arcs (§4.5.4.4)
      AidTransitionOpacity(
        visible: provider.viewRuntimeState.isCategoryVisible('optics'),
        duration: provider.viewRuntimeState.aidTransitionDuration,
        child: CustomPaint(
          painter: _ConceptualAidPainter(
            aids: snapshot.conceptualAids,
            viewRuntimeState: provider.viewRuntimeState,
          ),
          size: const Size(800, 600),
        ),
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
    final snapshot = OpticsRenderSnapshot.fromProvider(provider);

    final widgets = <Widget>[];

    if (snapshot.totalInternalReflection) {
      widgets.add(
        const Positioned(
          top: 8,
          left: 8,
          child: _TirWarning(),
        ),
      );
    }

    widgets.add(
      Positioned(
        right: 12,
        top: 12,
        child: _OpticsInfoPanel(snapshot: snapshot),
      ),
    );

    widgets.add(
      Positioned(
        left: 12,
        top: 8,
        child: _OpticsFormulaOverlay(snapshot: snapshot),
      ),
    );

    return widgets;
  }

  @override
  Widget? buildControlPanel(BuildContext context, ExperimentProvider provider) {
    return OpticsControlPanel(provider: provider);
  }

  @override
  InteractiveElementProtocol? buildInteractiveSnapshot(
    BuildContext context,
    ExperimentProvider provider,
  ) {
    return OpticsRenderSnapshot.fromProvider(provider);
  }
}

class _TirWarning extends StatelessWidget {
  const _TirWarning();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.deepOrange.withValues(alpha: 0.12),
        border: Border.all(color: Colors.deepOrange, width: 1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: const Text(
        '⚠️ 全反射 Total Internal Reflection',
        style: TextStyle(
          color: Colors.deepOrange,
          fontWeight: FontWeight.bold,
          fontSize: 11,
        ),
      ),
    );
  }
}

class _OpticsInfoPanel extends StatelessWidget {
  final OpticsRenderSnapshot snapshot;

  const _OpticsInfoPanel({required this.snapshot});

  @override
  Widget build(BuildContext context) {
    final lines = <String>[];

    if (snapshot.lightSources.isNotEmpty) {
      lines.add('─── Light Sources ───');
      for (var i = 0; i < snapshot.lightSources.length; i++) {
        final light = snapshot.lightSources[i];
        final dirRad = light.directionDeg * math.pi / 180.0;
        lines.add(
          'S${i + 1}: θ=${light.directionDeg.toStringAsFixed(1)}°  '
          'pos=(${light.position.dx.toStringAsFixed(0)}, ${light.position.dy.toStringAsFixed(0)})',
        );
        lines.add(
          '    dir=(${math.cos(dirRad).toStringAsFixed(2)}, '
          '${math.sin(dirRad).toStringAsFixed(2)})  '
          'maxD=${light.maxDistance.toStringAsFixed(0)} px',
        );
      }
    }

    if (snapshot.mirrors.isNotEmpty) {
      lines.add('─── Mirrors ───');
      for (var i = 0; i < snapshot.mirrors.length; i++) {
        final m = snapshot.mirrors[i];
        final dx = m.x2 - m.x1;
        final dy = m.y2 - m.y1;
        final len = math.sqrt(dx * dx + dy * dy);
        final angleDeg = math.atan2(dy, dx) * 180 / math.pi;
        lines.add(
          'M${i + 1}: (${m.x1.toStringAsFixed(0)},${m.y1.toStringAsFixed(0)})'
          '→(${m.x2.toStringAsFixed(0)},${m.y2.toStringAsFixed(0)})  '
          'L=${len.toStringAsFixed(1)}  '
          '∠=${angleDeg.toStringAsFixed(1)}°',
        );
      }
    }

    if (snapshot.refractive.isNotEmpty) {
      lines.add('─── Refractive Surfaces ───');
      for (var i = 0; i < snapshot.refractive.length; i++) {
        final r = snapshot.refractive[i];
        lines.add(
          'R${i + 1}: '
          '(${r.x1.toStringAsFixed(0)},${r.y1.toStringAsFixed(0)})'
          '→(${r.x2.toStringAsFixed(0)},${r.y2.toStringAsFixed(0)})',
        );
      }
    }

    if (snapshot.segments.isNotEmpty) {
      lines.add('─── Ray Segments ───');
      lines.add('total: ${snapshot.segments.length}');
      final byKind = <String, int>{};
      for (final s in snapshot.segments) {
        byKind[s.kind] = (byKind[s.kind] ?? 0) + 1;
      }
      for (final entry in byKind.entries) {
        lines.add('  ${entry.key}: ${entry.value}');
      }
    }

    if (snapshot.totalInternalReflection) {
      lines.add('─── TIR ───');
      lines.add('θ_i > θ_c → 全反射');
    }

    if (lines.isEmpty) {
      lines.add('No optics components in scene');
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.indigo.shade50.withValues(alpha: 0.92),
        border: Border.all(color: Colors.indigo.shade300, width: 1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        lines.join('\n'),
        style: TextStyle(
          color: Colors.indigo.shade800,
          fontSize: 10,
          fontWeight: FontWeight.w500,
          height: 1.4,
          fontFamily: 'monospace',
        ),
      ),
    );
  }
}

class _OpticsFormulaOverlay extends StatelessWidget {
  final OpticsRenderSnapshot snapshot;

  const _OpticsFormulaOverlay({required this.snapshot});

  @override
  Widget build(BuildContext context) {
    return ExperimentFormulaOverlay(
      config: FormulaOverlayConfig(
        title: '光学（折射定律）',
        formula: 'n₁ sin θ₁ = n₂ sin θ₂',
        accentColor: Colors.purple,
        conditions: const [
          ConditionRule('折射角减小', Colors.blue),
          ConditionRule('临界角', Colors.orange),
          ConditionRule('全反射', Colors.red),
        ],
        metrics: [
          MetricEntry(label: '光线数=', value: '${snapshot.segments.length}', valueColor: Colors.purple),
          MetricEntry(label: '全反射=', value: snapshot.totalInternalReflection ? '是' : '否', valueColor: snapshot.totalInternalReflection ? Colors.red : Colors.green),
        ],
      ),
    );
  }
}
/// Mirror-only painter — draws each mirror as a solid thick grey line.
/// One element type, one Painter (§4.5.4.4).
class _MirrorPainter extends CustomPainter {
  final List<RaySegmentSnapshot> mirrors;

  const _MirrorPainter({required this.mirrors});

  @override
  void paint(Canvas canvas, Size size) {
    for (final m in mirrors) {
      PhysicsDraw.drawLightRay(canvas, LightRayOpts(
        from: m.from,
        to: m.to,
        color: Colors.grey.shade700,
        strokeWidth: 4.0,
      ));
    }
  }

  @override
  bool shouldRepaint(covariant _MirrorPainter old) {
    if (mirrors.length != old.mirrors.length) return true;
    for (var i = 0; i < mirrors.length; i++) {
      if (mirrors[i] != old.mirrors[i]) return true;
    }
    return false;
  }
}

/// Refractive-surface-only painter — draws each surface as a dashed cyan line.
/// One element type, one Painter (§4.5.4.4).
class _RefractiveSurfacePainter extends CustomPainter {
  final List<RaySegmentSnapshot> surfaces;

  const _RefractiveSurfacePainter({required this.surfaces});

  @override
  void paint(Canvas canvas, Size size) {
    for (final r in surfaces) {
      PhysicsDraw.drawDashedLine(canvas, DashedLineOpts(
        from: r.from,
        to: r.to,
        color: Colors.cyan,
        strokeWidth: 2.5,
      ));
    }
  }

  @override
  bool shouldRepaint(covariant _RefractiveSurfacePainter old) {
    if (surfaces.length != old.surfaces.length) return true;
    for (var i = 0; i < surfaces.length; i++) {
      if (surfaces[i] != old.surfaces[i]) return true;
    }
    return false;
  }
}

/// Ray-segment-only painter — draws each segment colored by kind.
/// One element type, one Painter (§4.5.4.4).
class _RaySegmentPainter extends CustomPainter {
  final List<RaySegmentSnapshot> segments;

  static Color _colorFor(String kind) => switch (kind) {
    'incident' => const Color(0xFFFFD740),
    'reflected' => Colors.orange,
    'refracted' => Colors.lightBlueAccent,
    _ => Colors.white,
  };

  const _RaySegmentPainter({required this.segments});

  @override
  void paint(Canvas canvas, Size size) {
    for (final seg in segments) {
      PhysicsDraw.drawLightRay(canvas, LightRayOpts(
        from: seg.from,
        to: seg.to,
        color: _colorFor(seg.kind),
      ));
    }
  }

  @override
  bool shouldRepaint(covariant _RaySegmentPainter old) {
    if (segments.length != old.segments.length) return true;
    for (var i = 0; i < segments.length; i++) {
      if (segments[i] != old.segments[i]) return true;
    }
    return false;
  }
}

/// Light-source-only painter — draws each source as a filled amber circle.
/// One element type, one Painter (§4.5.4.4).
class _LightSourcePainter extends CustomPainter {
  final List<LightSourceSnapshot> sources;

  const _LightSourcePainter({required this.sources});

  @override
  void paint(Canvas canvas, Size size) {
    for (final ls in sources) {
      PhysicsDraw.drawLightSource(canvas, LightSourceOpts(center: ls.position));
    }
  }

  @override
  bool shouldRepaint(covariant _LightSourcePainter old) {
    if (sources.length != old.sources.length) return true;
    for (var i = 0; i < sources.length; i++) {
      if (sources[i] != old.sources[i]) return true;
    }
    return false;
  }
}

/// Conceptual-aid painter — renders normal lines, incidence angle arcs,
/// and reflection angle arcs for each ray-surface hit point.
///
/// Implements the three conceptualAids declared in physics.json
/// for optics_reflection: normal_line, incidence_angle_arc,
/// reflection_angle_arc.
/// One Painter per conceptual aid type (§4.5.4.4).
/// Visibility controlled by [ExperimentViewRuntimeState] (P0 T-1).
class _ConceptualAidPainter extends CustomPainter {
  final List<ConceptualAidSnapshot> aids;
  final ExperimentViewRuntimeState? viewRuntimeState;

  static const double _normalLength = 60.0;
  static const double _arcRadius = 30.0;

  const _ConceptualAidPainter({
    required this.aids,
    this.viewRuntimeState,
  });

  @override
  void paint(Canvas canvas, Size size) {
    for (final aid in aids) {
      if (ConceptualAidFilter.isVisible('optics/normal_line', viewRuntimeState)) {
        _drawNormalLine(canvas, aid);
      }
      if (ConceptualAidFilter.isVisible('optics/incidence_angle_arc', viewRuntimeState)) {
        _drawIncidenceAngleArc(canvas, aid);
      }
      if (ConceptualAidFilter.isVisible('optics/reflection_angle_arc', viewRuntimeState)) {
        _drawReflectionAngleArc(canvas, aid);
      }
    }
  }

  void _drawNormalLine(Canvas canvas, ConceptualAidSnapshot aid) {
    final dx = _normalLength * math.cos(aid.normalRad);
    final dy = _normalLength * math.sin(aid.normalRad);
    PhysicsDraw.drawDashedLine(canvas, DashedLineOpts(
      from: aid.hitPoint - Offset(dx, dy),
      to: aid.hitPoint + Offset(dx, dy),
      color: const Color(0xFF888888),
      strokeWidth: 1.0,
      dashLength: 6,
      gapLength: 4,
    ));
  }

  void _drawIncidenceAngleArc(Canvas canvas, ConceptualAidSnapshot aid) {
    // Arc from normal direction to incident ray direction (reversed,
    // since we want the angle between the incoming ray and the normal).
    final incidentReversed = aid.incidentDirRad + math.pi;
    PhysicsDraw.drawAngleArc(canvas, AngleArcOpts(
      center: aid.hitPoint,
      startAngleRad: aid.normalRad,
      endAngleRad: incidentReversed,
      radius: _arcRadius,
      color: const Color(0xFFFF9800),
      strokeWidth: 1.5,
      label: 'θᵢ',
      labelFontSize: 12.0,
    ));
  }

  void _drawReflectionAngleArc(Canvas canvas, ConceptualAidSnapshot aid) {
    // Arc from normal direction (opposite side) to reflected ray direction.
    final normalOpposite = aid.normalRad + math.pi;
    PhysicsDraw.drawAngleArc(canvas, AngleArcOpts(
      center: aid.hitPoint,
      startAngleRad: normalOpposite,
      endAngleRad: aid.reflectedDirRad,
      radius: _arcRadius - 4,
      color: const Color(0xFFFF9800),
      strokeWidth: 1.5,
      label: 'θᵣ',
      labelFontSize: 12.0,
    ));
  }

  @override
  bool shouldRepaint(covariant _ConceptualAidPainter old) {
    if (viewRuntimeState != old.viewRuntimeState) return true;
    if (aids.length != old.aids.length) return true;
    for (var i = 0; i < aids.length; i++) {
      if (aids[i] != old.aids[i]) return true;
    }
    return false;
  }
}

// ── Optics Control Panel ──

class OpticsControlPanel extends ExperimentControlPanel {
  const OpticsControlPanel({super.key, required super.provider});

  @override
  OpticsControlPanelState createState() => OpticsControlPanelState();
}

class OpticsControlPanelState
    extends ExperimentControlPanelState<OpticsControlPanel> {
  @override
  String get panelTitle => '光学（反射与折射）';

  @override
  Color get accentColor => Colors.purple;

  @override
  String? get principleDescription => '光从一种介质进入另一种介质时，入射角与折射角遵循斯涅尔定律';

  @override
  String? get principleFormula => 'n₁ sin θ₁ = n₂ sin θ₂';

  @override
  List<String> get conditionRules => ['θ₁ > θc → 全反射', 'θ₁ = θc → 临界角', 'n₁ < n₂ → 折射角减小'];
  @override
  List<ParameterSliderConfig> buildParameterSliders() {
    final configs = <ParameterSliderConfig>[];

    final lights = widget.provider.world
        .query2<LightSourceComponent, PositionComponent>()
        .toList();
    for (var i = 0; i < lights.length; i++) {
      final (id, light, _) = lights[i];
      final idx = i;
      configs.add(ParameterSliderConfig(
        label: '光源${idx + 1}角度',
        unit: '°',
        min: 0,
        max: 360,
        divisions: 72,
        initialValue: light.directionDeg,
        displayDecimals: 1,
        onCommit: (v) => _commitLightDirection(id, v),
        color: Colors.amber,
        formula: '入射角 θ₁',
      ));
    }

    final refractive = widget.provider.world
        .query1<RefractiveSurfaceComponent>()
        .toList();
    for (var i = 0; i < refractive.length; i++) {
      final (id, surface) = refractive[i];
      final idx = i;
      configs.add(ParameterSliderConfig(
        label: '介质${idx + 1}折射率 n',
        unit: '',
        min: 1.0,
        max: 2.5,
        divisions: 30,
        initialValue: surface.refractiveIndex,
        displayDecimals: 2,
        onCommit: (v) => _commitRefractiveIndex(id, v),
        color: Colors.cyan,
        formula: 'n = c / v',
      ));
    }

    return configs;
  }

  @override
  List<DerivedQuantityConfig> buildDerivedQuantities() {
    final refractive = widget.provider.world
        .query1<RefractiveSurfaceComponent>()
        .toList();
    if (refractive.isEmpty) return const [];

    final results = <DerivedQuantityConfig>[];
    for (var i = 0; i < refractive.length; i++) {
      final (_, surface) = refractive[i];
      final n = surface.refractiveIndex;
      final critAngle = n > 1.0 ? (90.0 / n) : 90.0;
      results.add(DerivedQuantityConfig(
        label: '介质${i + 1}折射率',
        unit: '',
        value: n.toStringAsFixed(2),
        color: Colors.cyan,
        formula: 'n = c / v',
      ));
      results.add(DerivedQuantityConfig(
        label: '介质${i + 1}临界角',
        unit: '°',
        value: critAngle.toStringAsFixed(1),
        color: Colors.purple,
        formula: 'θc = arcsin(1/n)',
      ));
    }

    results.add(const DerivedQuantityConfig(
      label: '斯涅尔定律',
      unit: '',
      value: 'n₁sinθ₁=n₂sinθ₂',
      color: Colors.indigo,
      formula: '折射定律',
    ));

    return results;
  }

  void _commitLightDirection(int entityId, double directionDeg) {
    final world = widget.provider.world;
    final entity = world.getEntity(entityId);
    if (entity == null) return;
    final light = entity.get<LightSourceComponent>();
    if (light == null) return;
    world.replaceComponent<LightSourceComponent>(
      entityId,
      LightSourceComponent(
        directionDeg: directionDeg,
        maxDistance: light.maxDistance,
      ),
    );
    widget.provider.tick();
  }

  void _commitRefractiveIndex(int entityId, double refractiveIndex) {
    final world = widget.provider.world;
    final entity = world.getEntity(entityId);
    if (entity == null) return;
    final surface = entity.get<RefractiveSurfaceComponent>();
    if (surface == null) return;
    world.replaceComponent<RefractiveSurfaceComponent>(
      entityId,
      RefractiveSurfaceComponent(
        x1: surface.x1,
        y1: surface.y1,
        x2: surface.x2,
        y2: surface.y2,
        refractiveIndex: refractiveIndex,
      ),
    );
    widget.provider.tick();
  }
}
