/// Integration tests for [LeverMechanicsSolver].
///
/// Tests verify that the adapter correctly wraps existing ECS systems
/// and produces valid [MechanicsResult].
///
/// Test strategy (per architecture §16):
/// - AC16-1: solve() returns non-null MechanicsResult
/// - AC16-2: MechanicsResult.isEquilibrium correctly reflects lever balance
/// - AC16-3: MechanicsResult.forceAnalysis contains torque calculation
library;


import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/ecs/ecs_index.dart';
import '../../../lib/core/mechanics/mechanics.dart';
import '../../../lib/domains/lever/ecs/lever_solver_adapter.dart';
import '../../../lib/domains/lever/ecs/lever_components.dart';

void main() {
  group('LeverMechanicsSolver Integration Tests', () {
    late EcsResourceWorld world;
    late LeverMechanicsSolver solver;

    setUp(() {
      world = EcsResourceWorld();
      // Create lever beam entity (id=1) with PositionComponent
      // so _syncInputToEcs can find it via entityId='1' → getEntity(1)
      world.spawn([
        PositionComponent(x: 400.0, y: 300.0),
        LeverBeamComponent(length: 800.0, pivotX: 400.0),
      ]);
      // Create weight entities (id=2, id=3) for balanced/unbalanced tests
      world.spawn([
        PositionComponent(x: 300.0, y: 300.0),
        WeightComponent(mass: 1.0, anchorX: 300.0),
      ]);
      world.spawn([
        PositionComponent(x: 500.0, y: 300.0),
        WeightComponent(mass: 1.0, anchorX: 500.0),
      ]);
      // Register environment component as a singleton entity
      world.spawn([LeverEnvironmentComponent()]);
      solver = LeverMechanicsSolver(world: world);
    });

    tearDown(() {
      solver.reset();
    });

    test('AC16-1: solve() returns non-null MechanicsResult', () {
      // Arrange
      final input = _createMinimalInput();

      // Act
      final result = solver.solve(input);

      // Assert
      expect(result, isA<MechanicsResult>());
      expect(result.newStates, isA<List<MechanicsState>>());
      expect(result.forceAnalysis, isA<ForceAnalysis>());
      expect(result.diagnostics, isA<SolverDiagnostics>());
    });

    test('AC16-2: isEquilibrium correctly reflects lever balance', () {
      // Arrange: balanced lever (equal weights at equal distances)
      final input = _createBalancedInput();

      // Act
      final result = solver.solve(input);

      // Assert
      expect(result.isEquilibrium, isTrue);
      expect(result.forceAnalysis.isEquilibrium, isTrue);
    });

    test('AC16-2b: unbalanced lever returns isEquilibrium=false', () {
      // Arrange: unbalanced lever (one side heavier)
      final input = _createUnbalancedInput();

      // Act
      final result = solver.solve(input);

      // Assert
      expect(result.isEquilibrium, isFalse);
    });

    test('AC16-3: forceAnalysis contains torque calculation', () {
      // Arrange
      final input = _createMinimalInput();

      // Act
      final result = solver.solve(input);

      // Assert
      expect(result.forceAnalysis, isA<ForceAnalysis>());
      expect(result.forceAnalysis.netTorque, isA<double>());
      // Torque should be non-zero for unbalanced lever
      expect(result.forceAnalysis.namedForces.isNotEmpty, isTrue);
    });

    test('Solver metadata is correct', () {
      expect(solver.name, 'LeverSolver');
      expect(solver.version, '1.0.0');
      expect(solver.supports(ExperimentType.lever), isTrue);
      expect(solver.supports(ExperimentType.buoyancy), isFalse);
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
      'pivotX': 400.0,
      'beamLength': 800.0,
      'gravity': 9.8,
    },
  );
}

/// Create a balanced [MechanicsInput] (equal torques).
MechanicsInput _createBalancedInput() {
  return MechanicsInput(
    timestamp: 0.0,
    dt: 0.016,
    entities: [
      MechanicsState(
        entityId: '2',
        position: const Offset(300.0, 300.0), // 100 left of pivot
        velocity: const Offset(0.0, 0.0),
        acceleration: const Offset(0.0, 0.0),
        angle: 0.0,
        angularVelocity: 0.0,
        mass: 1.0,
        entityType: MechanicsEntityType.rigidBody,
      ),
      MechanicsState(
        entityId: '3',
        position: const Offset(500.0, 300.0), // 100 right of pivot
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
      'pivotX': 400.0,
      'beamLength': 800.0,
      'gravity': 9.8,
    },
  );
}

/// Create an unbalanced [MechanicsInput] (left side heavier).
MechanicsInput _createUnbalancedInput() {
  return MechanicsInput(
    timestamp: 0.0,
    dt: 0.016,
    entities: [
      MechanicsState(
        entityId: '2',
        position: const Offset(300.0, 300.0), // 100 left of pivot
        velocity: const Offset(0.0, 0.0),
        acceleration: const Offset(0.0, 0.0),
        angle: 0.0,
        angularVelocity: 0.0,
        mass: 2.0, // Heavier on left
        entityType: MechanicsEntityType.rigidBody,
      ),
      MechanicsState(
        entityId: '3',
        position: const Offset(500.0, 300.0), // 100 right of pivot
        velocity: const Offset(0.0, 0.0),
        acceleration: const Offset(0.0, 0.0),
        angle: 0.0,
        angularVelocity: 0.0,
        mass: 1.0, // Lighter on right
        entityType: MechanicsEntityType.rigidBody,
      ),
    ],
    externalForces: [],
    experimentParams: {
      'pivotX': 400.0,
      'beamLength': 800.0,
      'gravity': 9.8,
    },
  );
}
