import 'ecs_world.dart';

/// 系统执行阶段 —— 决定 [EcsSystem] 在每个 tick 中的相对顺序。
///
/// 调度器（[EcsSystemDriver]）按 enum 声明顺序遍历各阶段，
/// 同一阶段内的 system 按注册顺序执行。
///
/// 阶段语义：
/// - [input]：处理外部输入（如用户切换开关、注入连接关系）。
/// - [simulation]：业务模拟层（电压/电流计算前的拓扑分析、stamp 生成等）。
/// - [solver]：数值求解层（MNA 矩阵装配 + 高斯消元）。
/// - [postProcess]：后处理（过载检测、事件应用等基于求解结果的规则）。
/// - [render]：渲染相关副作用（如计算连线坐标缓存）。
enum SystemStage { input, simulation, solver, postProcess, render }

/// ECS 系统 —— 纯逻辑处理单元。
///
/// 每个系统在每一帧（或每次 tick）中执行一次 update。
/// 系统通过 World.query* 获取关心的实体-组件组合，然后处理逻辑。
///
/// 系统设计原则：
/// 1. 单一职责 —— 每个系统只处理一种逻辑（如 stamp 生成、矩阵构建、求解等）。
/// 2. 无状态优先 —— 系统本身不应维护跨 tick 的状态，状态应存储在组件中。
/// 3. 只读查询 —— 系统在 update 中读取组件数据，修改通过事件或显式 mutation API 进行。
abstract class EcsSystem {
  const EcsSystem();

  /// 系统所属阶段。默认为 [SystemStage.simulation]，子类可重写。
  SystemStage get stage => SystemStage.simulation;

  /// Stable system id used by dependency-aware scheduling.
  /// Defaults to the runtime type name for backward compatibility.
  String get systemId => runtimeType.toString();

  /// System ids that must run before this system in the same stage.
  Set<String> get after => const {};

  /// System ids that must run after this system in the same stage.
  Set<String> get before => const {};

  /// 执行一次系统更新。
  ///
  /// [world] 提供 ECS 数据访问通道。
  /// [dt] 为时间步长（秒），用于物理模拟和动画更新，默认为 0 表示非实时模式。
  void update(EcsWorld world, {double dt = 0.0});
}

/// ECS 资源存储 —— 用于系统间传递非实体数据。
///
/// 资源是全局唯一的单例对象，不依附于任何实体。
/// 典型用途：
/// - MatrixBuildSystem 构建的 G 矩阵和 I 向量
/// - GaussSolveSystem 求解后的结果向量
/// - 全局配置对象
///
/// 系统通过 [EcsWorldWithResources.setResource] 写入资源，
/// 通过 [EcsWorldWithResources.getResource] 读取资源。
mixin EcsResource on EcsWorld {
  final Map<Type, Object> _resources = {};

  /// 设置全局资源。
  /// 同类型资源会被覆盖（后写入者优先）。
  void setResource<T>(T resource) {
    _resources[T] = resource as Object;
  }

  /// 获取全局资源，不存在返回 null。
  T? getResource<T>() => _resources[T] as T?;

  /// 清除指定类型的资源。
  void clearResource<T>() => _resources.remove(T);

  /// 清除所有资源。
  void clearAllResources() => _resources.clear();
}
