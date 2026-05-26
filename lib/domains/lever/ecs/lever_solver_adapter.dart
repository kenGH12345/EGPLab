/// Lever domain solver adapter —— bridges existing ECS systems to
/// [MechanicsSolver] interface.
///
/// Design rationale (per architecture §12.3 three-axis matrix):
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

import 'dart:math' as math;
import 'dart:ui';

import '../../../core/ecs/ecs_index.dart';
import '../../../core/mechanics/mechanics.dart';
import 'lever_components.dart';
import 'lever_systems.dart';

/// Adapter wrapping [LeverEquilibriumSystem] + [LeverResultWriteSystem]
/// into the unified [MechanicsSolver] interface.
///
/// Responsibilities:
/// 1. Convert [MechanicsInput] → ECS component updates.
/// 2. Run existing ECS systems (equilibrium + result write).
/// 3. Convert ECS result resources → [MechanicsResult].
///
/// Constraints (D28 defensive programming):
/// - Handles empty entities list (returns empty result).
/// - Handles zero/negative dt (skips dynamics).
/// - Reports warnings via [SolverDiagnostics].
class LeverMechanicsSolver extends BaseMechanicsSolver {
  /// Reference to the ECS world (injected by Domain).
  final EcsResourceWorld world;

  /// Scene configuration for coordinate computation.
  final LeverSceneConfig sceneConfig;

  LeverMechanicsSolver({
    required this.world,
    this.sceneConfig = const LeverSceneConfig(),
  }) : super(
          name: 'LeverSolver',
          version: '1.0.0',
          supportedExperiments: {ExperimentType.lever},
        );

  @override
  MechanicsResult doSolve(MechanicsInput input) {
    // --- Step 1: Sync MechanicsInput → ECS components ---
    _syncInputToEcs(input);

    // --- Step 2: Run equilibrium solver ---
    final equilibriumSystem = LeverEquilibriumSystem();
    equilibriumSystem.update(world, dt: input.dt);

    // --- Step 3: Run result write system (computes render coordinates) ---
    final writeSystem = LeverResultWriteSystem();
    writeSystem.update(world, dt: input.dt);

    // --- Step 4: Convert ECS result → MechanicsResult ---
    return _convertEcsResultToOutput(input);
  }

  /// Sync [MechanicsInput] entities to ECS components.
  ///
  /// Maps [MechanicsState] fields to [WeightComponent] and
  /// [LeverBeamComponent].
  void _syncInputToEcs(MechanicsInput input) {
    for (final state in input.entities) {
      // Find matching entity by ID
      final entityId = int.tryParse(state.entityId) ?? -1;
      final entity = world.getEntity(entityId);
      if (entity == null) continue;

      // Update PositionComponent (for weights on beam)
      entity.replaceFirst<PositionComponent>(
        PositionComponent(x: state.position.dx, y: state.position.dy),
      );

      // Update WeightComponent (mass, anchorX)
      if (entity.has<WeightComponent>()) {
        final existing = entity.get<WeightComponent>()!;
        // Replace with updated mass from MechanicsInput
        // anchorX is derived from position.dx relative to beam origin
        if (existing.mass != state.mass) {
          entity.replaceFirst<WeightComponent>(
            WeightComponent(
              mass: state.mass,
              anchorX: state.position.dx,
            ),
          );
        }
      }

      // Update LeverBeamComponent (pivotX, length)
      if (entity.has<LeverBeamComponent>()) {
        // Beam state is typically static, but we could update pivotX here
        // For now, beam configuration is set via ECS components directly
      }
    }

    // Update scene config as resource
    world.setResource<LeverSceneConfig>(sceneConfig);
  }

  /// Convert ECS result resources to [MechanicsResult].
  MechanicsResult _convertEcsResultToOutput(MechanicsInput input) {
    final solveResult = world.getResource<LeverSolveResult>();
    if (solveResult == null) {
      addWarning('No LeverSolveResult resource found');
      return MechanicsResult.empty();
    }

    // Convert weight reports to MechanicsState list
    final newStates = <MechanicsState>[];
    final forceVectors = <ForceVectorSnapshot>[];

    for (final report in solveResult.weightReports) {
      // Compute screen position from report data
      final x = sceneConfig.pivotScreenX + report.xOnBeam;
      final y = sceneConfig.baselineY;

      newStates.add(
        MechanicsState(
          entityId: report.id.toString(),
          position: Offset(x, y),
          velocity: Offset(0, 0), // Weights don't move in lever experiment
          acceleration: Offset(0, 0),
          angle: solveResult.tiltDegrees * math.pi / 180.0,
          angularVelocity: 0,
          mass: report.mass,
          entityType: MechanicsEntityType.rigidBody,
        ),
      );

      // Gravity force vector (downward)
      if (report.forceN > 1e-9) {
        forceVectors.add(
          ForceVectorSnapshot(
            id: 'lever/weight_${report.id}/gravity',
            from: Offset(x, y),
            to: Offset(x, y + report.arrowLength),
            magnitudeN: report.forceN,
            label: 'F=${report.forceN.toStringAsFixed(1)}N',
            color: const Color(0xFFF44336),
          ),
        );
      }
    }

    // Build ForceAnalysis
    final forceAnalysis = ForceAnalysis(
      namedForces: _buildNamedForces(solveResult),
      netForce: Offset(0, solveResult.netMoment), // Net force along lever
      netTorque: solveResult.netMoment,
      isEquilibrium: solveResult.balanceState == 'balanced',
    );

    // Build diagnostics
    final diagnostics = SolverDiagnostics(
      iterationCount: iterationCount,
      errorMagnitude: solveResult.netMoment.abs(),
      warnings: List.from(warnings),
      metadata: {
        'solverName': name,
        'solverVersion': version,
        'balanceState': solveResult.balanceState,
        'tiltDegrees': solveResult.tiltDegrees,
      },
      elapsedMs: elapsedMs,
    );

    return MechanicsResult(
      newStates: newStates,
      forceAnalysis: forceAnalysis,
      isEquilibrium: forceAnalysis.isEquilibrium,
      diagnostics: diagnostics,
      experimentOutput: {
        'balanceState': solveResult.balanceState,
        'tiltDegrees': solveResult.tiltDegrees,
        'leftMoment': solveResult.leftMoment,
        'rightMoment': solveResult.rightMoment,
      },
      renderSnapshot: {
        'leverResult': solveResult,
        'forceVectors': forceVectors,
      },
    );
  }

  /// Build named forces from lever reports.
  Map<String, Force> _buildNamedForces(LeverSolveResult solveResult) {
    final forces = <String, Force>{};
    for (final report in solveResult.weightReports) {
      // Weight force (downward)
      forces['weight_${report.id}'] = Force(
        direction: const Offset(0, 1), // Downward
        magnitude: report.forceN,
        pointOfApplication:
            Offset(sceneConfig.pivotScreenX + report.xOnBeam, sceneConfig.baselineY),
        type: ForceType.applied,
        label: 'F=${report.forceN.toStringAsFixed(1)}N',
      );
    }
    // Add pivot reaction force (simplified)
    forces['pivot'] = Force(
      direction: const Offset(0, -1), // Upward
      magnitude: solveResult.weightReports.fold(
          0.0, (sum, r) => sum + r.forceN),
      pointOfApplication:
          Offset(sceneConfig.pivotScreenX, sceneConfig.baselineY),
      type: ForceType.normal,
      label: '支点反力',
    );
    return forces;
  }

  @override
  void reset() {
    super.reset();
    // Clear ECS resources
    world.clearResource<LeverSolveResult>();
    world.clearResource<ForceAnalysisResource>();
    world.clearResource<MotionTraceResource>();
  }
}
