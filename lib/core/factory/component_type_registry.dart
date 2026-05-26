import '../ecs/ecs_component.dart' show IEcsComponent;
import '../ecs/ecs_world.dart';
import 'component_kind_meta.dart';
import '../contracts/domain.dart';

/// 元件构建器签名 —— 输入 YAML 属性，输出该元件的 ECS 组件列表。
///
/// [props] 为 YAML 解析后的属性映射，
/// [position] 为构造好的 PositionComponent（已由调度方插入）。
/// 返回的组件列表将被 [EcsWorld.spawn] 一并附加到新实体上。
typedef ComponentBuilder =
    List<IEcsComponent> Function(Map<String, dynamic> props);

/// 元件类型注册表 —— kind → builder 的映射。
///
/// 设计目标：
/// 1. **配置化** —— 新增元件无需改 switch-case，仅注册一次构建器。
/// 2. **AI 友好** —— AI 生成元件时只需提供 kind + props + builder 描述，即可挂入运行时。
/// 3. **可测试** —— 注册表是普通对象，单测可注入桩 builder。
class ComponentTypeRegistry {
  final Map<String, ComponentBuilder> _builders = {};
  final Map<String, ComponentKindMeta> _metadata = {};

  /// 注册指定 kind 的构建器（无元数据）。重复注册时后者覆盖前者（适用于热更新）。
  void register(String kind, ComponentBuilder builder) {
    _builders[kind] = builder;
  }

  /// 注册指定 kind 的构建器并附带元数据 —— SpecValidator 走这条路径。
  void registerWithMeta(
    String kind,
    ComponentBuilder builder,
    ComponentKindMeta meta,
  ) {
    _builders[kind] = builder;
    _metadata[kind] = meta;
  }

  /// 注销指定 kind 的构建器（调试/卸载场景）。
  void unregister(String kind) {
    _builders.remove(kind);
    _metadata.remove(kind);
  }

  /// 检查是否已注册某 kind。
  bool has(String kind) => _builders.containsKey(kind);

  /// 列出所有已注册的 kind。
  List<String> get registeredKinds => List.unmodifiable(_builders.keys);

  /// 读取 kind 元数据；未注册或无元数据时返回 [ComponentKindMeta.empty]。
  ComponentKindMeta metaOf(String kind) =>
      _metadata[kind] ?? ComponentKindMeta.empty;

  /// 调用指定 kind 的构建器；未注册时抛 [ArgumentError]。
  List<IEcsComponent> build(String kind, Map<String, dynamic> props) {
    final builder = _builders[kind];
    if (builder == null) {
      throw ArgumentError('未知的元件类型: $kind（未注册到 ComponentTypeRegistry）');
    }
    return builder(props);
  }
}

/// SharedComponentIndex —— 把 [ComponentTypeRegistry] 适配为 [IComponentRegistry]。
///
/// SpecValidator 依赖 [IComponentRegistry] 抽象接口检查 kind/port 合法性；
/// 域通过此适配器把元件注册表暴露给 Validator，
/// 而无需 Validator 反向依赖具体域的 factory 实现。
class SharedComponentIndex implements IComponentRegistry {
  final ComponentTypeRegistry _registry;

  const SharedComponentIndex(this._registry);

  @override
  bool hasKind(String kind) => _registry.has(kind);

  @override
  Set<String> portsOf(String kind) => _registry.metaOf(kind).portKeys;

  @override
  List<String> get registeredKinds => _registry.registeredKinds;
}
