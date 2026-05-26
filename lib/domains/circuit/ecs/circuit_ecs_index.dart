/// 电路域 ECS 子系统 —— 元件组件集合与业务系统。
library;

///
/// 本目录包含电路实验的 ECS 实现：
/// - [circuit_ecs_components.dart]：8 个原子组件（电压源、电阻、开关、烧损、额定功率、端口、位置、可视）
/// - [stamp_system.dart]：Stamp 生成系统（输出 StampsResource）
/// - [mna_system.dart]：真正的 MNA 矩阵装配（含电压源扩展行/列）
/// - [gauss_solve_system.dart]：高斯消元求解 + per-component V/I/P 计算
/// - [overload_check_system.dart]：过载检测（自动从 SolveResultResource 读取功率）
/// - [event_apply_system.dart]：事件应用（消费过载事件 → 直接修改组件状态）
/// - [connection_system.dart]：连接管理（Union-Find 等电位 + 连接线坐标）
/// - core/factory：YAML → ECS 实体工厂与声明式工厂子系统

export 'circuit_ecs_components.dart';
export 'stamp_system.dart';
export 'mna_system.dart';
export 'gauss_solve_system.dart';
export 'overload_check_system.dart';
export 'event_apply_system.dart';
export 'connection_system.dart';
export 'lighting_state_component.dart';
export 'lighting_state_system.dart';
export 'yaml_to_ecs_factory.dart';
export '../../../core/factory/component_type_registry.dart';
export '../../../core/factory/component_constructor_registry.dart';
export '../../../core/factory/yaml_component_builder.dart';
export '../../../core/factory/yaml_component_loader.dart';
export '../../../core/factory/declarative_factory.dart';
