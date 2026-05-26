/// 力学求解器的标准输出
///
/// 包含求解后的新状态和供渲染使用的数据。
/// 设计参考 Forge2D 的 Solver 输出，但保持学科无关。
///
/// 单位分析（D29）：
/// - newStates: 位置 [m]、速度 [m/s]、加速度 [m/s²]
/// - forceAnalysis: 合力 [N]、合力矩 [N·m]
/// - isEquilibrium: 无量纲（布尔）
/// - diagnostics: 误差（取决于求解器类型）
library;

import 'force_analysis.dart';
import 'mechanics_state.dart';
import 'solver_diagnostics.dart';

/// 力学求解器的标准输出
///
/// 包含求解后的新状态和供渲染使用的数据。
/// 输出结果可直接映射到 RenderSnapshot。
class MechanicsResult {
  /// 求解后的实体状态（用于下一帧输入）
  /// 长度 = 输入实体数量（一一对应）
  final List<MechanicsState> newStates;

  /// 受力分析明细（用于调试和教学展示）
  /// 对应 physics.json conceptualAids
  final ForceAnalysis forceAnalysis;

  /// 是否达到平衡/稳定状态
  ///
  /// 不同实验的平衡判定：
  /// - 浮力：netForce ≈ 0（浮力 ≈ 重力）
  /// - 杠杆：netTorque ≈ 0（左右力矩平衡）
  /// - 电路：各节点电压稳定（收敛）
  final bool isEquilibrium;

  /// 求解器诊断信息（用于调试）
  final SolverDiagnostics diagnostics;

  /// 实验专用输出（键值对，供扩展使用）
  ///
  /// 常见键：
  /// - "verticalState": 竖直状态（浮力实验："floating"/"sinking"/"rising"）
  /// - "balanceState": 平衡态（杠杆实验："balanced"/"left_heavy"/"right_heavy"）
  /// - "submergedFraction": 浸没比例 [0, 1]（浮力实验）
  /// - "tiltAngle": 倾斜角度 [rad]（杠杆实验）
  /// - "displacedVolume": 排开水体积 [m³]（浮力实验）
  /// - "buoyantForce": 浮力大小 [N]（浮力实验）
  final Map<String, dynamic> experimentOutput;

  /// 渲染快照数据（直接用于 Canvas 绘制）
  ///
  /// 包含坐标变换后的渲染坐标，避免 Canvas 重复计算。
  /// 常见键：
  /// - "renderX": 渲染 X 坐标 [px]
  /// - "renderY": 渲染 Y 坐标 [px]
  /// - "renderAngle": 渲染角度 [rad]
  /// - "forceVectors": 力箭头列表（用于 ForceAnalysisResource）
  final Map<String, dynamic> renderSnapshot;

  const MechanicsResult({
    required this.newStates,
    required this.forceAnalysis,
    required this.isEquilibrium,
    required this.diagnostics,
    this.experimentOutput = const {},
    this.renderSnapshot = const {},
  });

  /// 创建空结果（用于测试或错误情况）
  factory MechanicsResult.empty() => MechanicsResult(
        newStates: const [],
        forceAnalysis: ForceAnalysis.empty(),
        isEquilibrium: true,
        diagnostics: SolverDiagnostics.empty(),
        experimentOutput: const {},
        renderSnapshot: const {},
      );

  /// 获取指定 ID 的新状态
  MechanicsState? getNewStateById(String id) {
    for (final s in newStates) {
      if (s.entityId == id) return s;
    }
    return null;
  }

  /// 获取实验输出值（带类型安全）
  T? getOutput<T>(String key) {
    final value = experimentOutput[key];
    return value is T ? value : null;
  }

  /// 获取渲染快照值（带类型安全）
  T? getRenderValue<T>(String key) {
    final value = renderSnapshot[key];
    return value is T ? value : null;
  }

  /// 添加实验输出（返回新实例，不可变）
  MechanicsResult withOutput(String key, dynamic value) {
    final newOutput = {...experimentOutput, key: value};
    return MechanicsResult(
      newStates: newStates,
      forceAnalysis: forceAnalysis,
      isEquilibrium: isEquilibrium,
      diagnostics: diagnostics,
      experimentOutput: newOutput,
      renderSnapshot: renderSnapshot,
    );
  }

  /// 添加渲染快照数据（返回新实例，不可变）
  MechanicsResult withRenderData(String key, dynamic value) {
    final newSnapshot = {...renderSnapshot, key: value};
    return MechanicsResult(
      newStates: newStates,
      forceAnalysis: forceAnalysis,
      isEquilibrium: isEquilibrium,
      diagnostics: diagnostics,
      experimentOutput: experimentOutput,
      renderSnapshot: newSnapshot,
    );
  }

  /// 序列化为 JSON（用于 RenderSnapshot 持久化）
  Map<String, dynamic> toJson() {
    return {
      'newStates': newStates.map((s) => s.toJson()).toList(),
      'forceAnalysis': forceAnalysis.toJson(),
      'isEquilibrium': isEquilibrium,
      'diagnostics': {
        'iterationCount': diagnostics.iterationCount,
        'errorMagnitude': diagnostics.errorMagnitude,
        'warnings': diagnostics.warnings,
        'metadata': diagnostics.metadata,
        'elapsedMs': diagnostics.elapsedMs,
      },
      'experimentOutput': experimentOutput,
      'renderSnapshot': renderSnapshot,
    };
  }

  /// 从 JSON 反序列化
  factory MechanicsResult.fromJson(Map<String, dynamic> json) {
    final statesJson = json['newStates'] as List? ?? [];
    final newStates = statesJson
        .map((s) => MechanicsState.fromJson(s as Map<String, dynamic>))
        .toList();

    final faJson = json['forceAnalysis'] as Map<String, dynamic>? ??
        <String, dynamic>{};
    final forceAnalysis = ForceAnalysis.fromJson(faJson);

    final diagJson = json['diagnostics'] as Map<String, dynamic>? ??
        <String, dynamic>{};
    final diagnostics = SolverDiagnostics(
      iterationCount: diagJson['iterationCount'] as int? ?? 0,
      errorMagnitude: (diagJson['errorMagnitude'] as num? ?? 0.0).toDouble(),
      warnings: (diagJson['warnings'] as List? ?? []).cast<String>(),
      metadata: diagJson['metadata'] as Map<String, dynamic>? ?? {},
      elapsedMs: diagJson['elapsedMs'] as int? ?? 0,
    );

    return MechanicsResult(
      newStates: newStates,
      forceAnalysis: forceAnalysis,
      isEquilibrium: json['isEquilibrium'] as bool? ?? false,
      diagnostics: diagnostics,
      experimentOutput:
          json['experimentOutput'] as Map<String, dynamic>? ?? {},
      renderSnapshot: json['renderSnapshot'] as Map<String, dynamic>? ?? {},
    );
  }

  @override
  String toString() {
    final buf = StringBuffer('MechanicsResult(');
    buf.write('states: ${newStates.length}, ');
    buf.write('equilibrium: $isEquilibrium, ');
    buf.write('force: $forceAnalysis, ');
    buf.write('diag: $diagnostics');
    if (experimentOutput.isNotEmpty) {
      buf.write(', output: $experimentOutput');
    }
    if (renderSnapshot.isNotEmpty) {
      buf.write(', render: $renderSnapshot');
    }
    buf.write(')');
    return buf.toString();
  }
}
