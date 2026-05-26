/// Mechanics 核心模块 —— 力学求解器抽象层
///
/// 导出力学求解器相关的所有核心类：
/// - [MechanicsSolver] 抽象接口
/// - [BaseMechanicsSolver] 模板方法基类
/// - [MechanicsState] 力学实体状态
/// - [MechanicsInput] 求解器输入
/// - [MechanicsResult] 求解器输出
/// - [Force] 力的向量表示
/// - [ForceAnalysis] 受力分析
/// - [SolverDiagnostics] 求解器诊断信息
/// - [MechanicsSolverRegistry] 求解器注册表
/// - [MechanicsEntityType] 力学实体类型
/// - [ExperimentType] 实验类型枚举
library;

export 'mechanics_solver.dart';
export 'mechanics_state.dart';
export 'mechanics_input.dart';
export 'mechanics_result.dart';
export 'force.dart';
export 'force_analysis.dart';
export 'solver_diagnostics.dart';
export 'mechanics_entity_type.dart';
