/// ECS 核心库 —— Entity-Component-System 运行时。
library;

///
/// 提供轻量级 ECS 实现，专为物理实验场景设计：
/// - [IEcsComponent]：纯数据组件基类
/// - [EcsEntity]：实体（ID + 组件容器）
/// - [EcsWorld]：世界（实体管理 + 组件索引 + 查询）
/// - [EcsSystem]：系统（纯逻辑处理单元）
/// - [EcsResource]：资源（系统间全局数据传递）
///
/// 设计目标：
/// 1. 零外部依赖 —— 不引入第三方 ECS 框架。
/// 2. 渐进式迁移 —— 通过适配器与现有 ConfigComponent 兼容。
/// 3. 类型安全 —— 组件为强类型 Dart 类，非动态 Map。
/// 4. 性能可控 —— 基于 Set 交集的查询适用于 <1000 实体场景。
///
/// 使用示例：
/// ```dart
/// import 'core/ecs/ecs_index.dart';
///
/// final world = EcsWorld();
/// final entity = world.spawn([
///   PositionComponent(x: 100, y: 200),
///   VisualComponent(shape: 'circle'),
/// ]);
///
/// for (final (id, pos, visual) in world.query2<PositionComponent, VisualComponent>()) {
///   // 处理逻辑...
/// }
/// ```

// ECS library exports
export 'ecs_component.dart';
export 'core_ecs_components.dart';
export 'ecs_world.dart';
export 'ecs_system.dart';
export 'ecs_resource_world.dart';
export 'ecs_system_driver.dart';
export 'simulation_clock.dart';
export 'integrator.dart';
export 'event_queue_resource.dart';
export 'force_analysis_resource.dart';
export 'motion_trace_resource.dart';
