/// 受力分析明细
///
/// 包含受力分解明细（用于调试和教学展示）。
/// 对应 physics.json conceptualAids 中的力箭头可视化需求。
///
/// 设计目标：
/// 1. 支持受力分析可视化（力箭头、合力、力矩）
/// 2. 支持教学展示（命名力、分解步骤）
/// 3. 可序列化为 JSON（用于 RenderSnapshot）
library;

import 'dart:ui' show Offset;
import 'force.dart';

class ForceAnalysis {
  /// 命名力映射（力名称 → 力向量）
  ///
  /// 命名规则参考 physics.json conceptualAids：
  /// - 重力："gravity" 或 "G"
  /// - 浮力："buoyancy" 或 "F浮"
  /// - 拉力："tension" 或 "T"
  /// - 支持力："normal" 或 "N"
  final Map<String, Force> namedForces;

  /// 合力（单位：牛顿 N）
  /// ΣF = m * a
  /// 单位分析：[N] = [kg] * [m/s²]
  final Offset netForce;

  /// 合力矩（单位：牛顿·米 N·m）
  /// Στ = Σ (r_i × F_i)
  /// 单位分析：[N·m] = [m] × [N]
  /// 正方向约定：逆时针为正（右手定则）
  final double netTorque;

  /// 是否达到平衡（合力 ≈ 0 且合力矩 ≈ 0）
  final bool isEquilibrium;

  /// 受力分析步骤（用于教学展示）
  /// 示例：["1. 识别所有外力", "2. 建立坐标系", "3. 分解力"]
  final List<String>? analysisSteps;

  const ForceAnalysis({
    required this.namedForces,
    required this.netForce,
    required this.netTorque,
    this.isEquilibrium = false,
    this.analysisSteps,
  });

  /// 创建空受力分析
  factory ForceAnalysis.empty() => const ForceAnalysis(
        namedForces: {},
        netForce: Offset.zero,
        netTorque: 0.0,
        isEquilibrium: true,
      );

  /// 计算合力大小
  double get netForceMagnitude => netForce.distance;

  /// 添加命名力
  ForceAnalysis addForce(String name, Force force) {
    final newForces = {...namedForces, name: force};
    // 重新计算合力
    var sumX = 0.0;
    var sumY = 0.0;
    for (final f in newForces.values) {
      sumX += f.direction.dx * f.magnitude;
      sumY += f.direction.dy * f.magnitude;
    }
    final newNetForce = Offset(sumX, sumY);
    // 重新计算合力矩（简化：所有力作用点相对于原点）
    var sumTorque = 0.0;
    for (final f in newForces.values) {
      final r = f.pointOfApplication;
      final fx = f.direction.dx * f.magnitude;
      final fy = f.direction.dy * f.magnitude;
      // τ = r × F = r_x * F_y - r_y * F_x (2D cross product)
      sumTorque += r.dx * fy - r.dy * fx;
    }
    final newNetTorque = sumTorque;
    final equilibrium =
        newNetForce.distance < 1e-6 && newNetTorque.abs() < 1e-6;
    return ForceAnalysis(
      namedForces: newForces,
      netForce: newNetForce,
      netTorque: newNetTorque,
      isEquilibrium: equilibrium,
      analysisSteps: analysisSteps,
    );
  }

  /// 序列化为 JSON（用于 RenderSnapshot）
  Map<String, dynamic> toJson() {
    // 构建 namedForces 的 JSON 表示
    final namedForcesJson = <String, dynamic>{};
    for (final entry in namedForces.entries) {
      final key = entry.key;
      final value = entry.value;
      namedForcesJson[key] = {
        'direction': [value.direction.dx, value.direction.dy],
        'magnitude': value.magnitude,
        'pointOfApplication': [
          value.pointOfApplication.dx,
          value.pointOfApplication.dy,
        ],
        'type': value.type.name,
        if (value.label != null) 'label': value.label,
      };
    }

    return {
      'namedForces': namedForcesJson,
      'netForce': [netForce.dx, netForce.dy],
      'netTorque': netTorque,
      'isEquilibrium': isEquilibrium,
      if (analysisSteps != null) 'analysisSteps': analysisSteps,
    };
  }

  /// 从 JSON 反序列化
  factory ForceAnalysis.fromJson(Map<String, dynamic> json) {
    final forces = <String, Force>{};
    final namedForcesJson = json['namedForces'] as Map<String, dynamic>? ?? {};
    for (final entry in namedForcesJson.entries) {
      final fJson = entry.value as Map<String, dynamic>;
      forces[entry.key] = Force(
        direction: Offset(
          (fJson['direction'][0] as num).toDouble(),
          (fJson['direction'][1] as num).toDouble(),
        ),
        magnitude: (fJson['magnitude'] as num).toDouble(),
        pointOfApplication: Offset(
          (fJson['pointOfApplication'][0] as num).toDouble(),
          (fJson['pointOfApplication'][1] as num).toDouble(),
        ),
        type: ForceType.values.firstWhere(
          (e) => e.name == fJson['type'],
          orElse: () => ForceType.unknown,
        ),
        label: fJson['label'] as String?,
      );
    }
    return ForceAnalysis(
      namedForces: forces,
      netForce: Offset(
        (json['netForce'][0] as num).toDouble(),
        (json['netForce'][1] as num).toDouble(),
      ),
      netTorque: (json['netTorque'] as num).toDouble(),
      isEquilibrium: json['isEquilibrium'] as bool? ?? false,
      analysisSteps: (json['analysisSteps'] as List?)?.cast<String>(),
    );
  }

  @override
  String toString() {
    final buf = StringBuffer('ForceAnalysis(');
    buf.write('forces: ${namedForces.keys.toList()}, ');
    buf.write(
        'netForce: (${netForce.dx.toStringAsFixed(2)}, ${netForce.dy.toStringAsFixed(2)})N, ');
    buf.write('netTorque: ${netTorque.toStringAsFixed(2)}N·m, ');
    buf.write('isEquilibrium: $isEquilibrium');
    if (analysisSteps != null) {
      buf.write(', steps: $analysisSteps');
    }
    buf.write(')');
    return buf.toString();
  }
}
