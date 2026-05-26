import 'dart:ui';
import 'package:forge2d/forge2d.dart';
import '../../../core/mechanics/mechanics.dart';
import '../../../core/physics/forge2d/forge2d_body_mapper.dart';
import 'buoyancy_force_applicator.dart';
import 'buoyancy_viewport_transform.dart';

/// Forge2D 浮力求解器
/// 
/// 结合 Forge2D 物理引擎和阿基米德原理，实现浮力实验的物理求解。
class Forge2DBuoyancySolver extends BaseMechanicsSolver {
  World _world;
  final Forge2DBodyMapper _mapper;
  final BuoyancyForceApplicator _applicator;

  Forge2DBuoyancySolver()
      : _world = World(Vector2(0, -9.8)), // Forge2D 数学坐标系，重力向下
        _mapper = Forge2DBodyMapper(),
        _applicator = const BuoyancyForceApplicator(),
        super(
          name: 'Forge2DBuoyancySolver',
          version: '1.0.0',
          supportedExperiments: {ExperimentType.buoyancy},
        );

  @override
  MechanicsResult doSolve(MechanicsInput input) {
    // 1. 读取物理常数 (SSOT: physics.json -> experimentParams)
    final gravity = _parseDouble(input.experimentParams['gravity'], 9.8);
    final fluidDensity = _parseDouble(input.experimentParams['fluidDensity'], 1000.0);
    
    // 场景高度，用于坐标转换
    final sceneHeight = _parseDouble(input.experimentParams['sceneHeight'], 600.0);
    // 液体表面 Y 坐标 (屏幕坐标)
    final screenFluidSurfaceY = _parseDouble(input.experimentParams['fluidSurfaceY'], 300.0);
    
    // 将屏幕坐标的液体表面转换为物理坐标
    final physicsFluidSurfaceY = BuoyancyViewportTransform.screenToPhysics(
      Vector2(0, screenFluidSurfaceY), 
      sceneHeight
    ).y;

    // 设置 Forge2D 重力 (Y轴向下，即负值)
    _world.gravity.setValues(0, -gravity);

    // 2. 同步 ECS 状态到 Forge2D World
    // 注意：输入的位置是屏幕坐标，需要转换为物理坐标
    final physicsEntities = input.entities.map((e) {
      final physicsPos = BuoyancyViewportTransform.screenToPhysics(
        Vector2(e.position.dx, e.position.dy), 
        sceneHeight
      );
      return e.copyWith(position: Offset(physicsPos.x, physicsPos.y));
    }).toList();
    
    _mapper.syncInputToWorld(_world, physicsEntities);

    // 3. 施加浮力
    final params = BuoyancyPhysicsParams(
      fluidDensity: fluidDensity,
      gravity: gravity,
      fluidSurfaceY: physicsFluidSurfaceY,
    );
    _applicator.applyForces(_world, params);

    // 4. 物理步进
    _world.stepDt(input.dt);

    // 5. 提取结果并转换回屏幕坐标
    final rawNewStates = _mapper.extractResultFromWorld(physicsEntities, input.dt);
    
    final newStates = rawNewStates.map((e) {
      final screenPos = BuoyancyViewportTransform.physicsToScreen(
        Vector2(e.position.dx, e.position.dy), 
        sceneHeight
      );
      return e.copyWith(position: Offset(screenPos.x, screenPos.y));
    }).toList();

    // 6. 构造渲染快照 (RenderSnapshot)
    // 这里为了兼容现有的 BuoyancyCanvas，我们需要构造类似 BuoyancyResultComponent 的数据
    // 实际应用中，可能需要一个专门的 Mapper 来生成 RenderSnapshot
    final renderSnapshot = _buildRenderSnapshot(_world, newStates, params, sceneHeight);

    return MechanicsResult(
      newStates: newStates,
      forceAnalysis: ForceAnalysis.empty(),
      isEquilibrium: _checkEquilibrium(newStates),
      diagnostics: SolverDiagnostics(
        iterationCount: 1,
        errorMagnitude: 0.0,
        warnings: List.from(warnings),
        elapsedMs: elapsedMs,
      ),
    ).withRenderData('snapshot', renderSnapshot);
  }

  @override
  void reset() {
    super.reset();
    _mapper.clear();
    _world = World(Vector2(0, -9.8));
  }

  bool _checkEquilibrium(List<MechanicsState> states) {
    for (final state in states) {
      if (state.velocity.distanceSquared > 0.001 || 
          state.angularVelocity.abs() > 0.01) {
        return false;
      }
    }
    return true;
  }

  double _parseDouble(dynamic value, double defaultValue) {
    if (value == null) return defaultValue;
    if (value is num) return value.toDouble();
    if (value is String) {
      return double.tryParse(value) ?? defaultValue;
    }
    return defaultValue;
  }
  
  Map<String, dynamic> _buildRenderSnapshot(
    World world, 
    List<MechanicsState> states, 
    BuoyancyPhysicsParams params,
    double sceneHeight,
  ) {
    final snapshot = <String, dynamic>{};
    
    for (final body in world.bodies) {
      if (body.bodyType != BodyType.dynamic) continue;
      
      final userData = body.userData;
      if (userData is! Map<String, dynamic>) continue;
      
      final entityId = userData['entityId'] as String?;
      if (entityId == null) continue;
      
      final volume = userData['volume'] as double? ?? 0.0;
      final submergedFraction = userData['submergedFraction'] as double? ?? 0.0;
      
      final displacedVolume = volume * submergedFraction;
      final buoyantForce = params.fluidDensity * displacedVolume * params.gravity;
      
      // 查找对应的 state 获取质量
      final state = states.firstWhere((s) => s.entityId == entityId, orElse: () => states.first);
      final mass = state.metadata['mass'] as double? ?? 0.0;
      final weight = mass * params.gravity;
      
      final netForce = buoyantForce - weight;
      
      String verticalState = 'floating';
      if (netForce > 0.1) verticalState = 'rising';
      else if (netForce < -0.1) verticalState = 'sinking';
      
      snapshot[entityId] = {
        'buoyantForce': buoyantForce,
        'netForce': netForce,
        'verticalState': verticalState,
        'displacedVolume': displacedVolume,
        'displacedWeight': displacedVolume * params.fluidDensity * params.gravity,
        'submergedFraction': submergedFraction,
      };
    }
    
    return snapshot;
  }
}
