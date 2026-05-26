import 'package:flutter_test/flutter_test.dart';
import 'package:egplab/core/contracts/assembly.dart';
import 'package:egplab/core/services/spec_metadata.dart';
import 'package:egplab/domains/buoyancy/systems/buoyancy_solver_registration.dart';

import 'package:egplab/domains/buoyancy/buoyancy_domain.dart';

void main() {
  group('BuoyancyEnhancedSolverRegistry', () {
    late BuoyancyEnhancedSolverRegistry registry;
    late BuoyancyDomain domain;

    setUp(() {
      registry = BuoyancyEnhancedSolverRegistry();
      domain = BuoyancyDomain();
    });

    test('应该注册两个求解器', () {
      final solvers = registry.allSolvers;
      expect(solvers.length, 2);
      
      final names = solvers.map((s) => s.name).toList();
      expect(names, contains('BuoyancySolver'));
      expect(names, contains('Forge2DBuoyancySolver'));
    });

    test('默认回退到旧的 ECS 求解器', () {
      final spec = AssemblySpec(
        domain: 'buoyancy',
        components: const [],
        connections: const [],
      );
      
      final match = registry.getSolverForSpec(spec, domain);
      expect(match, isNotNull);
      expect(match!.solver.name, 'BuoyancySolver');
    });

    test('带有 solver:forge2d 标签时路由到 Forge2D 求解器', () {
      final spec = AssemblySpec(
        domain: 'buoyancy',
        metadata: const SpecMetadata(
          tags: ['solver:forge2d'],
        ),
        components: const [],
        connections: const [],
      );
      
      final match = registry.getSolverForSpec(spec, domain);
      expect(match, isNotNull);
      expect(match!.solver.name, 'Forge2DBuoyancySolver');
    });
  });
}
