/// Buoyancy domain solver registration —— registers [BuoyancyMechanicsSolver] to
/// [EnhancedMechanicsSolverRegistry] with full metadata.
///
/// T2 Task: Buoyancy Domain Reference Implementation (四层架构参考实现)
/// 1. EnhancedMechanicsSolverRegistry 注册求解器（完成）
/// 2. EnhancedSpecValidator 验证参数（待完成）
/// 3. SolverStateSerializer 序列化状态（待完成）
/// 4. EgpspaceRenderSnapshot 生成渲染快照（待完成）
///
/// 设计原则（遵循 §3.5 参数分类判定法）：
/// - Intrinsic参数：物体密度（density）、质量（mass）、体积（volume）、流体密度（fluidDensity）
/// - Derived参数：浮力（buoyantForce）、重力（weight）、净力（netForce）、浸没深度（submergedFraction）
///
/// 设计原则（遵循 §4.5.4 元件化绘制）：
/// - Canvas只绘制，不计算
/// - 一个CustomPainter只绘制一种元件
library;

import 'dart:developer' show log;

import '../../../core/ecs/ecs_index.dart';
import '../../../core/ecs/ecs_resource_world.dart';
import '../../../core/mechanics/mechanics_solver_registry_enhanced.dart';
import '../../../core/contracts/domain.dart';
import '../../../core/contracts/assembly.dart';
import '../ecs/buoyancy_solver_adapter.dart';
import '../ecs/buoyancy_components.dart';
import '../forge2d/forge2d_buoyancy_solver.dart';

/// 浮力域增强注册中心
///
/// 扩展 [EnhancedMechanicsSolverRegistry]，为浮力域提供专门的求解器注册和匹配逻辑。
///
/// 设计原则（遵循 §3.5 参数分类判定法）：
/// - Intrinsic参数：物体密度（density）、质量（mass）、体积（volume）、流体密度（fluidDensity）
/// - Derived参数：浮力（buoyantForce）、重力（weight）、净力（netForce）、浸没深度（submergedFraction）
class BuoyancyEnhancedSolverRegistry extends EnhancedMechanicsSolverRegistry {
  
  BuoyancyEnhancedSolverRegistry() {
    _registerSolvers();
  }

  void _registerSolvers() {
    // 注册旧的 ECS 求解器
    final ecsSolver = BuoyancyMechanicsSolver(
      world: EcsResourceWorld(), // 占位，实际使用时需要传入真实的 world
      sceneConfig: const BuoyancySceneConfig(),
    );
    registerEnhanced(
      ecsSolver,
      metadata: SolverMetadata(
        name: ecsSolver.name,
        version: ecsSolver.version,
        supportedExperiments: ecsSolver.supportedExperiments,
        capabilities: {
          'supportsIntrinsicOnly': false,
          'precisionLevel': 'medium',
          'computationalComplexity': 'O(n)',
          'supportsRealTimeDynamics': false,
        },
        lastUsedAt: DateTime.now(),
      ),
    );

    // 注册新的 Forge2D 求解器
    final forge2dSolver = Forge2DBuoyancySolver();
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
        },
        lastUsedAt: DateTime.now(),
      ),
    );
  }

  /// 根据world创建浮力求解器实例 (向后兼容)
  ///
  /// [world] ECS world实例
  /// 返回配置好的[BuoyancyMechanicsSolver]
  BuoyancyMechanicsSolver createBuoyancySolver(EcsResourceWorld world) {
    return BuoyancyMechanicsSolver(
      world: world,
      sceneConfig: const BuoyancySceneConfig(),
    );
  }

  @override
  SolverMatch? getSolverForSpec(AssemblySpec spec, IDomain domain) {
    // 浮力域专用的求解器匹配逻辑
    final parameterRequirements = {
      'domain': spec.domain,
      'componentCount': spec.components.length,
      'hasMetadata': spec.metadata != null,
      'intrinsicCount': 4, // density, mass, volume, fluidDensity
      'derivedCount': 4, // buoyantForce, weight, netForce, submergedFraction
    };

    final experimentType = EnhancedMechanicsSolverRegistry.domainToExperimentType(spec.domain);
    final matches = findMatchingSolvers(experimentType, parameterRequirements);

    if (matches.isEmpty) {
      log('No solver found for buoyancy domain: ${spec.domain}', level: 900);
      return null;
    }

    // 路由逻辑：根据 metadata.tags 决定使用哪个求解器
    final hasForge2dTag = spec.metadata?.tags.contains('solver:forge2d') ?? false;
    
    if (hasForge2dTag) {
      // 尝试找到 Forge2D 求解器
      for (final match in matches) {
        if (match.solver.name == 'Forge2DBuoyancySolver') {
          return match;
        }
      }
    }

    // 默认回退到旧的 ECS 求解器
    for (final match in matches) {
      if (match.solver.name == 'BuoyancySolver') {
        return match;
      }
    }

    return matches.first;
  }
}