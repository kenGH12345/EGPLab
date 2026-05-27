/// Buoyancy domain canvas — renders fluid, bodies, force arrows and labels.
///
/// Render positions are computed by [BuoyancyResultWriteSystem] using
/// [BuoyancySceneConfig] and stored in [BuoyancyBodyReport.objRenderX/Y].
/// This canvas is a pure "draw what the snapshot says" layer — no boundary
/// or physics logic lives here (EGPSpace pattern).
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../../core/canvas/canvas.dart';
import '../../../core/ecs/ecs_index.dart';
import '../../../core/interactive/interactive_element_protocol.dart';
import '../../../providers/experiment_provider.dart';
import '../../../widgets/component_widget.dart';
import '../ecs/buoyancy_components.dart';
import '../ecs/buoyancy_systems.dart';
import 'buoyancy_render_snapshot.dart';

// ignore: must_be_immutable
class BuoyancyCanvas extends BaseExperimentCanvas with PositionReconciler {
  BuoyancyCanvas({super.key, required super.world})
      : super(config: CanvasRenderConfig());

  static const double _waterSurfaceY = 200.0;

  @override
  Rect? boundaryFor(EcsEntity entity) {
    final sceneConfig = world is EcsResourceWorld
        ? (world as EcsResourceWorld).getResource<BuoyancySceneConfig>() ??
            const BuoyancySceneConfig()
        : const BuoyancySceneConfig();
    final visual = entity.get<VisualComponent>();
    final w = visual?.width ?? 64.0;
    final h = visual?.height ?? 64.0;
    return Rect.fromLTRB(
      sceneConfig.containerLeft,
      sceneConfig.baseWaterSurfaceY - h,
      sceneConfig.containerRight - w,
      sceneConfig.containerBottomY - sceneConfig.bottomPadding - h,
    );
  }

  @override
  AnimationConfig? animationFor(EcsEntity entity) {
    if (!entity.has<BuoyantBodyComponent>()) return null;

    // Read verticalState to adjust lerp speed:
    // - 'floating': slow lerp for natural bobbing
    // - 'sinking'/'rising': disable lerp to let physics engine control motion
    final result = entity.get<BuoyancyResultComponent>();
    final state = result?.verticalState ?? 'floating';

    if (state == 'sinking' || state == 'rising') {
      // disableForDynamics=true → skip lerp animation.
      // This allows BuoyancyDynamicsSystem (or Forge2D) to control
      // entity movement directly without lerp interference.
      return const AnimationConfig(
        disableForDynamics: true,
        lerpSpeed: 0.25,
        snapThreshold: 2.0,
      );
    } else {
      // Slow lerp for static floating equilibrium
      return const AnimationConfig(lerpSpeed: 0.08, snapThreshold: 0.5);
    }
  }

  /// Cache key for reconciled positions within a single build frame.
  int? _lastReconcileFrame;
  List<EcsEntity> _cachedReconciled = const [];
  Map<int, Offset> _cachedReconciledPositions = const {};

  Map<int, Offset> _reconciledPositionMap(ExperimentProvider provider) {
    // Re-use cached result within the same build frame to avoid
    // calling reconcilePositions three times (painters + entities + interaction).
    final frameKey = provider.components.length;
    if (_lastReconcileFrame == frameKey &&
        _cachedReconciled.isNotEmpty &&
        _cachedReconciled.length == provider.components.length) {
      return _cachedReconciledPositions;
    }
    _cachedReconciled = reconcilePositions(provider.components);
    _cachedReconciledPositions = <int, Offset>{};
    for (final e in _cachedReconciled) {
      final pos = e.get<PositionComponent>();
      if (pos != null && e.has<BuoyantBodyComponent>()) {
        _cachedReconciledPositions[e.id] = Offset(pos.x, pos.y);
      }
    }
    _lastReconcileFrame = frameKey;
    return _cachedReconciledPositions;
  }

  @override
  List<Widget> buildPainters(BuildContext context, ExperimentProvider provider) {
    final snapshot = BuoyancyRenderSnapshot.fromProvider(
      provider,
      _waterSurfaceY,
      reconciledPositions: _reconciledPositionMap(provider),
    );

    return [
      // Scene elements — each is an independent Painter (§4.5.4.4)
      CustomPaint(
        painter: _WaterPainter(snapshot: snapshot),
        size: const Size(800, 600),
      ),
      CustomPaint(
        painter: _ContainerPainter(snapshot: snapshot),
        size: const Size(800, 600),
      ),
      CustomPaint(
        painter: _RulerPainter(snapshot: snapshot),
        size: const Size(800, 600),
      ),
      // Per-body conceptual aids: gravity_arrow + buoyancy_arrow
      // (§4.5.4.4 — one Painter per element type, §4.5.5 — EGPSpace)
      AidTransitionOpacity(
        visible: provider.viewRuntimeState.isCategoryVisible('buoyancy'),
        duration: provider.viewRuntimeState.aidTransitionDuration,
        child: CustomPaint(
          painter: _ConceptualAidPainter(
            snapshot: snapshot,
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
      if (provider.viewRuntimeState.forceAnalysisEnabled)
        CustomPaint(
          painter: ForceAnalysisPainter(
            resource: provider.world.getResource<ForceAnalysisResource>() ??
                const ForceAnalysisResource.empty(),
          ),
          size: const Size(800, 600),
        ),
    ];
  }

  @override
  List<Widget> buildEntityWidgets(
    BuildContext context,
    ExperimentProvider provider,
  ) {
    final reconciled = reconcilePositions(provider.components);
    final snapshot = BuoyancyRenderSnapshot.fromProvider(
      provider,
      _waterSurfaceY,
      reconciledPositions: _reconciledPositionMap(provider),
    );

    return reconciled
        .where((entity) => entity.has<BuoyantBodyComponent>())
        .map((entity) {
      final body = snapshot.bodies.where((b) => b.id == entity.id).firstOrNull;
      final pos = entity.get<PositionComponent>();
      if (pos == null) return const SizedBox.shrink();

      return Positioned(
        left: pos.x,
        top: pos.y,
        child: ComponentWidget.fromEntity(
          entity: entity,
          borderColor: _borderColorForState(body?.verticalState ?? 'sinking'),
        ),
      );
    }).toList();
  }

  @override
  List<Widget> buildOverlayWidgets(
    BuildContext context,
    ExperimentProvider provider,
  ) {
    return [_AnimationDriver(provider: provider)];
  }

  @override
  Widget? buildControlPanel(BuildContext context, ExperimentProvider provider) {
    return BuoyancyControlPanel(provider: provider);
  }

  static Color? _borderColorForState(String verticalState) {
    return switch (verticalState) {
      'floating' => Colors.green,
      'sinking' => null,
      'rising' => Colors.blue,
      _ => null,
    };
  }

  @override
  InteractiveElementProtocol? buildInteractiveSnapshot(
    BuildContext context,
    ExperimentProvider provider,
  ) {
    return BuoyancyRenderSnapshot.fromProvider(
      provider,
      _waterSurfaceY,
      reconciledPositions: _reconciledPositionMap(provider),
    );
  }
}



class _WaterPainter extends CustomPainter {
  final BuoyancyRenderSnapshot snapshot;

  const _WaterPainter({required this.snapshot});

  @override
  void paint(Canvas canvas, Size size) {
    final cfg = snapshot.sceneConfig;

    PhysicsDraw.drawLiquidFill(canvas, LiquidFillOpts(
      left: cfg.containerLeft,
      right: cfg.containerRight,
      surfaceY: snapshot.dynamicWaterSurfaceY,
      bottom: cfg.containerBottomY,
    ));
  }

  @override
  bool shouldRepaint(covariant _WaterPainter old) =>
      old.snapshot != snapshot;
}

/// Container-wall-only painter — draws the U-shaped container walls.
/// One element type, one Painter (§4.5.4.4).
class _ContainerPainter extends CustomPainter {
  final BuoyancyRenderSnapshot snapshot;

  const _ContainerPainter({required this.snapshot});

  @override
  void paint(Canvas canvas, Size size) {
    final cfg = snapshot.sceneConfig;
    final containerTop = snapshot.dynamicWaterSurfaceY - 20;

    PhysicsDraw.drawContainer(canvas, ContainerOpts(
      left: cfg.containerLeft,
      right: cfg.containerRight,
      top: containerTop,
      bottom: cfg.containerBottomY,
      wallColor: Colors.grey.shade600,
      wallStrokeWidth: 3.0,
    ));
  }

  @override
  bool shouldRepaint(covariant _ContainerPainter old) =>
      old.snapshot != snapshot;
}

/// Ruler-only painter — draws depth scale ticks and labels.
/// One element type, one Painter (§4.5.4.4).
class _RulerPainter extends CustomPainter {
  final BuoyancyRenderSnapshot snapshot;

  const _RulerPainter({required this.snapshot});

  @override
  void paint(Canvas canvas, Size size) {
    final cfg = snapshot.sceneConfig;

    PhysicsDraw.drawRuler(canvas, RulerOpts(
      startX: cfg.containerRight - 36,
      startY: snapshot.dynamicWaterSurfaceY,
      endY: cfg.containerBottomY,
      tickX: cfg.containerRight - 36,
      tickLength: 8,
      maxDepth: 30.0,
      step: 5.0,
      tickColor: Colors.black54,
      tickStrokeWidth: 1.0,
      labelColor: Colors.black.withValues(alpha: 0.6),
      labelFontSize: 9.0,
      unit: 'cm',
    ));
  }

  @override
  bool shouldRepaint(covariant _RulerPainter old) =>
      old.snapshot != snapshot;
}

/// Conceptual aid painter — draws force arrows using pre-computed
/// coordinates from [BuoyancyConceptualAidSnapshot].
///
/// Consumes snapshot data only — zero physics logic in Canvas
/// (EGPSpace §4.5.5: System computes, Canvas consumes).
/// Handles gravity_arrow (G↓) and buoyancy_arrow (F浮↑) per physics.json.
/// Visibility controlled by [ExperimentViewRuntimeState] (P0 T-1).
class _ConceptualAidPainter extends CustomPainter {
  final BuoyancyRenderSnapshot snapshot;
  final ExperimentViewRuntimeState? viewRuntimeState;

  const _ConceptualAidPainter({
    required this.snapshot,
    this.viewRuntimeState,
  });

  @override
  void paint(Canvas canvas, Size size) {
    for (final body in snapshot.bodies) {
      final aid = body.conceptualAid;
      if (aid == null) continue;

      // Use reconciled (lerp-animated) body position as arrow origin
      // so force arrows follow the animated body, not the target position.
      final reconciledCenter = body.position + Offset(body.width / 2, body.height / 2);
      final offset = reconciledCenter - aid.bodyCenter;

      if (ConceptualAidFilter.isVisible('buoyancy/buoyancy_arrow', viewRuntimeState)) {
        PhysicsDraw.drawForceArrow(canvas, ForceArrowOpts(
          from: reconciledCenter,
          to: aid.buoyancyArrowTip + offset,
          color: Colors.blue,
          label: 'F浮=${aid.buoyantForceN.toStringAsFixed(1)}N',
        ));
      }
      if (ConceptualAidFilter.isVisible('buoyancy/gravity_arrow', viewRuntimeState)) {
        PhysicsDraw.drawForceArrow(canvas, ForceArrowOpts(
          from: reconciledCenter,
          to: aid.gravityArrowTip + offset,
          color: Colors.red,
          label: 'G=${aid.weightN.toStringAsFixed(1)}N',
        ));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ConceptualAidPainter old) =>
      old.snapshot != snapshot ||
      old.viewRuntimeState != viewRuntimeState;
}

class BuoyancyControlPanel extends ExperimentControlPanel {
  const BuoyancyControlPanel({super.key, required super.provider});

  // Default values sourced from component definitions (see buoyancy_components.dart).
  // FluidComponent.density defaults to 1000.0 (physics.json water_density).

  @override
  BuoyancyControlPanelState createState() => BuoyancyControlPanelState();
}

class BuoyancyControlPanelState
    extends ExperimentControlPanelState<BuoyancyControlPanel> {
  int? _selectedBodyId;

  @override
  String get panelTitle => '浮力（阿基米德原理）';

  @override
  Color get accentColor => Colors.blue;

  @override
  String? get principleDescription => '浸在液体中的物体受到向上的浮力，大小等于排开液体的重力';

  @override
  String? get principleFormula => 'F浮 = ρ液 · g · V排';

  @override
  List<String> get conditionRules => ['F浮 ≥ G → 上浮', 'F浮 = G → 漂浮', 'F浮 < G → 下沉'];

  List<EcsEntity> get _allBuoyantBodies {
    return widget.provider.components
        .where((e) => e.has<BuoyantBodyComponent>())
        .toList();
  }

  EcsEntity? get _selectedBody {
    final bodies = _allBuoyantBodies;
    if (bodies.isEmpty) return null;
    if (_selectedBodyId != null) {
      final match = bodies.where((e) => e.id == _selectedBodyId).firstOrNull;
      if (match != null) return match;
    }
    return bodies.first;
  }

  Widget? buildBodyHeader() {
    final bodies = _allBuoyantBodies;
    if (bodies.length <= 1) return null;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: DropdownButton<int>(
        value: _selectedBodyId ?? bodies.first.id,
        isExpanded: true,
        underline: const SizedBox.shrink(),
        items: bodies.map((e) {
          final body = e.get<BuoyantBodyComponent>()!;
          final visual = e.get<VisualComponent>();
          final label = _bodyLabel(body, visual);
          return DropdownMenuItem(value: e.id, child: Text(label));
        }).toList(),
        onChanged: (id) {
          if (id != null) {
            setState(() => _selectedBodyId = id);
            _syncSlidersToBody();
          }
        },
      ),
    );
  }

  String _bodyLabel(BuoyantBodyComponent body, VisualComponent? visual) {
    final density = body.density.toStringAsFixed(0);
    final colorName = _colorToLabel(visual?.primaryColor);
    return '$colorName (ρ=$density)';
  }

  static String _colorToLabel(String? colorName) {
    switch (colorName) {
      case 'brown':
        return '木块';
      case 'deepOrange':
        return '软木';
      case 'grey':
        return '石块';
      case 'blueGrey':
        return '铁块';
      default:
        return '物体';
    }
  }

  void _syncSlidersToBody() {
    final body = _selectedBody?.get<BuoyantBodyComponent>();
    if (body == null) return;
    // Force rebuild of sliders with the selected body's values.
    setState(() {});
  }

  @override
  List<ParameterSliderConfig> buildParameterSliders() {
    final body = _selectedBody?.get<BuoyantBodyComponent>();
    final currentDensity = body?.density ?? BuoyantBodyComponent.defaultDensity;
    final currentVolume = body?.volume ?? BuoyantBodyComponent.defaultVolume;

    // Read current fluid density from ECS world (not hardcoded default)
    final fluidIter = widget.provider.world.query1<FluidComponent>().iterator;
    final currentFluidDensity = fluidIter.moveNext()
        ? fluidIter.current.$2.density
        : FluidComponent().density; // Fallback to default only if no FluidComponent exists

    return [
      ParameterSliderConfig(
        label: '物体密度 ρ物',
        unit: 'kg/m³',
        min: 100,
        max: 3000,
        divisions: 580,
        initialValue: currentDensity,
        onCommit: _commitBodyDensity,
        color: Colors.orange,
        formula: 'ρ物 = m / V',
      ),
      ParameterSliderConfig(
        label: '物体体积 V',
        unit: '×10⁻⁴ m³',
        min: 0.0001,
        max: 0.005,
        divisions: 49,
        initialValue: currentVolume,
        displayScale: 10000,
        displayDecimals: 1,
        onCommit: _commitBodyVolume,
        color: Colors.purple,
        formula: 'V (物块体积)',
      ),
      ParameterSliderConfig(
        label: '液体密度 ρ液',
        unit: 'kg/m³',
        min: 500,
        max: 2000,
        divisions: 30,
        initialValue: currentFluidDensity,  // Read from ECS world, not hardcoded default
        onCommit: _commitLiquidDensity,
        color: Colors.teal,
        formula: 'ρ液 (流体密度)',
      ),
    ];
  }

  @override
  List<DerivedQuantityConfig> buildDerivedQuantities() {
    final result = widget.provider.world.getResource<BuoyancySolveResult>() ??
        BuoyancySolveResult.empty();
    final body = _selectedBody;
    final fluid = _firstFluid();
    if (body == null || fluid == null) return const [];

    final bodyComp = body.get<BuoyantBodyComponent>()!;
    final report = result.reports[body.id];

    final mass = bodyComp.mass;
    final g = fluid.$2.gravity;
    final weight = mass * g;
    final fb = report?.buoyantForce ?? 0.0;
    final net = report?.netForce ?? 0.0;
    final vDisplaced = report?.displacedVolume ?? 0.0;
    final subPct = (report?.submergedFraction ?? 0.0) * 100;
    final state = report?.verticalState ?? '—';

    final stateLabel = switch (state) {
      'floating' => '漂浮',
      'sinking' => '下沉',
      'rising' => '上浮',
      _ => state,
    };

    final stateColor = switch (state) {
      'floating' => Colors.green,
      'sinking' => Colors.red,
      'rising' => Colors.blue,
      _ => Colors.grey,
    };

    return [
      DerivedQuantityConfig(
        label: '质量 m',
        unit: 'kg',
        value: mass.toStringAsFixed(2),
        color: Colors.orange,
        formula: 'm = ρ物 × V',
      ),
      DerivedQuantityConfig(
        label: '重力 G',
        unit: 'N',
        value: weight.toStringAsFixed(1),
        color: Colors.red,
        formula: 'G = m × g',
      ),
      DerivedQuantityConfig(
        label: '浮力 F浮',
        unit: 'N',
        value: fb.toStringAsFixed(1),
        color: Colors.blue,
        formula: 'F浮 = ρ液 × g × V排',
      ),
      DerivedQuantityConfig(
        label: '排开体积 V排',
        unit: 'm³',
        value: vDisplaced.toStringAsExponential(2),
        color: Colors.teal,
        formula: 'V排 = m / ρ液',
      ),
      DerivedQuantityConfig(
        label: '浸没比例',
        unit: '%',
        value: subPct.toStringAsFixed(1),
        color: Colors.indigo,
        formula: 'V排 / V × 100%',
      ),
      DerivedQuantityConfig(
        label: '合力 F浮−G',
        unit: 'N',
        value: net.toStringAsFixed(1),
        color: Colors.deepPurple,
        formula: 'F浮 − G',
      ),
      DerivedQuantityConfig(
        label: '浮沉状态',
        unit: '',
        value: stateLabel,
        color: stateColor,
        formula: 'F浮 ≥ G → 上浮',
      ),
    ];
  }

  void _commitBodyDensity(double density) {
    final entity = _selectedBody;
    if (entity == null) return;

    final body = entity.get<BuoyantBodyComponent>();
    if (body == null) return;

    // Density is intrinsic: m = ρ × V (C30/D23 density conservation).
    final newMass = density * body.volume;
    widget.provider.world.replaceComponent<BuoyantBodyComponent>(
      entity.id,
      BuoyantBodyComponent(
        density: density,
        mass: newMass,
        volume: body.volume,
        // ignore: deprecated_member_use
        submergence: body.submergence,
      ),
    );
    widget.provider.tick();
  }

  void _commitBodyVolume(double volume) {
    final entity = _selectedBody;
    if (entity == null) return;

    final body = entity.get<BuoyantBodyComponent>();
    if (body == null) return;

    // Physics derivation (m = ρ × V) lives in the domain layer per
    // §4.5.4 atomic rendering + §4.5.5 EGPSpace separation. Canvas only
    // dispatches the user intent and never computes physical quantities.
    widget.provider.world.replaceComponent<BuoyantBodyComponent>(
      entity.id,
      BuoyantBodyComponent.withVolume(body, volume),
    );

    // Sync visual size: volume is 3D, visual is 2D.
    final visual = entity.get<VisualComponent>();
    if (visual != null) {
      final linearScale = _linearScaleForVolume(body.volume, volume);
      widget.provider.world.replaceComponent<VisualComponent>(
        entity.id,
        VisualComponent(
          shape: visual.shape,
          icon: visual.icon,
          primaryColor: visual.primaryColor,
          width: (visual.width * linearScale).clamp(20.0, 300.0),
          height: (visual.height * linearScale).clamp(20.0, 300.0),
        ),
      );
    }

    widget.provider.tick();
  }

  void _commitLiquidDensity(double density) {
    final world = widget.provider.world;
    final fluidIter = world.query1<FluidComponent>().iterator;
    if (!fluidIter.moveNext()) return;

    final (fluidId, oldFluid) = fluidIter.current;
    world.replaceComponent<FluidComponent>(
      fluidId,
      FluidComponent(density: density, gravity: oldFluid.gravity),
    );
    widget.provider.tick();
  }

  /// Cache key for reconciled positions within a single build frame.
  /// Stored on [BuoyancyCanvas] — see [BuoyancyCanvas._reconciledPositionMap].
  /// For a cube-like body, when volume changes from [oldVol] to [newVol],
  /// the linear dimension scales as ∛(newVol/oldVol).
  static double _linearScaleForVolume(double oldVol, double newVol) {
    if (oldVol <= 0) return 1.0;
    final ratio = newVol / oldVol;
    if (ratio <= 0) return 0.2;
    return math.pow(ratio, 1.0 / 3.0).clamp(0.2, 5.0).toDouble();
  }

  (int, FluidComponent)? _firstFluid() {
    final iter = widget.provider.world.query1<FluidComponent>().iterator;
    if (!iter.moveNext()) return null;
    return iter.current;
  }
}

/// Animation driver widget that ticks the ECS world on every frame.
///
/// This is required for [BuoyancyDynamicsSystem] to work correctly:
/// - The dynamics system needs `dt > 0` to apply acceleration/velocity
/// - Without this driver, `tick()` is only called on user interaction
///   (slider drag), and `dt` defaults to `0.0`, causing the system
///   to skip the update entirely.
///
/// Added to fix: objects not sinking when ρ_body > ρ_fluid.
class _AnimationDriverState extends State<_AnimationDriver>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _lastTick = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick)..start();
  }

  void _onTick(Duration elapsed) {
    final dt = (elapsed - _lastTick).inMicroseconds / 1e6;
    _lastTick = elapsed;
    if (dt <= 0 || dt > 0.1) return; // Skip large dt (pause/resume)
    widget.provider.tick(dt: dt);
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

class _AnimationDriver extends StatefulWidget {
  final ExperimentProvider provider;
  const _AnimationDriver({required this.provider});

  @override
  State<_AnimationDriver> createState() => _AnimationDriverState();
}