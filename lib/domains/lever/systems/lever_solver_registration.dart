/// Lever domain solver registration —— registers [Forge2DLeverSolver] to
/// [EnhancedMechanicsSolverRegistry] with full metadata.
library;

import 'dart:developer' show log;

import '../../../core/contracts/assembly.dart';
import '../../../core/contracts/domain.dart';
import '../../../core/mechanics/mechanics.dart';
import '../../../core/mechanics/mechanics_solver_registry_enhanced.dart';
import '../forge2d/forge2d_lever_solver.dart';

/// 杠杆域求解器注册中心
/// 
/// 负责注册和路由杠杆域的物理求解器。
/// 支持基于标签的动态路由，允许在旧的纯 ECS 求解器和新的 Forge2D 求解器之间切换。
class LeverEnhancedSolverRegistry extends EnhancedMechanicsSolverRegistry {
  static final LeverEnhancedSolverRegistry _instance = LeverEnhancedSolverRegistry._internal();

  factory LeverEnhancedSolverRegistry() {
    return _instance;
  }

  LeverEnhancedSolverRegistry._internal() {
    final forge2dSolver = Forge2DLeverSolver();
    registerEnhanced(
      forge2dSolver,
      metadata: SolverMetadata(
        name: forge2dSolver.name,
        version: forge2dSolver.version,
        supportedExperiments: forge2dSolver.supportedExperiments,
        capabilities: {
          'supportsIntrinsicOnly': false,
          'precisionLevel': 'high',
          'computationalComplexity': 'O(n)',
          'supportsRealTimeDynamics': true,
          'supportsCollision': true,
          'supportsJoints': true,
        },
        compatibility: {
          'compatibleWith': ['1.0.x'],
        },
        lastUsedAt: DateTime.now(),
      ),
    );
    log('Forge2DLeverSolver registered to LeverEnhancedSolverRegistry', level: 800);
  }

  @override
  SolverMatch? getSolverForSpec(AssemblySpec spec, IDomain domain) {
    final useForge2D = spec.metadata?.tags.contains('solver:forge2d') ?? false;

    if (useForge2D) {
      final matches = findMatchingSolvers(ExperimentType.lever, {
        'domain': spec.domain,
        'componentCount': spec.components.length,
      });
      if (matches.isNotEmpty) {
        return matches.first;
      }
    }

    return super.getSolverForSpec(spec, domain);
  }
}