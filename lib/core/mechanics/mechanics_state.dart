/// 力学实体的标准状态
///
/// 参考 Forge2D 的 Body 状态设计，但保持简洁和学科无关。
/// 所有物理量使用 SI 单位制（米、千克、秒、牛顿）。
///
/// 单位分析（D29）：
/// - position: [m]
/// - velocity: [m/s]
/// - acceleration: [m/s²]
/// - angle: [rad]（弧度）
/// - angularVelocity: [rad/s]
/// - mass: [kg]
library;

import 'dart:ui';

import 'mechanics_entity_type.dart';

/// 力学实体的标准状态
///
/// 参考 Forge2D 的 Body 状态设计，但保持简洁。
/// 用于 MechanicsSolver 的输入和输出。
class MechanicsState {
  /// 实体唯一标识（对应 ECS Entity ID）
  final String entityId;

  /// 位置 (x, y) 单位：米 [m]
  /// 原点通常为画布左下角
  final Offset position;

  /// 速度 (vx, vy) 单位：米/秒 [m/s]
  final Offset velocity;

  /// 加速度 (ax, ay) 单位：米/秒² [m/s²]
  final Offset acceleration;

  /// 角度（弧度）单位：[rad]
  /// 0 = 水平向右，π/2 = 竖直向上（数学坐标系）
  /// 注意：屏幕坐标系 Y 轴向下，需要转换
  final double angle;

  /// 角速度（弧度/秒）单位：[rad/s]
  /// 正 = 逆时针（数学坐标系）
  final double angularVelocity;

  /// 质量（千克）单位：[kg]
  /// 对于流体/容器等无质量实体，设为 0 或无穷大
  final double mass;

  /// 实体类型（用于求解器分发）
  final MechanicsEntityType entityType;

  /// 是否启用（暂停时设为 false）
  final bool isActive;

  /// 附加数据（键值对，供扩展使用）
  /// 示例：{"density": 500, "volume": 0.002}
  final Map<String, dynamic> metadata;

  const MechanicsState({
    required this.entityId,
    required this.position,
    required this.velocity,
    required this.acceleration,
    this.angle = 0.0,
    this.angularVelocity = 0.0,
    required this.mass,
    required this.entityType,
    this.isActive = true,
    this.metadata = const {},
  });

  /// 创建静止状态的便捷构造函数
  factory MechanicsState.atRest({
    required String entityId,
    required Offset position,
    required double mass,
    required MechanicsEntityType entityType,
    Map<String, dynamic>? metadata,
  }) {
    return MechanicsState(
      entityId: entityId,
      position: position,
      velocity: Offset.zero,
      acceleration: Offset.zero,
      angle: 0.0,
      angularVelocity: 0.0,
      mass: mass,
      entityType: entityType,
      metadata: metadata ?? {},
    );
  }

  /// 从 JSON 反序列化
  factory MechanicsState.fromJson(Map<String, dynamic> json) {
    return MechanicsState(
      entityId: json['entityId'] as String,
      position: Offset(
        (json['position'][0] as num).toDouble(),
        (json['position'][1] as num).toDouble(),
      ),
      velocity: Offset(
        (json['velocity'][0] as num).toDouble(),
        (json['velocity'][1] as num).toDouble(),
      ),
      acceleration: Offset(
        (json['acceleration'][0] as num).toDouble(),
        (json['acceleration'][1] as num).toDouble(),
      ),
      angle: (json['angle'] as num? ?? 0.0).toDouble(),
      angularVelocity: (json['angularVelocity'] as num? ?? 0.0).toDouble(),
      mass: (json['mass'] as num).toDouble(),
      entityType: MechanicsEntityType.values.firstWhere(
        (e) => e.name == json['entityType'],
        orElse: () => MechanicsEntityType.rigidBody,
      ),
      isActive: json['isActive'] as bool? ?? true,
      metadata: (json['metadata'] as Map<String, dynamic>? ?? {}),
    );
  }

  /// 序列化为 JSON（用于 RenderSnapshot）
  Map<String, dynamic> toJson() {
    return {
      'entityId': entityId,
      'position': [position.dx, position.dy],
      'velocity': [velocity.dx, velocity.dy],
      'acceleration': [acceleration.dx, acceleration.dy],
      'angle': angle,
      'angularVelocity': angularVelocity,
      'mass': mass,
      'entityType': entityType.name,
      'isActive': isActive,
      'metadata': metadata,
    };
  }

  /// 返回动能 E_k = ½mv²
  /// 单位：[J] = [kg] * [m²/s²]
  double get kineticEnergy =>
      0.5 * mass * velocity.distanceSquared;

  /// 返回势能 E_p = mgh（需要指定参考高度）
  /// 单位：[J] = [kg] * [m/s²] * [m]
  double potentialEnergy(double refHeight) =>
      mass * (9.8) * (position.dy - refHeight);

  /// 返回动量 p = mv
  /// 单位：[kg·m/s]
  Offset get momentum => Offset(velocity.dx * mass, velocity.dy * mass);

  /// 复制并修改部分字段
  MechanicsState copyWith({
    String? entityId,
    Offset? position,
    Offset? velocity,
    Offset? acceleration,
    double? angle,
    double? angularVelocity,
    double? mass,
    MechanicsEntityType? entityType,
    bool? isActive,
    Map<String, dynamic>? metadata,
  }) {
    return MechanicsState(
      entityId: entityId ?? this.entityId,
      position: position ?? this.position,
      velocity: velocity ?? this.velocity,
      acceleration: acceleration ?? this.acceleration,
      angle: angle ?? this.angle,
      angularVelocity: angularVelocity ?? this.angularVelocity,
      mass: mass ?? this.mass,
      entityType: entityType ?? this.entityType,
      isActive: isActive ?? this.isActive,
      metadata: metadata ?? this.metadata,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MechanicsState &&
          entityId == other.entityId &&
          position == other.position &&
          velocity == other.velocity &&
          acceleration == other.acceleration &&
          angle == other.angle &&
          angularVelocity == other.angularVelocity &&
          mass == other.mass &&
          entityType == other.entityType &&
          isActive == other.isActive;

  @override
  int get hashCode => Object.hash(
        entityId,
        position,
        velocity,
        acceleration,
        angle,
        angularVelocity,
        mass,
        entityType,
        isActive,
      );

  @override
  String toString() {
    return 'MechanicsState(id: $entityId, pos: ($position), '
        'vel: ($velocity), acc: ($acceleration), '
        'angle: ${angle.toStringAsFixed(3)}rad, '
        'mass: ${mass}kg, type: $entityType, '
        'active: $isActive)';
  }
}
