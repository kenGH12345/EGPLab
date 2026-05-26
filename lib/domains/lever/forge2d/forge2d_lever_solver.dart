import 'dart:ui';
import 'package:forge2d/forge2d.dart';
import '../../../core/mechanics/mechanics.dart';
import '../../../core/physics/forge2d/forge2d_body_mapper.dart';
import 'lever_viewport_transform.dart';

/// Forge2D 杠杆求解器
/// 
/// 结合 Forge2D 物理引擎，实现杠杆实验的真实刚体动力学求解。
/// 严格遵守 §4.7 第三方引擎接入规范（外部无状态，内部可缓存）。
class Forge2DLeverSolver extends BaseMechanicsSolver {
  World _world;
  final Forge2DBodyMapper _mapper;
  
  // 缓存关节，避免重复创建
  RevoluteJoint? _fulcrumJoint;
  final Map<String, WeldJoint> _weightJoints = {};

  Forge2DLeverSolver()
      : _world = World(Vector2(0, -9.8)), // Forge2D 数学坐标系，重力向下
        _mapper = Forge2DBodyMapper(),
        super(
          name: 'Forge2DLeverSolver',
          version: '1.0.0',
          supportedExperiments: {ExperimentType.lever},
        );

  @override
  MechanicsResult doSolve(MechanicsInput input) {
    // 1. 读取物理常数 (SSOT: physics.json -> experimentParams)
    final gravity = _parseDouble(input.experimentParams['gravity'], 9.8);
    final sceneHeight = _parseDouble(input.experimentParams['sceneHeight'], 600.0);
    final pivotScreenX = _parseDouble(input.experimentParams['pivotScreenX'], 400.0);
    final baselineY = _parseDouble(input.experimentParams['baselineY'], 300.0);
    final beamLength = _parseDouble(input.experimentParams['beamLength'], 1.0);
    final pivotX = _parseDouble(input.experimentParams['pivotX'], 0.5);
    final pixelsPerMeter = _parseDouble(input.experimentParams['pixelsPerMeter'], 480.0);

    // 设置 Forge2D 重力 (Y轴向下，即负值)
    _world.gravity.setValues(0, -gravity);

    // 2. 同步 ECS 状态到 Forge2D World
    // 注意：输入的位置是屏幕坐标，需要转换为物理坐标
    final physicsEntities = input.entities.map((e) {
      final physicsPos = LeverViewportTransform.screenToPhysics(
        Vector2(e.position.dx, e.position.dy), 
        sceneHeight,
        pixelsPerMeter,
      );
      final physicsAngle = LeverViewportTransform.screenAngleToPhysics(e.angle);
      return e.copyWith(
        position: Offset(physicsPos.x, physicsPos.y),
        angle: physicsAngle,
      );
    }).toList();
    
    _mapper.syncInputToWorld(_world, physicsEntities);

    // 3. 动态构建/更新关节拓扑
    _updateJoints(physicsEntities, pivotScreenX, baselineY, sceneHeight, pivotX, pixelsPerMeter);

    // 4. 物理步进
    _world.stepDt(input.dt);

    // 5. 提取结果并转换回屏幕坐标
    final rawNewStates = _mapper.extractResultFromWorld(physicsEntities, input.dt);
    
    final newStates = rawNewStates.map((e) {
      final screenPos = LeverViewportTransform.physicsToScreen(
        Vector2(e.position.dx, e.position.dy), 
        sceneHeight,
        pixelsPerMeter,
      );
      final screenAngle = LeverViewportTransform.physicsAngleToScreen(e.angle);
      return e.copyWith(
        position: Offset(screenPos.x, screenPos.y),
        angle: screenAngle,
      );
    }).toList();

    // 6. 构造渲染快照 (RenderSnapshot)
    final renderSnapshot = _buildRenderSnapshot(newStates, gravity, pivotX, beamLength);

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
    ).withRenderData('leverResult', renderSnapshot);
  }

  @override
  void reset() {
    super.reset();
    _mapper.clear();
    _world = World(Vector2(0, -9.8));
    _fulcrumJoint = null;
    _weightJoints.clear();
  }

  void _updateJoints(
    List<MechanicsState> entities, 
    double pivotScreenX, 
    double baselineY, 
    double sceneHeight,
    double pivotX,
    double pixelsPerMeter,
  ) {
    // 查找支点和杠杆
    Body? fulcrumBody;
    Body? beamBody;
    final weightBodies = <String, Body>{};

    for (final body in _world.bodies) {
      final userData = body.userData;
      if (userData is! Map<String, dynamic>) continue;
      
      final entityId = userData['entityId'] as String?;
      if (entityId == null) continue;

      final type = userData['entityType'] as MechanicsEntityType?;
      if (type == MechanicsEntityType.container) {
        fulcrumBody = body;
      } else if (type == MechanicsEntityType.rigidBody) {
        // 简单区分：质量为 0 的是杠杆（假设杠杆本身无质量或质量极小），有质量的是重物
        // 更好的做法是通过 metadata 传递类型
        final isBeam = userData['isBeam'] as bool? ?? false;
        if (isBeam) {
          beamBody = body;
        } else {
          weightBodies[entityId] = body;
        }
      }
    }

    // 如果没有支点，创建一个虚拟的静态支点
    if (fulcrumBody == null) {
      final fulcrumPos = LeverViewportTransform.screenToPhysics(
        Vector2(pivotScreenX, baselineY), 
        sceneHeight,
        pixelsPerMeter,
      );
      final bodyDef = BodyDef()
        ..type = BodyType.static
        ..position = fulcrumPos;
      fulcrumBody = _world.createBody(bodyDef);
      fulcrumBody.userData = {'entityId': 'virtual_fulcrum', 'entityType': MechanicsEntityType.container};
    }

    // 建立支点-杠杆关节 (RevoluteJoint)
    if (beamBody != null && _fulcrumJoint == null) {
      final jointDef = RevoluteJointDef()
        ..initialize(fulcrumBody, beamBody, fulcrumBody.position);
      _fulcrumJoint = RevoluteJoint(jointDef);
      _world.createJoint(_fulcrumJoint!);
    }

    // 建立杠杆-重物关节 (WeldJoint)
    // 先清理已经不存在的重物关节
    final currentWeightIds = weightBodies.keys.toSet();
    _weightJoints.removeWhere((id, joint) {
      if (!currentWeightIds.contains(id)) {
        _world.destroyJoint(joint);
        return true;
      }
      return false;
    });

    // 为新重物创建关节
    if (beamBody != null) {
      for (final entry in weightBodies.entries) {
        final id = entry.key;
        final weightBody = entry.value;
        
        if (!_weightJoints.containsKey(id)) {
          final jointDef = WeldJointDef()
            ..initialize(beamBody, weightBody, weightBody.position);
          final joint = WeldJoint(jointDef);
          _weightJoints[id] = joint;
          _world.createJoint(joint);
        }
      }
    }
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
    List<MechanicsState> states, 
    double gravity,
    double pivotX,
    double beamLength,
  ) {
    double leftMoment = 0;
    double rightMoment = 0;
    double tiltDegrees = 0;

    for (final state in states) {
      final isBeam = state.metadata['isBeam'] as bool? ?? false;
      if (isBeam) {
        tiltDegrees = state.angle * 180 / 3.141592653589793;
        continue;
      }

      // 计算力矩
      final mass = state.mass;
      final anchorX = state.metadata['anchorX'] as double? ?? 0.0;
      final arm = anchorX - pivotX;
      
      if (arm == 0) continue;
      final moment = mass * gravity * arm.abs();
      if (arm < 0) {
        leftMoment += moment;
      } else {
        rightMoment += moment;
      }
    }

    final netMoment = leftMoment - rightMoment;
    final balanceState = netMoment.abs() < 1e-6
        ? 'balanced'
        : (netMoment > 0 ? 'left_heavy' : 'right_heavy');

    return {
      'leftMoment': leftMoment,
      'rightMoment': rightMoment,
      'netMoment': netMoment,
      'balanceState': balanceState,
      'tiltDegrees': tiltDegrees,
      'gravity': gravity,
    };
  }
}
