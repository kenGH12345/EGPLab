/// MechanicsSolver 抽象接口
///
/// 所有力学求解器（浮力、杠杆、滑轮等）必须实现此接口。
/// 未来可接入 Forge2D backend 作为实现。
///
/// 设计约束：
/// 1. 无状态：solve() 不保存状态（SolverState 由外部管理）
/// 2. 不可变：输入 MechanicsInput 和输出 MechanicsResult 都是不可变的
/// 3. 可测试：输入和输出都是纯数据结构，易于编写单元测试
/// 4. 可替换：可通过 Registry 动态切换求解器实现
library;

import 'mechanics_input.dart';
import 'mechanics_result.dart';
import 'solver_diagnostics.dart';
import 'force_analysis.dart';

/// 实验类型枚举
///
/// 对应 physics.json 中的知识点代码（section.code）
/// 用于 MechanicsSolverRegistry 按实验类型查找求解器
enum ExperimentType {
  /// 浮力实验（Archimedes' principle）
  buoyancy('A1'),

  /// 杠杆实验（Lever law）
  lever('B1'),

  /// 滑轮实验（Pulley system）
  pulley('B2'),

  /// 电路实验（Ohm's law）
  circuit('C1'),

  /// 通用力学/刚体动力学（Forge2D general physics）
  mechanics('M1'),

  /// 其他/未知类型
  unknown('?');

  /// 知识点代码（对应 physics.json section.code）
  final String code;

  const ExperimentType(this.code);

  /// 从知识点代码创建
  static ExperimentType fromCode(String code) {
    for (final e in ExperimentType.values) {
      if (e.code == code) return e;
    }
    return unknown;
  }
}

/// 力学求解器抽象接口
///
/// 所有力学求解器（浮力、杠杆、滑轮等）必须实现此接口。
/// 未来可接入 Forge2D backend 作为实现。
///
/// 设计参考：
/// - Forge2D World.Solve() 方法签名
/// - Unity FixedUpdate + Physics Scene
/// - 教学实验需求（平衡/非平衡、可视化、调试）
abstract class MechanicsSolver {
  /// 求解器名称（用于注册和调试）
  ///
  /// 命名规范："<Domain>Solver"
  /// 示例："BuoyancySolver", "LeverSolver", "Forge2DSolver"
  String get name;

  /// 求解器版本（语义化版本 x.y.z）
  ///
  /// 用于 Registry 版本管理和兼容性检查
  String get version;

  /// 支持的实验类型
  ///
  /// 一个求解器可以支持多种实验类型
  /// 示例：[ExperimentType.buoyancy]
  /// 示例：[ExperimentType.lever, ExperimentType.pulley]
  Set<ExperimentType> get supportedExperiments;

  /// 执行一步力学求解
  ///
  /// [input] 当前帧的力学输入（位置、速度、外力等）
  /// 返回求解结果（新状态、受力分析、渲染数据等）
  ///
  /// 约束（D28 防御性编程）：
  /// - 必须处理 input.entities 为空的情况（返回空结果）
  /// - 必须处理 input.dt <= 0 的情况（跳过求解）
  /// - 必须通过 diagnostics 字段报告异常/警告
  /// - 返回结果必须非空（可返回 MechanicsResult.empty()）
  MechanicsResult solve(MechanicsInput input);

  /// 重置求解器状态（如累计误差、历史记录等）
  ///
  /// 在实验重新开始或切换实验时调用
  /// 对于无状态求解器，此方法是空操作
  void reset();

  /// 返回求解器描述（用于调试和 UI 展示）
  String get description => '$name v$version';

  /// 返回是否支持指定的实验类型
  bool supports(ExperimentType type) => supportedExperiments.contains(type);
}

/// MechanicsSolver 基础实现（模板方法模式）
///
/// 提供通用验证逻辑，子类只需实现 doSolve 方法。
///
/// 使用方式：
/// ```dart
/// class BuoyancyMechanicsSolver extends BaseMechanicsSolver {
///   @override
///   MechanicsResult doSolve(MechanicsInput input) {
///     // 自定义求解逻辑
///   }
/// }
/// ```
abstract class BaseMechanicsSolver implements MechanicsSolver {
  @override
  final String name;

  @override
  final String version;

  @override
  final Set<ExperimentType> supportedExperiments;

  /// 诊断信息收集器（子类可向此添加警告）
  final List<String> _warnings = [];

  /// 获取当前警告列表（只读）
  List<String> get warnings => List.unmodifiable(_warnings);

  /// 迭代计数器（子类可递增）
  int iterationCount = 0;

  /// 求解耗时（毫秒，子类可更新）
  int elapsedMs = 0;

  BaseMechanicsSolver({
    required this.name,
    required this.version,
    required this.supportedExperiments,
  });

  @override
  MechanicsResult solve(MechanicsInput input) {
    // 模板方法：通用验证逻辑
    _warnings.clear();
    iterationCount = 0;
    elapsedMs = 0;

    final stopwatch = Stopwatch()..start();

    // 防御性编程（D28）
    if (input.entities.isEmpty) {
      _warnings.add('Empty entities list, returning empty result');
      stopwatch.stop();
      elapsedMs = stopwatch.elapsedMilliseconds;
      return MechanicsResult.empty().withRenderData(
        'diagnostics',
        SolverDiagnostics(
          iterationCount: 0,
          errorMagnitude: 0.0,
          warnings: List.from(_warnings),
          elapsedMs: elapsedMs,
        ),
      );
    }

    if (input.dt <= 0) {
      _warnings.add('Invalid dt (${input.dt}), skipping solve');
      stopwatch.stop();
      elapsedMs = stopwatch.elapsedMilliseconds;
      return MechanicsResult(
        newStates: input.entities,
        forceAnalysis: ForceAnalysis.empty(),
        isEquilibrium: true,
        diagnostics: SolverDiagnostics(
          iterationCount: 0,
          errorMagnitude: 0.0,
          warnings: List.from(_warnings),
          elapsedMs: elapsedMs,
        ),
      );
    }
    // 调用子类实现
    final result = doSolve(input);
    iterationCount++;

    stopwatch.stop();
    elapsedMs = stopwatch.elapsedMilliseconds;

    // 附加诊断信息
    final diagnosticsWithTiming = result.diagnostics;

    return result.withRenderData('diagnostics', diagnosticsWithTiming);  }

  /// 子类必须实现的求解逻辑
  ///
  /// 输入已通过验证（entities 非空，dt > 0）
  /// 返回求解结果
  MechanicsResult doSolve(MechanicsInput input);

  @override
  void reset() {
    _warnings.clear();
    iterationCount = 0;
    elapsedMs = 0;
  }

  /// 添加警告（子类可调用）
  void addWarning(String warning) {
    _warnings.add(warning);
  }

  @override
  String get description => '$name v$version';

  @override
  bool supports(ExperimentType type) => supportedExperiments.contains(type);
}
