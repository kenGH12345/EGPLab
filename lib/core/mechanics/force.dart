/// 力的数据结构
///
/// 表示力的向量（类型、大小、方向、作用点）。
/// 设计参考 Forge2D Force 概念，但保持学科无关。
///
/// 单位分析（D29）：
/// - magnitude: [N] = [kg·m/s²]
/// - direction: 单位向量（无量纲）
/// - pointOfApplication: [m]
library;

import 'dart:ui';

/// 力的类型枚举
///
/// 覆盖力学实验常见力类型，支持受力分析可视化。
enum ForceType {
  /// 重力 — 竖直向下，G = mg
  gravity,

  /// 浮力 — 竖直向上，F_b = ρ_fluid * V_sub * g
  buoyancy,

  /// 支持力/法向力 — 垂直于接触面
  normal,

  /// 摩擦力 — 平行于接触面，与相对运动方向相反
  friction,

  /// 外加力 — 人为施加的力（如手推、拉力）
  applied,

  /// 弹力 — 弹簧力、绳张力等，F = k·x
  spring,

  /// 合力矩 — 杠杆专用，τ = Σ m_i * g * |arm_i|
  torque,

  /// 其他/未知类型
  unknown,
}

/// 力的向量表示
///
/// 包含大小、方向、作用点、类型，可用于受力分析可视化。
class Force {
  /// 方向向量（单位向量）
  /// 示例：重力 (0, 1)，向上的浮力 (0, -1)
  final Offset direction;

  /// 力的大小（单位：牛顿 N）
  /// 单位：[N] = [kg·m/s²]
  final double magnitude;

  /// 作用点（单位：米 m，原点为画布左下角）
  /// 用于绘制力箭头（箭头起点）
  final Offset pointOfApplication;

  /// 力的类型（用于着色和标签）
  final ForceType type;

  /// 力的标签（可选，用于调试和教学展示）
  /// 示例："G", "F浮", "F₁", "F₂"
  final String? label;

  const Force({
    required this.direction,
    required this.magnitude,
    required this.pointOfApplication,
    required this.type,
    this.label,
  });

  /// 创建重力（方向竖直向下）
  /// G = m * g
  /// 单位分析：[N] = [kg] * [m/s²]
  factory Force.gravity({
    required double mass,
    required double gravity,
    required Offset pointOfApplication,
  }) {
    return Force(
      direction: const Offset(0, 1), // 屏幕 Y 轴向下
      magnitude: mass * gravity,
      pointOfApplication: pointOfApplication,
      type: ForceType.gravity,
      label: 'G',
    );
  }

  /// 创建浮力（方向竖直向上）
  /// F_b = ρ_fluid * V_sub * g
  /// 单位分析：[N] = [kg/m³] * [m³] * [m/s²]
  factory Force.buoyancy({
    required double fluidDensity,
    required double displacedVolume,
    required double gravity,
    required Offset pointOfApplication,
  }) {
    return Force(
      direction: const Offset(0, -1), // 竖直向上
      magnitude: fluidDensity * displacedVolume * gravity,
      pointOfApplication: pointOfApplication,
      type: ForceType.buoyancy,
      label: 'F浮',
    );
  }

  /// 返回力的终点（用于绘制箭头）
  /// 箭头终点 = 起点 + 方向 * 缩放长度
  Offset arrowTip({double scale = 1.0}) {
    return Offset(
      pointOfApplication.dx + direction.dx * magnitude * scale,
      pointOfApplication.dy + direction.dy * magnitude * scale,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Force &&
          direction == other.direction &&
          magnitude == other.magnitude &&
          pointOfApplication == other.pointOfApplication &&
          type == other.type;

  @override
  int get hashCode =>
      Object.hash(direction, magnitude, pointOfApplication, type);
}
