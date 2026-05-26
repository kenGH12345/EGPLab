/// 力学实体类型枚举
///
/// 区分不同类型的力学实体，对应 Forge2D 的 BodyType 概念。
/// 用于 MechanicsSolver 分发求解逻辑和渲染策略。
///
/// 设计参考：
/// - Forge2D BodyType (static, kinematic, dynamic)
/// - 教学实验需求（刚体、流体、容器、关节）
enum MechanicsEntityType {
  /// 刚体 — 有质量、有形状，受力后产生加速度
  /// 对应 Forge2D: BodyType.dynamic
  /// 示例：杠杆上的砝码、浮力实验中的物体
  rigidBody,

  /// 流体 — 具有密度，对浸入物体施加浮力
  /// Forge2D: 无直接对应（需自定义 BuoyancyController）
  /// 示例：水杯中的液体
  fluid,

  /// 容器 — 定义边界（底面、液面），不参与动力学
  /// 对应 Forge2D: BodyType.static
  /// 示例：水杯、杠杆支架
  container,

  /// 关节/连接 — 约束两个实体的相对运动（铰链、绳索、弹簧）
  /// 对应 Forge2D: Joint
  /// 示例：杠杆支点（RevoluteJoint）、滑轮绳索（RopeJoint）
  joint,

  /// 粒子 — 质量可忽略的点状实体（用于场可视化）
  /// Forge2D: 无直接对应（可用 sensor fixture）
  /// 示例：力箭头起点、场线端点
  particle,
}

/// MechanicsEntityType 扩展方法
extension MechanicsEntityTypeX on MechanicsEntityType {
  /// 返回是否参与动力学求解（是否有质量）
  bool get isDynamic =>
      this == MechanicsEntityType.rigidBody || this == MechanicsEntityType.particle;

  /// 返回是否为静态实体（不参与动力学）
  bool get isStatic => this == MechanicsEntityType.container;

  /// 返回是否施力实体（流体施加浮力，关节施加约束力）
  bool get isForceSource =>
      this == MechanicsEntityType.fluid || this == MechanicsEntityType.joint;
}
