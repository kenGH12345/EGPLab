/// Buoyancy domain solver adapter —— bridges existing ECS systems to
/// [MechanicsSolver] interface.
///
/// Design rationale (per architecture §11.4 three-axis matrix):
/// - Axis 1 (evolution reason): ECS system signature (update) vs
///   MechanicsSolver signature (solve) differ for different reasons;
///   Adapter pattern separates them.
/// - Axis 2 (DCD): Adapter is a thin pass-through with zero
///   cross-boundary data fields → DCD = 0 < 0.1 threshold.
/// - Axis 3 (test independence): Both ECS system and Adapter are
///   testable in isolation via MechanicsInput/MechanicsResult.
///
/// Why Adapter, not refactor existing system to implement MechanicsSolver?
/// 1. Existing systems are tightly coupled to EcsWorld (query1/query2).
/// 2. MechanicsSolver is a **domain-agnostic** interface; forcing
///    EcsSystem to implement it would pollute the ECS framework.
/// 3. Adapter allows swapping Forge2D backend later without touching
///    ECS systems (OCP compliant).
library;

import 'dart:ui' show Offset, Color;
import '../../../core/ecs/ecs_index.dart';
import '../../../core/mechanics/mechanics.dart';
import 'buoyancy_components.dart';
import 'buoyancy_systems.dart';

/// Adapter wrapping [BuoyancyEquilibriumSystem] + [BuoyancyDynamicsSystem]
/// into the unified [MechanicsSolver] interface.
///
/// Responsibilities:
/// 1. Convert [MechanicsInput] → ECS component updates.
/// 2. Run existing ECS systems (equilibrium + dynamics).
/// 3. Convert ECS result resources → [MechanicsResult].
///
/// Constraints (D28 defensive programming):
/// - Handles empty entities list (returns empty result).
/// - Handles zero/negative dt (skips dynamics).
/// - Reports warnings via [SolverDiagnostics].
class BuoyancyMechanicsSolver extends BaseMechanicsSolver {
  /// Reference to the ECS world (injected by Domain).
  final EcsResourceWorld world;
  /// Scene configuration for coordinate computation.
  final BuoyancySceneConfig sceneConfig;

  BuoyancyMechanicsSolver({
    required this.world,
    this.sceneConfig = const BuoyancySceneConfig(),
  }) : super(
          name: 'BuoyancySolver',
          version: '1.0.0',
          supportedExperiments: {ExperimentType.buoyancy},
        );

  @override
  MechanicsResult doSolve(MechanicsInput input) {
    // --- Step 1: Sync MechanicsInput → ECS components ---
    _syncInputToEcs(input);

    // --- Step 2: Run equilibrium solver ---
    final equilibriumSystem = BuoyancyEquilibriumSystem();
    equilibriumSystem.update(world, dt: input.dt);

    // --- Step 3: Run result write system (computes render coordinates) ---
    final writeSystem = BuoyancyResultWriteSystem();
    writeSystem.update(world, dt: input.dt);

    // --- Step 4: Run dynamics system (drives motion) ---
    if (input.dt > 0) {
      final dynamicsSystem = BuoyancyDynamicsSystem();
      dynamicsSystem.update(world, dt: input.dt);
    }

    // --- Step 5: Convert ECS result → MechanicsResult ---
    return _convertEcsResultToOutput(input);
  }

  /// Sync [MechanicsInput] entities to ECS components.
  ///
  /// Maps [MechanicsState] fields to [BuoyantBodyComponent] and
  /// [PositionComponent].
  void _syncInputToEcs(MechanicsInput input) {
    for (final state in input.entities) {
      // Find matching entity by ID
      final entityId = int.tryParse(state.entityId) ?? -1;
      final entity = world.getEntity(entityId);
      if (entity == null) continue;

      // Update PositionComponent
      entity.replaceFirst<PositionComponent>(
          PositionComponent(x: state.position.dx, y: state.position.dy));

      // Update BuoyantBodyComponent (velocity, acceleration)
      if (entity.has<BuoyantBodyComponent>()) {
        final body = entity.get<BuoyantBodyComponent>()!;
        body.velocity = state.velocity.dy; // Y-axis only for buoyancy
        body.acceleration = state.acceleration.dy;
      }
    }

    // Update scene config as resource
    world.setResource<BuoyancySceneConfig>(sceneConfig);
  }

  /// Convert ECS result resources to [MechanicsResult].
  MechanicsResult _convertEcsResultToOutput(MechanicsInput input) {
    final solveResult = world.getResource<BuoyancySolveResult>();
    if (solveResult == null || solveResult.reports.isEmpty) {
      addWarning('No BuoyancySolveResult resource found');
      return MechanicsResult.empty();
    }

    // Convert reports to MechanicsState list
    final newStates = <MechanicsState>[];
    final forceVectors = <ForceVectorSnapshot>[];

    for (final entry in solveResult.reports.entries) {
      final id = entry.key;
      final report = entry.value;

      // Get updated position from ECS
      final entity = world.getEntity(id);
      final body = entity?.get<BuoyantBodyComponent>();

      newStates.add(
        MechanicsState(
          entityId: id.toString(),
          position: Offset(report.objRenderX, report.objRenderY),
          velocity: Offset(0, body?.velocity ?? 0),
          acceleration: Offset(0, body?.acceleration ?? 0),
          angle: 0,
          angularVelocity: 0,
          mass: body?.mass ?? 1.0,
          entityType: MechanicsEntityType.rigidBody,
        ),
      );

      // Buoyant force vector (upward)
      if (report.buoyantForce > 1e-9) {
        forceVectors.add(
          ForceVectorSnapshot(
            id: 'buoyancy/$id/buoyant',
            from: Offset(report.objRenderX + 32, report.objRenderY + 32),
            to: Offset(report.objRenderX + 32,
                report.objRenderY + 32 - report.buoyantForce * 2),
            magnitudeN: report.buoyantForce,
            label: 'F浮=${report.buoyantForce.toStringAsFixed(1)}N',
            color: const Color(0xFF2196F3),
          ),
        );
      }

      // Gravity force vector (downward)
      if (report.weight > 1e-9) {
        forceVectors.add(
          ForceVectorSnapshot(
            id: 'buoyancy/$id/gravity',
            from: Offset(report.objRenderX + 32, report.objRenderY + 32),
            to: Offset(report.objRenderX + 32,
                report.objRenderY + 32 + report.weight * 2),
            magnitudeN: report.weight,
            label: 'G=${report.weight.toStringAsFixed(1)}N',
            color: const Color(0xFFF44336),
          ),
        );
      }
    }

    // Build ForceAnalysis
    final forceAnalysis = ForceAnalysis(
      namedForces: _buildNamedForces(solveResult),
      netForce: _computeNetForce(solveResult),
      netTorque: 0.0, // Buoyancy has no torque
      isEquilibrium: solveResult.reports.values.every(
        (r) => r.verticalState == 'floating',
      ),
    );

    // Build diagnostics
    final diagnostics = SolverDiagnostics(
      iterationCount: iterationCount,
      errorMagnitude: 0.0,
      warnings: List.from(warnings),
      metadata: {
        'solverName': name,
        'solverVersion': version,
        'entityCount': solveResult.reports.length,
      },
      elapsedMs: elapsedMs,
    );

    return MechanicsResult(
      newStates: newStates,
      forceAnalysis: forceAnalysis,
      isEquilibrium: forceAnalysis.isEquilibrium,
      diagnostics: diagnostics,
      experimentOutput: {
        'verticalStates': solveResult.reports.map(
          (id, r) => MapEntry(id.toString(), r.verticalState),
        ),
        'displacedVolumes': solveResult.reports.map(
          (id, r) => MapEntry(id.toString(), r.displacedVolume),
        ),
      },
      renderSnapshot: {
        'buoyancyResult': solveResult,
        'forceVectors': forceVectors,
      },
    );
  }

  /// Build named forces from buoyancy reports.
  Map<String, Force> _buildNamedForces(BuoyancySolveResult solveResult) {
    final forces = <String, Force>{};
    for (final entry in solveResult.reports.entries) {
      final id = entry.key;
      final r = entry.value;
      // Buoyant force (upward)
      if (r.buoyantForce > 1e-9) {
        forces['buoyancy_$id'] = Force(
          direction: const Offset(0, -1), // Upward
          magnitude: r.buoyantForce,
          pointOfApplication:
              Offset(r.objRenderX + 32, r.objRenderY + 32),
          type: ForceType.buoyancy,
          label: 'F浮=${r.buoyantForce.toStringAsFixed(1)}N',
        );
      }
      // Gravity force (downward)
      if (r.weight > 1e-9) {
        forces['gravity_$id'] = Force(
          direction: const Offset(0, 1), // Downward
          magnitude: r.weight,
          pointOfApplication:
              Offset(r.objRenderX + 32, r.objRenderY + 32),
          type: ForceType.gravity,
          label: 'G=${r.weight.toStringAsFixed(1)}N',
        );
      }
    }
    return forces;
  }

  /// Compute net force (sum of all forces).
  Offset _computeNetForce(BuoyancySolveResult solveResult) {
    var sumX = 0.0;
    var sumY = 0.0;
    for (final r in solveResult.reports.values) {
      // Net force is upward positive
      final net = r.netForce; // positive = upward
      sumY -= net; // Negative Y = upward in screen coords
    }
    return Offset(sumX, sumY);
  }

  @override
  void reset() {
    super.reset();
    // Clear ECS resources
    world.clearResource<BuoyancySolveResult>();
    world.clearResource<ForceAnalysisResource>();
    world.clearResource<MotionTraceResource>();
  }
}
