/// 求解器诊断信息
///
/// 包含求解器诊断信息（迭代次数、误差、警告等）。
/// 用于调试、性能分析和教学展示。
class SolverDiagnostics {
  /// 迭代次数（如牛顿迭代、Gauss-Seidel 等）
  final int iterationCount;

  /// 误差大小（L2 范数或最大残差）
  /// 单位取决于求解器类型
  final double errorMagnitude;

  /// 警告信息列表
  /// 非空时表示求解过程中出现了需要注意的情况
  /// 示例：["Body partially out of bounds", "Convergence slow: 15 iterations"]
  final List<String> warnings;

  /// 附加诊断数据（键值对，供扩展使用）
  /// 示例：{"converged": true, "method": "Newton-Raphson"}
  final Map<String, dynamic> metadata;

  /// 求解耗时（毫秒）
  final int elapsedMs;

  const SolverDiagnostics({
    this.iterationCount = 0,
    this.errorMagnitude = 0.0,
    this.warnings = const [],
    this.metadata = const {},
    this.elapsedMs = 0,
  });

  /// 创建空诊断（求解器无需诊断时使用）
  factory SolverDiagnostics.empty() => const SolverDiagnostics();

  /// 是否收敛（无警告且误差小于阈值）
  bool get isConverged => warnings.isEmpty && errorMagnitude < 1e-6;

  /// 是否包含警告
  bool get hasWarnings => warnings.isNotEmpty;

  /// 添加警告
  SolverDiagnostics withWarning(String warning) {
    return SolverDiagnostics(
      iterationCount: iterationCount,
      errorMagnitude: errorMagnitude,
      warnings: [...warnings, warning],
      metadata: metadata,
      elapsedMs: elapsedMs,
    );
  }

  /// 合并元数据
  SolverDiagnostics withMetadata(String key, dynamic value) {
    final newMeta = {...metadata, key: value};
    return SolverDiagnostics(
      iterationCount: iterationCount,
      errorMagnitude: errorMagnitude,
      warnings: warnings,
      metadata: newMeta,
      elapsedMs: elapsedMs,
    );
  }

  @override
  String toString() {
    final buf = StringBuffer('SolverDiagnostics(');
    buf.write('iterations: $iterationCount, ');
    buf.write('error: ${errorMagnitude.toStringAsFixed(6)}, ');
    buf.write('converged: $isConverged');
    if (hasWarnings) {
      buf.write(', warnings: $warnings');
    }
    if (metadata.isNotEmpty) {
      buf.write(', metadata: $metadata');
    }
    buf.write(', elapsed: ${elapsedMs}ms');
    buf.write(')');
    return buf.toString();
  }
}
