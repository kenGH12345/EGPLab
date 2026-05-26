import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import '../../../../lib/core/mechanics/mechanics.dart';
import '../../../../lib/domains/lever/forge2d/forge2d_lever_solver.dart';

void main() {
  group('Forge2DLeverSolver Integration Tests', () {
    late Forge2DLeverSolver solver;

    setUp(() {
      solver = Forge2DLeverSolver();
    });

    tearDown(() {
      solver.reset();
    });

    test('Solver metadata is correct', () {
      expect(solver.name, 'Forge2DLeverSolver');
      expect(solver.version, '1.0.0');
      expect(solver.supports(ExperimentType.lever), isTrue);
    });

    test('Balanced lever remains horizontal', () {
      // Arrange: balanced lever (equal weights at equal distances)
      final input = _createBalancedInput();

      // Act
      MechanicsResult result = solver.solve(input);
      for (int i = 0; i < 10; i++) {
        final nextInput = MechanicsInput(
          timestamp: input.timestamp + input.dt * (i + 1),
          dt: input.dt,
          entities: result.newStates,
          externalForces: input.externalForces,
          experimentParams: input.experimentParams,
        );
        result = solver.solve(nextInput);
      }

      final beamState = result.newStates.firstWhere((s) => s.entityId == 'beam_1');
      print('Balanced angularVelocity: ${beamState.angularVelocity}');
      
      final renderSnapshot = result.renderSnapshot['leverResult'] as Map<String, dynamic>;
      print('Balanced tiltDegrees: ${renderSnapshot['tiltDegrees']}');

      // Assert
      expect(result.isEquilibrium, isTrue);
      
      expect(renderSnapshot['balanceState'], 'balanced');
      expect(renderSnapshot['tiltDegrees'], closeTo(0.0, 1.0));
      expect(renderSnapshot['netMoment'], closeTo(0.0, 0.1));
    });

    test('Unbalanced lever tilts correctly (left heavy)', () {
      // Arrange: left side is heavier
      final input = _createLeftHeavyInput();

      // Act
      // Step multiple times to allow rotation to accumulate
      MechanicsResult result = solver.solve(input);
      for (int i = 0; i < 10; i++) {
        final nextInput = MechanicsInput(
          timestamp: input.timestamp + input.dt * (i + 1),
          dt: input.dt,
          entities: result.newStates,
          externalForces: input.externalForces,
          experimentParams: input.experimentParams,
        );
        result = solver.solve(nextInput);
      }

      final beamState = result.newStates.firstWhere((s) => s.entityId == 'beam_1');
      print('Left heavy angularVelocity: ${beamState.angularVelocity}');

      // Assert
      expect(result.isEquilibrium, isFalse);
      
      final renderSnapshot = result.renderSnapshot['leverResult'] as Map<String, dynamic>;
      print('Left heavy tiltDegrees: ${renderSnapshot['tiltDegrees']}');
      expect(renderSnapshot['balanceState'], 'left_heavy');
      expect(renderSnapshot['netMoment'], greaterThan(0.0));
      
      // Left heavy means left side goes down.
      // In screen coords (Y down), left side down means counter-clockwise rotation.
      // So screen angle should be negative.
      expect(renderSnapshot['tiltDegrees'], lessThan(0.0));
    });

    test('Unbalanced lever tilts correctly (right heavy)', () {
      // Arrange: right side is heavier
      final input = _createRightHeavyInput();

      // Act
      MechanicsResult result = solver.solve(input);
      for (int i = 0; i < 10; i++) {
        final nextInput = MechanicsInput(
          timestamp: input.timestamp + input.dt * (i + 1),
          dt: input.dt,
          entities: result.newStates,
          externalForces: input.externalForces,
          experimentParams: input.experimentParams,
        );
        result = solver.solve(nextInput);
      }

      final beamState = result.newStates.firstWhere((s) => s.entityId == 'beam_1');
      print('Right heavy angularVelocity: ${beamState.angularVelocity}');

      // Assert
      expect(result.isEquilibrium, isFalse);
      
      final renderSnapshot = result.renderSnapshot['leverResult'] as Map<String, dynamic>;
      print('Right heavy tiltDegrees: ${renderSnapshot['tiltDegrees']}');
      expect(renderSnapshot['balanceState'], 'right_heavy');
      expect(renderSnapshot['netMoment'], lessThan(0.0));
      
      // Right heavy means right side goes down.
      // In screen coords (Y down), right side down means clockwise rotation.
      // So screen angle should be positive.
      expect(renderSnapshot['tiltDegrees'], greaterThan(0.0));
    });
  });
}

MechanicsInput _createBalancedInput() {
  return MechanicsInput(
    timestamp: 0.0,
    dt: 0.016,
    entities: [
      MechanicsState(
        entityId: 'beam_1',
        position: const Offset(400.0, 300.0),
        velocity: const Offset(0.0, 0.0),
        acceleration: const Offset(0.0, 0.0),
        angle: 0.0,
        angularVelocity: 0.0,
        mass: 1.0, // Reasonable mass to avoid mass ratio instability
        entityType: MechanicsEntityType.rigidBody,
        metadata: const {'isBeam': true},
      ),
      MechanicsState(
        entityId: 'weight_1',
        position: const Offset(300.0, 300.0), // 100 left of pivot
        velocity: const Offset(0.0, 0.0),
        acceleration: const Offset(0.0, 0.0),
        angle: 0.0,
        angularVelocity: 0.0,
        mass: 1.0,
        entityType: MechanicsEntityType.rigidBody,
        metadata: const {'anchorX': 300.0},
      ),
      MechanicsState(
        entityId: 'weight_2',
        position: const Offset(500.0, 300.0), // 100 right of pivot
        velocity: const Offset(0.0, 0.0),
        acceleration: const Offset(0.0, 0.0),
        angle: 0.0,
        angularVelocity: 0.0,
        mass: 1.0,
        entityType: MechanicsEntityType.rigidBody,
        metadata: const {'anchorX': 500.0},
      ),
    ],
    externalForces: [],
    experimentParams: {
      'gravity': 9.8,
      'sceneHeight': 600.0,
      'pivotScreenX': 400.0,
      'baselineY': 300.0,
      'beamLength': 800.0,
      'pivotX': 400.0,
    },
  );
}

MechanicsInput _createLeftHeavyInput() {
  final input = _createBalancedInput();
  final entities = List<MechanicsState>.from(input.entities);
  // Make left weight heavier
  entities[1] = entities[1].copyWith(mass: 2.0);
  return MechanicsInput(
    timestamp: input.timestamp,
    dt: input.dt,
    entities: entities,
    externalForces: input.externalForces,
    experimentParams: input.experimentParams,
  );
}

MechanicsInput _createRightHeavyInput() {
  final input = _createBalancedInput();
  final entities = List<MechanicsState>.from(input.entities);
  // Make right weight heavier
  entities[2] = entities[2].copyWith(mass: 2.0);
  return MechanicsInput(
    timestamp: input.timestamp,
    dt: input.dt,
    entities: entities,
    externalForces: input.externalForces,
    experimentParams: input.experimentParams,
  );
}
