/// Forge2D 求解器注册 — 将 [Forge2DMechanicsSolver] 注册到
/// [EnhancedMechanicsSolverRegistry] 并附带完整元数据。
///
/// P0 修复：此文件是连接 Forge2DMechanicsSolver 与框架发现管线的缺失环节。
/// 如果没有它，求解器将是一个无法被域或 UI 访问的孤立组件。
///
/// 设计：
/// - 扩展 [EnhancedMechanicsSolverRegistry]（与 Lever/Buoyancy 相同模式）
/// - 将 Forge2D 注册为通用力学求解器（ExperimentType.mechanics）
/// - 重写 getSolverForSpec() 以处理 'physics'/'mechanics' 域
library;

import 'dart:developer' show log;

import '../../../core/mechanics/mechanics_solver_registry_enhanced.dart';
import '../../../core/contracts/domain.dart';
import '../../../core/contracts/assembly.dart';
import 'forge2d_solver.dart';

/// 通用物理域增强注册中心
///
/// 扩展 [EnhancedMechanicsSolverRegistry]，为 Forge2D 通用刚体动力学求解器
/// 提供注册和匹配逻辑。
///
/// 使用方式（在 Domain 初始化时调用）：
/// ```dart
/// final registry = PhysicsEnhancedSolverRegistry();
/// registry.registerForge2DSolver();
/// ```
class PhysicsEnhancedSolverRegistry extends EnhancedMechanicsSolverRegistry {
  /// 注册 Forge2D 求解器到框架
  ///
  /// 调用此方法后，框架的 getSolverForSpec() 即可发现并使用 Forge2DMechanicsSolver。
  void registerForge2DSolver() {
    final solver = Forge2DMechanicsSolver();
    registerEnhanced(
      solver,
      metadata: SolverMetadata(
        name: solver.name,
        version: solver.version,
        supportedExperiments: solver.supportedExperiments,
        capabilities: {
          'supportsIntrinsicOnly': false,
          'precisionLevel': 'high',
          'computationalComplexity': 'O(n)',
          'supportsRealTimeDynamics': true,  // 支持实时动力学
          'supportsCollision': true,          // 支持碰撞检测
          'supportsJoints': true,             // 支持关节
          'supportsBuoyancy': true,           // 支持浮力
          'supportsLever': true,              // 支持杠杆
        },
        compatibility: {
          'compatibleWith': ['1.0.x'],
        },
        lastUsedAt: DateTime.now(),
      ),
    );
    log('Forge2DMechanicsSolver registered to PhysicsEnhancedSolverRegistry', level: 800);
  }

  @override
  SolverMatch? getSolverForSpec(AssemblySpec spec, IDomain domain) {
    final experimentType = EnhancedMechanicsSolverRegistry.domainToExperimentType(spec.domain);
    final parameterRequirements = {
      'domain': spec.domain,
      'componentCount': spec.components.length,
      'hasMetadata': spec.metadata != null,
    };

    final matches = findMatchingSolvers(experimentType, parameterRequirements);

    if (matches.isEmpty) {
      log('No Forge2D solver found for domain: ${spec.domain}', level: 900);
      return null;
    }

    return matches.first;
  }
}
