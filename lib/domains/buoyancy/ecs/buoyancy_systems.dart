/// Buoyancy domain solver systems.
///
/// Three-system pipeline (T-6):
/// 1. BuoyancyEquilibriumSystem  — physics: F_b = ρ_fluid * V_submerged * g
/// 2. BuoyancyResultWriteSystem  — packs solve results into a domain-public
///    [BuoyancySolveResult] resource for Provider/UI consumption; also
///    computes render coordinates using BuoyancySceneConfig.
/// 3. BuoyancyDynamicsSystem      — Newtonian dynamics: drives body motion
///    based on net force (sinking accelerates to bottom, rising settles
///    to floating equilibrium).
///
/// Why two systems (per architecture §11.4 three-axis matrix):
/// - Axis 1 (evolution reason): physics formula vs result wire format change
///   for different reasons; SRP says split.
/// - Axis 2 (DCD): high — result component is purely transient; accepted
///   because Axis 1 dominates per principles §3.
/// - Axis 3 (test independence): equilibrium is testable in isolation;
///   write system is small enough that mocks aren't a concern.
///
/// 修改说明 (T3任务)：
/// - 移除Canvas计算逻辑，按照§4.5.4原子化绘图原则
/// - 将元件绘制逻辑迁移到Canvas层
/// - 简化位置计算，只保留基本的位置信息
library;

import '../../../core/ecs/ecs_index.dart';
import 'buoyancy_components.dart';
import 'package:egplab/domains/buoyancy/ecs/systems/buoyancy_physics_system.dart';
import 'dart:ui';
import 'package:flutter/foundation.dart';

/// Read the gravity value, preferring [BuoyancyEnvironmentComponent] as the
/// single source of truth (D28/P1 compliance). Falls back to
/// [FluidComponent.gravity], then to 9.8 m/s².
///
/// Unit: [m/s²]
double _resolveGravity(EcsWorld world) {
  final envIter = world.query1<BuoyancyEnvironmentComponent>().iterator;
  if (envIter.moveNext()) {
    return envIter.current.$2.gravity; // Source: physics.json buoyancy.constants g_acceleration
  }
  final fluidIter = world.query1<FluidComponent>().iterator;
  if (fluidIter.moveNext()) {
    return fluidIter.current.$2.gravity; // Fallback: when no BuoyancyEnvironmentComponent in world
  }
  return 9.8; // Fallback: when neither component is present (should not happen in valid spec)
}

/// Read the fluid density value, preferring [BuoyancyEnvironmentComponent].
///
/// Unit: [kg/m³]
double _resolveFluidDensity(EcsWorld world) {
  final envIter = world.query1<BuoyancyEnvironmentComponent>().iterator;
  if (envIter.moveNext()) {
    return envIter.current.$2.density; // Source: physics.json buoyancy.constants water_density
  }
  final fluidIter = world.query1<FluidComponent>().iterator;
  if (fluidIter.moveNext()) {
    return fluidIter.current.$2.density; // Fallback: when no BuoyancyEnvironmentComponent in world
  }
  return 1000.0; // Fallback: defaults to pure water density
}

/// Domain-public per-tick solve result; consumed by Provider/UI.
class BuoyancySolveResult {
  /// Map of body entity id -> per-body summary.
  final Map<int, BuoyancyBodyReport> reports;

  const BuoyancySolveResult(this.reports);

  factory BuoyancySolveResult.empty() => const BuoyancySolveResult({});
}

class BuoyancyBodyReport {
  final double buoyantForce; // N, upward
  final double weight; // N, downward
  final double netForce; // N, positive = upward
  final String verticalState; // 'sinking' / 'rising' / 'floating'

  /// Volume of fluid displaced by the body in m^3 (>= 0).
  /// Default 0 = "no Archimedes data captured" (T-13 backward-compat default).
  final double displacedVolume;

  /// Weight of the displaced fluid in N (>= 0).
  /// Archimedes' principle: at equilibrium displacedWeight ≈ buoyantForce.
  /// Default 0 = "no Archimedes data captured".
  final double displacedWeight;

  /// Fraction of body volume below the fluid surface, in [0.0, 1.0].
  /// 1.0 = fully submerged (Phase B default); (0,1) = floating partially;
  /// 0.0 = entirely above the surface.
  final double submergedFraction;

  /// Render X coordinate computed by the System using BuoyancySceneConfig.
  /// Horizontal centering within the container.
  final double objRenderX;

  /// Render Y coordinate computed by the System using BuoyancySceneConfig.
  /// Accounts for floating/sinking position and boundary clamping.
  final double objRenderY;

  /// Water surface Y coordinate from BuoyancySceneConfig.
  final double waterSurfaceY;

  /// Dynamic water surface Y coordinate (adjusted for total displaced volume).
  /// When bodies are present, water rises; this field captures the actual
  /// surface Y after accounting for all body displacement.
  final double dynamicWaterSurfaceY;

  /// Container bottom Y coordinate from BuoyancySceneConfig.
  final double containerBottom;

  /// Whether the body is within container bounds.
  final bool isInBounds;

  /// Pre-computed conceptual aid data for rendering force arrows
  /// (gravity_arrow and buoyancy_arrow per physics.json conceptualAids).
  /// Null when no aids apply (e.g. zero forces).
  final BuoyancyConceptualAidData? conceptualAid;

  const BuoyancyBodyReport({
    required this.buoyantForce,
    required this.weight,
    required this.netForce,
    required this.verticalState,
    this.displacedVolume = 0.0,
    this.displacedWeight = 0.0,
    this.submergedFraction = 1.0,
    this.objRenderX = 0.0,
    this.objRenderY = 0.0,
    this.waterSurfaceY = 200.0,
    this.dynamicWaterSurfaceY = 200.0,
    this.containerBottom = 580.0,
    this.isInBounds = true,
    this.conceptualAid,
  });
}

/// Conceptual aid render data for a single buoyant body.
///
/// Carries pre-computed coordinates for the two force arrows declared
/// in physics.json conceptualAids: gravity_arrow (G) and buoyancy_arrow (F浮).
class BuoyancyConceptualAidData {
  /// Center of the body for arrow origin.
  final Offset bodyCenter;

  /// Buoyancy arrow tip (upward from center).
  final Offset buoyancyArrowTip;

  /// Gravity arrow tip (downward from center).
  final Offset gravityArrowTip;

  /// Buoyant force magnitude in N (for label).
  final double buoyantForceN;

  /// Weight magnitude in N (for label).
  final double weightN;

  const BuoyancyConceptualAidData({
    required this.bodyCenter,
    required this.buoyancyArrowTip,
    required this.gravityArrowTip,
    required this.buoyantForceN,
    required this.weightN,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BuoyancyConceptualAidData &&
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

/// Solve buoyant force and net force for every immersed body.
///
/// Convention: a body is considered immersed in the FIRST FluidComponent
/// found in the world (Phase B simplifying assumption: single fluid). When
/// no fluid is present the system writes a zero-force result.
class BuoyancyEquilibriumSystem extends EcsSystem {
  @override
  SystemStage get stage => SystemStage.solver;

  @override
  void update(EcsWorld world, {double dt = 0.0}) {
    // Prefer BuoyancyEnvironmentComponent (P1 compliance: SSOT for physical constants)
    // Fall back to FluidComponent for backward compatibility.
    FluidComponent? fluid;
    final fluidIter = world.query1<FluidComponent>().iterator;
    if (fluidIter.moveNext()) {
      fluid = fluidIter.current.$2;
    } else {
      // Try BuoyancyEnvironmentComponent as secondary fallback (not yet wired to System)
      final envIter = world.query1<BuoyancyEnvironmentComponent>().iterator;
      if (envIter.moveNext()) {
        final env = envIter.current.$2;
        fluid = FluidComponent(gravity: env.gravity, density: env.density);
      }
    }

    for (final (id, body) in world.query1<BuoyantBodyComponent>()) {
      final result = _solveOne(body, fluid, world);
      world.replaceComponent<BuoyancyResultComponent>(id, result);
    }
  }

  BuoyancyResultComponent _solveOne(
    BuoyantBodyComponent body,
    FluidComponent? fluid,
    EcsWorld world,
  ) {
    if (fluid == null) {
      return const BuoyancyResultComponent(
        buoyantForce: 0,
        netForce: 0,
        verticalState: 'sinking',
      );
    }

    // Unit analysis (D29):
    //   weight = m * g
    //   [N] = [kg] * [m/s²]
    final g = _resolveGravity(world); // [m/s²]
    final weight = body.mass * g; // [N] = [kg] * [m/s²]
    final bodyVolume = body.volume; // [m³]
    final fluidDensity = _resolveFluidDensity(world); // [kg/m³]

    // Dynamic floating check: when body density <= fluid density, the body
    // floats (or is neutrally buoyant) with part or all of its volume
    // submerged. This replaces the static 'submergence' field check so that
    // slider changes to body density smoothly transition between floating/sinking.
    if (fluidDensity > 1e-9 && body.averageDensity <= fluidDensity) {
      // Unit analysis (D29):
      //   vSub = m / ρ
      //   [m³] = [kg] / [kg/m³]
      final vSub = body.mass / fluidDensity; // [m³]
      final fraction = (vSub / bodyVolume).clamp(0.0, 1.0);
      //   F_b = ρ * V_sub * g
      //   [N] = [kg/m³] * [m³] * [m/s²]
      final fb = fluidDensity * vSub * g; // [N]
      final displacedFluidMass = fluidDensity * vSub; // [kg]
      //   W_displaced = m_displaced * g
      //   [N] = [kg] * [m/s²]
      final displacedWeight = displacedFluidMass * g; // [N]
      return BuoyancyResultComponent(
        buoyantForce: fb,
        netForce: fb - weight,
        verticalState: 'floating',
        displacedVolume: vSub,
        displacedWeight: displacedWeight,
        submergedFraction: fraction,
      );
    }

    // Default: full submergence — body is denser than the fluid, sinks to
    // the container bottom. The bottom provides a normal force to keep the
    // body at rest. Buoyant force still acts upward (Archimedes).
    // Unit analysis (D29):
    //   F_b = ρ * V * g
    //   [N] = [kg/m³] * [m³] * [m/s²]
    final submergedVolume = bodyVolume; // [m³]
    final fb = fluidDensity * submergedVolume * g; // [N]
    final net = fb - weight; // [N]
    return BuoyancyResultComponent(
      buoyantForce: fb,
      netForce: net,
      verticalState: 'sinking',
      displacedVolume: submergedVolume,
      displacedWeight: fluidDensity * submergedVolume * g, // [N]
      submergedFraction: 1.0,
    );
  }
}

/// Newtonian dynamics system — drives body motion based on net force.
///
/// When a body is not in equilibrium (sinking or rising), this system
/// applies Newton's second law: a = F_net / m, then updates velocity
/// and position each tick. Bodies accelerate downward when sinking,
/// decelerate and settle at the floating equilibrium when rising.
///
/// Execution order: runs after BuoyancyEquilibriumSystem (solver stage)
/// because it reads BuoyancyResultComponent computed by the equilibrium solver.
/// It runs in the postProcess stage so that netForce is already computed.
///
/// Forge2D integration (T-4):
/// When [useForge2D] is true, this system delegates physics calculations
/// to [BuoyancyPhysicsSystem] (which uses the Forge2D engine for
/// real collision detection and rigid-body dynamics).
class BuoyancyDynamicsSystem extends EcsSystem {
  /// When true, use Forge2D for physics (real collision detection).
  /// When false (default), use logic-based dynamics (backward compatible).
  final bool useForge2D;

  /// Reference to the Forge2D physics system (lazily initialized).
  BuoyancyPhysicsSystem? _physicsSystem;

  BuoyancyDynamicsSystem({this.useForge2D = false});

  @override
  SystemStage get stage => SystemStage.postProcess;

  @override
  Set<String> get after =>
      {'BuoyancyEquilibriumSystem', 'BuoyancyResultWriteSystem'};

  @override
  void update(EcsWorld world, {double dt = 0.0}) {
    if (useForge2D) {
      _updateWithForge2D(world, dt: dt);
      return;
    }

    _updateLogicBased(world, dt: dt);
  }

  /// Forge2D-backed dynamics update.
  void _updateWithForge2D(EcsWorld world, {double dt = 0.0}) {
    // Lazily create the physics system
    _physicsSystem ??= BuoyancyPhysicsSystem();

    // Step the Forge2D world
    _physicsSystem!.update(world, dt: dt);
  }

  /// Logic-based dynamics update (original implementation).
  void _updateLogicBased(EcsWorld world, {double dt = 0.0}) {
    if (dt <= 0) {
      // Debug: log when dt is zero (prevents motion)
      debugPrint('[Dynamics] dt=$dt (zero — skipping update)');
      return;
    }

    final w = world as EcsResourceWorld;
    final sceneConfig = w.getResource<BuoyancySceneConfig>() ??
        const BuoyancySceneConfig();

    for (final (id, body, result)
        in world.query2<BuoyantBodyComponent, BuoyancyResultComponent>()) {
      final pos = world.getEntity(id)?.get<PositionComponent>();
      if (pos == null) continue;

      final visual = world.getEntity(id)?.get<VisualComponent>();
      final double bodyHeight = visual?.height ?? 64.0;

      switch (result.verticalState) {
        case 'sinking':
          // Accelerate downward: a = |netForce| / m (netForce is negative)
          final mass = body.mass;
          final netForceAbs = result.netForce.abs();
          final acceleration = netForceAbs / mass;

          body.velocity += acceleration * dt;
          final newY = pos.y + body.velocity * dt;

          // Debug log for sinking diagnosis
          if (dt > 0) {
            debugPrint('[SINKING] id=$id pos.y=${pos.y.toStringAsFixed(2)} '
                'velocity=${body.velocity.toStringAsFixed(4)} '
                'acceleration=${acceleration.toStringAsFixed(4)} '
                'newY=${newY.toStringAsFixed(2)}');
          }

          // Container bottom boundary
          final maxY = sceneConfig.containerBottomY -
              sceneConfig.bottomPadding -
              bodyHeight;
          if (newY >= maxY) {
            body.velocity = 0.0;
            body.acceleration = 0.0;
            world.replaceComponent<PositionComponent>(
              id,
              PositionComponent(x: pos.x, y: maxY),
            );
            debugPrint('[SINKING] Reached bottom: maxY=${maxY.toStringAsFixed(2)}');
          } else {
            body.acceleration = acceleration;
            world.replaceComponent<PositionComponent>(
              id,
              PositionComponent(x: pos.x, y: newY),
            );
          }

        case 'rising':
          // Accelerate upward: a = netForce / m (netForce is positive)
          final mass = body.mass;
          final acceleration = result.netForce / mass;

          body.velocity += acceleration * dt;
          // Velocity is upward (negative), position decreases
          final newY = pos.y - body.velocity * dt;

          // Floating equilibrium position
          final fraction = result.submergedFraction.clamp(0.0, 1.0);
          final submergedHeight = bodyHeight * fraction;
          final equilibriumY =
              sceneConfig.baseWaterSurfaceY - bodyHeight + submergedHeight;

          if (newY <= equilibriumY) {
            body.velocity = 0.0;
            body.acceleration = 0.0;
            world.replaceComponent<PositionComponent>(
              id,
              PositionComponent(x: pos.x, y: equilibriumY),
            );
          } else {
            body.acceleration = acceleration;
            world.replaceComponent<PositionComponent>(
              id,
              PositionComponent(x: pos.x, y: newY),
            );
          }

        case 'floating':
          // Already at equilibrium — ensure velocity is zero
          if (body.velocity.abs() > 1e-6) {
            body.velocity *= 0.9; // Gentle damping
          } else {
            body.velocity = 0.0;
          }
          body.acceleration = 0.0;

        default:
          break;
      }
    }
  }
}

/// Pack BuoyancyResultComponent values into a public solve-result resource.
///
/// Also computes render coordinates (objRenderX, objRenderY) using
/// [BuoyancySceneConfig], moving boundary logic from Canvas into the
/// ECS layer (EGPSpace pattern: System computes final render positions).
class BuoyancyResultWriteSystem extends EcsSystem {
  @override
  SystemStage get stage => SystemStage.postProcess;

  @override
  Set<String> get after => {'BuoyancyEquilibriumSystem'};

  @override
  void update(EcsWorld world, {double dt = 0.0}) {
    final w = world as EcsResourceWorld;
    // D28/P1: read gravity from BuoyancyEnvironmentComponent (SSOT),
    // fallback to FluidComponent, then 9.8.
    final g = _resolveGravity(w); // Source: physics.json buoyancy.constants g_acceleration | Fallback: when no EnvironmentComponent

    final sceneConfig = w.getResource<BuoyancySceneConfig>() ??
        const BuoyancySceneConfig();

    // Collect all buoyant bodies sorted by entity id for stable ordering.
    final bodyEntries = <(int, BuoyantBodyComponent, BuoyancyResultComponent)>[];
    for (final (id, body, result)
        in world.query2<BuoyantBodyComponent, BuoyancyResultComponent>()) {
      bodyEntries.add((id, body, result));
    }
    bodyEntries.sort((a, b) => a.$1.compareTo(b.$1));

    // --- Dynamic water surface calculation ---
    // Total displaced volume raises the water level.
    // Rise in meters = totalDisplacedVolume / (containerWidth_m * containerDepth)
    // Convert to render pixels proportionally.
    final totalDisplacedVolume = bodyEntries.fold<double>(
      0.0,
      (sum, entry) => sum + entry.$3.displacedVolume,
    );
    final containerWidthPx = sceneConfig.containerRight - sceneConfig.containerLeft;
    // Container width in meters: assume 0.7m maps to containerWidthPx pixels.
    final containerWidthM = 0.7;
    final waterRiseM = totalDisplacedVolume / (containerWidthM * sceneConfig.containerDepth);
    // Convert rise in meters to pixels (same scale as body heights are rendered).
    // A 0.001 m^3 body with 64px height → 1m = 64000px is unrealistic;
    // use a visual scaling: 1cm rise → ~3px (tuned for visual clarity).
    final waterRisePx = waterRiseM * 100 * 3.0; // meters → cm → pixels
    final dynamicWaterSurfaceY =
        sceneConfig.baseWaterSurfaceY - waterRisePx;

    final reports = <int, BuoyancyBodyReport>{};
    final forceVectors = <ForceVectorSnapshot>[];
    var traceResource = w.getResource<MotionTraceResource>() ??
        const MotionTraceResource.empty();

    final n = bodyEntries.length;

    for (var i = 0; i < n; i++) {
      final (id, body, result) = bodyEntries[i];
      final pos = world.getEntity(id)?.get<PositionComponent>();
      final visual = world.getEntity(id)?.get<VisualComponent>();

      final double bodyWidth = visual?.width ?? 64.0;
      final double bodyHeight = visual?.height ?? 64.0;

      // --- Multi-body horizontal layout (T-2) ---
      // Equal-spacing algorithm: N bodies distributed evenly across container.
      // Slot i center = containerLeft + (i + 0.5) * containerWidth / N
      final double slotWidth = containerWidthPx / n;
      final double centeredX =
          sceneConfig.containerLeft + (i + 0.5) * slotWidth - bodyWidth / 2;

      // --- Y computation using dynamic water surface (T-3) ---
      final double effectiveWaterY = dynamicWaterSurfaceY;
      final double computedY;
      switch (result.verticalState) {
        case 'floating':
          final fraction = result.submergedFraction.clamp(0.0, 1.0);
          final submergedHeight = bodyHeight * fraction;
          computedY = effectiveWaterY - bodyHeight + submergedHeight;

        case 'sinking':
          // Let BuoyancyDynamicsSystem drive the sinking motion via
          // Newton's 2nd law. The Y position is managed entirely by the
          // dynamics system which accelerates the body toward the container
          // bottom.
          // IMPORTANT: Do NOT reset Y to water surface — that would cancel
          // the dynamics system's progress each frame (Bug fix 2026-05-25).
          computedY = pos?.y ?? effectiveWaterY;

        case 'rising':
          // Let BuoyancyDynamicsSystem drive the rising motion.
          // Only set the X coordinate here; the Y position is managed
          // by the dynamics system which decelerates and settles at
          // floating equilibrium.
          // IMPORTANT: Trust the dynamics system's position entirely —
          // do NOT reset based on velocity (Bug fix 2026-05-25).
          computedY = pos?.y ?? effectiveWaterY;

        default:
          computedY = pos?.y ?? 0.0;
      }

      final double minY = effectiveWaterY - bodyHeight;
      final double maxY = sceneConfig.containerBottomY -
          sceneConfig.bottomPadding -
          bodyHeight;
      final double clampedY = computedY.clamp(minY, maxY);

      // Write target position back to PositionComponent so that
      // PositionReconciler can lerp-animate toward it each frame.
      if (pos != null && (pos.x != centeredX || pos.y != clampedY)) {
        world.replaceComponent<PositionComponent>(
          id,
          PositionComponent(x: centeredX, y: clampedY),
        );
      }

      final bool inBounds = clampedY >= minY && clampedY <= maxY;
      // Unit analysis (D29):
      //   weight = m * g
      //   [N] = [kg] * [m/s²]
      final weightN = body.mass * g; // [N]

      reports[id] = BuoyancyBodyReport(
        buoyantForce: result.buoyantForce,
        // Unit analysis (D29):
        //   weight = m * g
        //   [N] = [kg] * [m/s²]
        weight: weightN, // [N]
        //   netForce = F_b - weight
        //   [N] = [N] - [N]
        netForce: result.netForce, // [N]
        verticalState: result.verticalState,
        displacedVolume: result.displacedVolume,
        displacedWeight: result.displacedWeight,
        submergedFraction: result.submergedFraction,
        objRenderX: centeredX,
        objRenderY: clampedY,
        waterSurfaceY: sceneConfig.baseWaterSurfaceY,
        dynamicWaterSurfaceY: dynamicWaterSurfaceY,
        containerBottom: sceneConfig.containerBottomY,
        isInBounds: inBounds,
        conceptualAid: null, // 移除Canvas计算逻辑
      );
    }
    w.setResource<BuoyancySolveResult>(BuoyancySolveResult(reports));
    w.setResource<ForceAnalysisResource>(ForceAnalysisResource(forceVectors));
    w.setResource<MotionTraceResource>(traceResource);
  }

  /// 计算浮力域位置（简化版，移除Canvas计算）
  ///
  /// 按照§4.5.4原子化绘图原则，只计算基本位置信息，
  /// 具体绘制由Canvas层实现。
  // ignore: unused_element
  static (double, double) _computeRenderPosition(
    BuoyantBodyComponent body,
    BuoyancyResultComponent result,
    BuoyancySceneConfig sceneConfig,
    int bodyIndex,
    int totalBodies,
  ) {
    final containerWidthPx = sceneConfig.containerRight - sceneConfig.containerLeft;
    final bodyHeight = 64.0; // 默认值，具体由Canvas层决定

    // --- 多物体水平布局 (T-2) ---
    // 等间距算法：N个物体在容器中均匀分布
    final double slotWidth = containerWidthPx / totalBodies;
    final double centeredX = sceneConfig.containerLeft + (bodyIndex + 0.5) * slotWidth - 32.0; // 32.0是默认宽度一半

    // --- Y坐标计算（简化版） ---
    double computedY;
    final double effectiveWaterY = sceneConfig.baseWaterSurfaceY;

    switch (result.verticalState) {
      case 'floating':
        final fraction = result.submergedFraction.clamp(0.0, 1.0);
        final submergedHeight = bodyHeight * fraction;
        computedY = effectiveWaterY - bodyHeight + submergedHeight;
        break;

      case 'sinking':
        computedY = effectiveWaterY;
        break;

      case 'rising':
        final fraction = result.submergedFraction.clamp(0.0, 1.0);
        final submergedHeight = bodyHeight * fraction;
        computedY = effectiveWaterY - bodyHeight + submergedHeight;
        break;

      default:
        computedY = effectiveWaterY;
        break;
    }

    // 边界约束
    final double minY = effectiveWaterY - bodyHeight;
    final double maxY = sceneConfig.containerBottomY - sceneConfig.bottomPadding - bodyHeight;
    final double clampedY = computedY.clamp(minY, maxY);

    return (centeredX, clampedY);
  }
}

/// Convenience type alias matching the resource mixin combination used by Provider.
typedef EcsWorldWithResources = EcsResourceWorld;
