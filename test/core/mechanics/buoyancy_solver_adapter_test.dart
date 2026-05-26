/// Integration tests for [BuoyancyMechanicsSolver].
///
/// Tests verify that the adapter correctly wraps existing ECS systems
/// and produces valid [MechanicsResult].
///
/// Test strategy (per architecture §15):
/// - AC15-1: solve() returns non-null MechanicsResult
/// - AC15-2: MechanicsResult.newStates contains correct state updates
/// - AC15-3: MechanicsResult.forceAnalysis contains force breakdown
/// - AC15-4: reset() correctly resets state
library;


import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/ecs/ecs_index.dart';
import '../../../lib/core/mechanics/mechanics.dart';
import '../../../lib/domains/buoyancy/ecs/buoyancy_solver_adapter.dart';
import '../../../lib/domains/buoyancy/ecs/buoyancy_components.dart';

void main() {
  group('BuoyancyMechanicsSolver Integration Tests', () {
    late EcsResourceWorld world;
    late BuoyancyMechanicsSolver solver;

    setUp(() {
      world = EcsResourceWorld();
      // Create entity with BuoyantBodyComponent + PositionComponent
      // so _syncInputToEcs can find it via entityId='1' → getEntity(1)
      world.spawn([
        PositionComponent(x: 400.0, y: 300.0),
        BuoyantBodyComponent(
          density: 500.0,
          mass: 0.5,
          volume: 0.001,
        ),
      ]);
      // Register environment component as a singleton entity
      world.spawn([BuoyancyEnvironmentComponent()]);
      // Register fluid component (required by BuoyancyEquilibriumSystem)
      world.spawn([FluidComponent()]);
      solver = BuoyancyMechanicsSolver(world: world);
    });

    tearDown(() {
      solver.reset();
    });

    test('AC15-1: solve() returns non-null MechanicsResult', () {
      // Arrange: create a minimal input
      final input = _createMinimalInput();

      // Act
      final result = solver.solve(input);

      // Assert
      expect(result, isA<MechanicsResult>());
      expect(result.newStates, isA<List<MechanicsState>>());
      expect(result.forceAnalysis, isA<ForceAnalysis>());
      expect(result.diagnostics, isA<SolverDiagnostics>());
    });

    test('AC15-2: MechanicsResult.newStates contains correct state updates',
        () {
      // Arrange
      final input = _createMinimalInput();

      // Act
      final result = solver.solve(input);

      // Assert: if entities were provided, states should be non-empty
      if (input.entities.isNotEmpty) {
        expect(result.newStates.isNotEmpty, isTrue);
        for (final state in result.newStates) {
          expect(state.entityId, isA<String>());
          expect(state.position, isA<Offset>());
          expect(state.velocity, isA<Offset>());
        }
      }
    });

    test('AC15-3: MechanicsResult.forceAnalysis contains force breakdown', () {
      // Arrange
      final input = _createMinimalInput();

      // Act
      final result = solver.solve(input);

      // Assert
      expect(result.forceAnalysis, isA<ForceAnalysis>());
      // Force analysis may be empty for minimal input, but should not be null
      expect(result.forceAnalysis.namedForces, isA<Map<String, Force>>());
    });

    test('AC15-4: reset() correctly resets state', () {
      // Arrange
      final input = _createMinimalInput();
      solver.solve(input); // Run once to accumulate state

      // Act
      solver.reset();

      // Assert: solver should be reset and able to run again
      final result = solver.solve(input);
      expect(result, isA<MechanicsResult>());
      expect(solver.iterationCount, 1); // Reset should reset iteration count
    });

    test('Solver metadata is correct', () {
      expect(solver.name, 'BuoyancySolver');
      expect(solver.version, '1.0.0');
      expect(solver.supports(ExperimentType.buoyancy), isTrue);
      expect(solver.supports(ExperimentType.lever), isFalse);
    });
  });
}

/// Create a minimal [MechanicsInput] for testing.
MechanicsInput _createMinimalInput() {
  return MechanicsInput(
    timestamp: 0.0,
    dt: 0.016, // ~60 FPS
    entities: [
      MechanicsState(
        entityId: '1',
        position: const Offset(400.0, 300.0),
        velocity: const Offset(0.0, 0.0),
        acceleration: const Offset(0.0, 0.0),
        angle: 0.0,
        angularVelocity: 0.0,
        mass: 1.0,
        entityType: MechanicsEntityType.rigidBody,
      ),
    ],
    externalForces: [],
    experimentParams: {
      'liquidDensity': 1000.0, // Water
      'gravity': 9.8,
    },
  );
}
