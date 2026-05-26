/// 力学求解器的标准输入
///
/// 包含一帧计算所需的所有物理信息。
/// 设计参考 Forge2D 的 Body 状态，但保持学科无关。
///
/// 单位分析（D29）：
/// - timestamp: [s]
/// - dt: [s]
/// - entities: 各实体的状态（位置 [m]、速度 [m/s]、质量 [kg]）
/// - externalForces: [N]
/// - experimentParams: 实验专用参数（密度 [kg/m³]、长度 [m] 等）
library;


import 'force.dart';
import 'mechanics_entity_type.dart';
import 'mechanics_state.dart';

/// 力学求解器的标准输入
///
/// 包含所有参与计算的实体状态和全局外力。
/// 求解器根据此输入计算新的状态（MechanicsResult）。
class MechanicsInput {
  /// 时间戳（秒）单位：[s]
  /// 从实验开始经过的时间
  final double timestamp;

  /// 时间步长（秒）单位：[s]
  /// 与 ECS System.update(world, dt: dt) 中的 dt 对齐
  final double dt;

  /// 所有参与计算的实体状态
  /// 长度 = 实体数量（通常为 10-100 量级）
  final List<MechanicsState> entities;

  /// 全局外力（如重力、浮力等，已计算完成）
  /// 长度 = 外力数量（通常 <10）
  /// 注意：各实体受到的特定力（如弹簧力）应在实体元数据中描述
  final List<Force> externalForces;

  /// 实验专用参数（如液体密度、杠杆臂长等）
  ///
  /// 常见键：
  /// - "fluidDensity": 液体密度 [kg/m³]
  /// - "gravity": 重力加速度 [m/s²]
  /// - "beamLength": 杠杆臂长 [m]
  /// - "pivotX": 支点位置 [m]
  /// - "containerWidth": 容器宽度 [m]
  /// - "containerHeight": 容器高度 [m]
  final Map<String, dynamic> experimentParams;

  /// 场景配置（用于渲染坐标计算）
  ///
  /// 常见键：
  /// - "pixelsPerMeter": 比例尺 [px/m]
  /// - "containerLeft": 容器左边界 [px]
  /// - "containerRight": 容器右边界 [px]
  /// - "waterSurfaceY": 液面高度 [px]
  /// - "baselineY": 杠杆基线 [px]
  final Map<String, double> sceneConfig;

  const MechanicsInput({
    required this.timestamp,
    required this.dt,
    required this.entities,
    this.externalForces = const [],
    this.experimentParams = const {},
    this.sceneConfig = const {},
  });

  /// 创建空输入（用于测试）
  factory MechanicsInput.empty() => const MechanicsInput(
        timestamp: 0.0,
        dt: 0.0,
        entities: [],
        externalForces: [],
        experimentParams: {},
        sceneConfig: {},
      );

  /// 获取指定 ID 的实体状态
  MechanicsState? getEntityById(String id) {
    for (final e in entities) {
      if (e.entityId == id) return e;
    }
    return null;
  }

  /// 获取指定类型的所有实体
  List<MechanicsState> getEntitiesByType(MechanicsEntityType type) {
    return entities.where((e) => e.entityType == type).toList();
  }

  /// 获取实验参数（带类型安全）
  T? getParam<T>(String key) {
    final value = experimentParams[key];
    return value is T ? value : null;
  }

  /// 获取场景配置值（带默认值）
  double getSceneConfig(String key, {double defaultValue = 0.0}) {
    return sceneConfig[key] ?? defaultValue;
  }

  /// 添加实体状态（返回新实例，不可变）
  MechanicsInput addEntity(MechanicsState state) {
    return MechanicsInput(
      timestamp: timestamp,
      dt: dt,
      entities: [...entities, state],
      externalForces: externalForces,
      experimentParams: experimentParams,
      sceneConfig: sceneConfig,
    );
  }

  /// 添加外力（返回新实例，不可变）
  MechanicsInput addExternalForce(Force force) {
    return MechanicsInput(
      timestamp: timestamp,
      dt: dt,
      entities: entities,
      externalForces: [...externalForces, force],
      experimentParams: experimentParams,
      sceneConfig: sceneConfig,
    );
  }

  /// 设置实验参数（返回新实例，不可变）
  MechanicsInput setParam(String key, dynamic value) {
    final newParams = {...experimentParams, key: value};
    return MechanicsInput(
      timestamp: timestamp,
      dt: dt,
      entities: entities,
      externalForces: externalForces,
      experimentParams: newParams,
      sceneConfig: sceneConfig,
    );
  }

  @override
  String toString() {
    final buf = StringBuffer('MechanicsInput(');
    buf.write('t: ${timestamp.toStringAsFixed(3)}s, ');
    buf.write('dt: ${dt.toStringAsFixed(4)}s, ');
    buf.write('entities: ${entities.length}, ');
    buf.write('externalForces: ${externalForces.length}, ');
    if (experimentParams.isNotEmpty) {
      buf.write('params: $experimentParams, ');
    }
    if (sceneConfig.isNotEmpty) {
      buf.write('scene: $sceneConfig, ');
    }
    buf.write(')');
    return buf.toString();
  }
}
