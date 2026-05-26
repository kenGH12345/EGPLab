import 'package:flutter_test/flutter_test.dart';
import 'package:egplab/core/mechanics/mechanics_solver.dart';
import 'package:egplab/core/mechanics/mechanics_solver_registry_enhanced.dart';
import 'package:egplab/core/physics/forge2d/forge2d_solver.dart';
import 'package:egplab/core/physics/forge2d/forge2d_solver_registration.dart';

void main() {
  group('P1 — ExperimentType.mechanics', () {
    test('mechanics type exists with code M1', () {
      expect(ExperimentType.mechanics.code, equals('M1'));
    });

    test('Forge2DSolver supports mechanics, not buoyancy or lever', () {
      final solver = Forge2DMechanicsSolver();
      expect(solver.supportedExperiments, contains(ExperimentType.mechanics));
      expect(solver.supportedExperiments, contains(ExperimentType.unknown));
      expect(solver.supportedExperiments, isNot(contains(ExperimentType.buoyancy)));
      expect(solver.supportedExperiments, isNot(contains(ExperimentType.lever)));
    });

    test('domainToExperimentType maps physics -> mechanics', () {
      expect(
        EnhancedMechanicsSolverRegistry.domainToExperimentType('physics'),
        equals(ExperimentType.mechanics),
      );
    });

    test('domainToExperimentType maps mechanics -> mechanics', () {
      expect(
        EnhancedMechanicsSolverRegistry.domainToExperimentType('mechanics'),
        equals(ExperimentType.mechanics),
      );
    });

    test('domainToExperimentType maps rigid_body -> mechanics', () {
      expect(
        EnhancedMechanicsSolverRegistry.domainToExperimentType('rigid_body'),
        equals(ExperimentType.mechanics),
      );
    });

    test('existing domain mappings are not broken (regression)', () {
      expect(
        EnhancedMechanicsSolverRegistry.domainToExperimentType('buoyancy'),
        equals(ExperimentType.buoyancy),
      );
      expect(
        EnhancedMechanicsSolverRegistry.domainToExperimentType('lever'),
        equals(ExperimentType.lever),
      );
      expect(
        EnhancedMechanicsSolverRegistry.domainToExperimentType('circuit'),
        equals(ExperimentType.circuit),
      );
      expect(
        EnhancedMechanicsSolverRegistry.domainToExperimentType('unknown_xyz'),
        equals(ExperimentType.unknown),
      );
    });
  });

  group('P0 — PhysicsEnhancedSolverRegistry', () {
    late PhysicsEnhancedSolverRegistry registry;

    setUp(() {
      registry = PhysicsEnhancedSolverRegistry();
    });

    test('registry is empty before registration', () {
      expect(registry.hasSolverFor(ExperimentType.mechanics), isFalse);
    });

    test('registerForge2DSolver makes solver discoverable', () {
      registry.registerForge2DSolver();
      expect(registry.hasSolverFor(ExperimentType.mechanics), isTrue);
    });

    test('registered solver is Forge2DMechanicsSolver', () {
      registry.registerForge2DSolver();
      final solvers = registry.getSolversForType(ExperimentType.mechanics);
      expect(solvers, hasLength(1));
      expect(solvers.first.name, equals('Forge2DSolver'));
    });

    test('registered solver metadata has correct capabilities', () {
      registry.registerForge2DSolver();
      final metadata = registry.getSolverMetadata('Forge2DSolver');
      expect(metadata, isNotNull);
      expect(metadata!.capabilities['supportsCollision'], isTrue);
      expect(metadata.capabilities['supportsJoints'], isTrue);
      expect(metadata.capabilities['supportsRealTimeDynamics'], isTrue);
    });

    test('health check passes after registration', () {
      registry.registerForge2DSolver();
      expect(registry.healthCheck(), isEmpty);
    });

    test('findMatchingSolvers returns Forge2D for mechanics type', () {
      registry.registerForge2DSolver();
      final matches = registry.findMatchingSolvers(ExperimentType.mechanics, {});
      expect(matches, isNotEmpty);
      expect(matches.first.solver.name, equals('Forge2DSolver'));
    });
  });
}
