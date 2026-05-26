import 'package:forge2d/forge2d.dart';
import '../../mechanics/mechanics_solver.dart';
import '../../mechanics/mechanics_input.dart';
import '../../mechanics/mechanics_result.dart';
import '../../mechanics/force_analysis.dart';
import '../../mechanics/solver_diagnostics.dart';
import 'forge2d_body_mapper.dart';

/// Forge2D 核心求解器
/// 
/// 实现了 `MechanicsSolver` 接口，内部封装了 Forge2D 的 `World`。
/// 对外保持无状态的纯函数接口 `solve(input) -> result`。
class Forge2DMechanicsSolver extends BaseMechanicsSolver {
  World _world;
  final Forge2DBodyMapper _mapper;

  Forge2DMechanicsSolver()
      : _world = World(Vector2(0, 9.8)),
        _mapper = Forge2DBodyMapper(),
        super(
          name: 'Forge2DSolver',
          version: '1.0.0',
          // Forge2D 是一个通用刚体物理引擎。
          // 它支持任何需要实时动力学的实验。
          supportedExperiments: {
            ExperimentType.mechanics,
            ExperimentType.unknown,
          },
        );

  @override
  MechanicsResult doSolve(MechanicsInput input) {
    // 1. 动态读取并设置重力
    final gravityY = _parseDouble(input.experimentParams['gravity'], 9.8);
    final gravityX = _parseDouble(input.experimentParams['gravityX'], 0.0);
    _world.gravity.setValues(gravityX, gravityY);

    // 2. 同步 ECS 状态到 Forge2D World
    _mapper.syncInputToWorld(_world, input.entities);

    // 3. 执行物理步进
    _world.stepDt(input.dt);

    // 4. 提取结果
    final newStates = _mapper.extractResultFromWorld(input.entities, input.dt);

    // 5. 构造返回结果
    // 注意：这里暂时返回空的 ForceAnalysis，如果需要详细受力分析，
    // 可以遍历 body.contacts 来提取碰撞力等信息。
    return MechanicsResult(
      newStates: newStates,
      forceAnalysis: ForceAnalysis.empty(),
      // 简单判断：如果所有物体的速度都很小，则认为达到平衡
      isEquilibrium: _checkEquilibrium(newStates),
      diagnostics: SolverDiagnostics(
        iterationCount: 1,
        errorMagnitude: 0.0,
        warnings: List.from(warnings),
        elapsedMs: elapsedMs,
      ),
    );
  }

  @override
  void reset() {
    super.reset();
    _mapper.clear();
    // 重新创建一个干净的 World
    _world = World(Vector2(0, 9.8));
  }

  bool _checkEquilibrium(List<dynamic> states) {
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
}
