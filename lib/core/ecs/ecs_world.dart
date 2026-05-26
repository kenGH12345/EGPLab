import 'ecs_component.dart';

/// ECS 实体 —— 唯一标识 ID + 组件容器。
///
/// 实体本身不包含业务逻辑，只作为组件的挂载点。
/// 每个实体可包含零个或多个组件，允许同类型组件多重挂载
///（例如一个元件的多个端口 [PortComponent]）。
class EcsEntity {
  final int id;

  /// 组件存储：类型 → 组件实例列表。
  /// 允许同类型多个组件（如多个端口）。
  final Map<Type, List<IEcsComponent>> _components = {};

  EcsEntity(this.id);

  /// 附加组件到实体。
  /// 同类型组件可重复挂载（追加到列表末尾）。
  void attach<T extends IEcsComponent>(T component) {
    _components.putIfAbsent(component.runtimeType, () => <IEcsComponent>[]);
    _components[component.runtimeType]!.add(component);
  }

  /// 获取指定类型的第一个组件，不存在则返回 null。
  T? get<T extends IEcsComponent>() {
    final list = _components[T];
    return list?.isNotEmpty == true ? list!.first as T : null;
  }

  /// 获取指定类型的所有组件实例列表。
  List<T> getAll<T extends IEcsComponent>() {
    final list = _components[T];
    return list?.cast<T>().toList() ?? <T>[];
  }

  /// 替换指定类型的第一个组件实例。
  ///
  /// 若该类型当前没有组件则等同 [attach]。
  /// 若有多个则只替换列表中的第一个，其余保留。
  /// 此 API 用于实现状态变更（例如开关切换）而无需销毁/重建实体。
  void replaceFirst<T extends IEcsComponent>(T component) {
    final list = _components[component.runtimeType];
    if (list == null || list.isEmpty) {
      attach(component);
      return;
    }
    list[0] = component;
  }

  /// 检查实体是否包含指定类型的组件。
  bool has<T extends IEcsComponent>() =>
      _components.containsKey(T) && _components[T]!.isNotEmpty;

  /// 获取实体当前拥有的所有组件类型。
  Iterable<Type> get componentTypes => _components.keys;

  /// 获取实体当前拥有的所有组件实例（调试用）。
  Iterable<IEcsComponent> get components => _components.values.expand((c) => c);

  @override
  String toString() =>
      'EcsEntity($id, components: ${_components.keys.map((t) => t.toString().split('.').last).join(', ')})';
}

/// ECS 世界 —— 管理所有实体和组件索引。
///
/// 基于 Archetype-less 的简单索引实现：
/// 每个组件类型维护一个 Set of int（包含该组件的实体 ID 集合）。
/// 查询时取多个 Set 的交集。
///
/// 适用于中等规模（小于 1000 实体）的物理实验场景。
/// 如需处理更大规模，可无缝替换为 Archetype-based Storage，接口保持不变。
class EcsWorld {
  int _nextEntityId = 1;

  /// 实体存储：ID → EcsEntity。
  final Map<int, EcsEntity> _entities = {};

  /// 组件类型 → 实体 ID 集合的索引。
  /// 用于加速按组件类型查询实体。
  final Map<Type, Set<int>> _componentIndex = {};

  /// 创建新实体并附加初始组件。
  ///
  /// 返回创建后的实体对象（包含分配的 ID）。
  EcsEntity spawn(List<IEcsComponent> components) {
    final entity = EcsEntity(_nextEntityId++);
    for (final c in components) {
      entity.attach(c);
      _componentIndex.putIfAbsent(c.runtimeType, () => <int>{});
      _componentIndex[c.runtimeType]!.add(entity.id);
    }
    _entities[entity.id] = entity;
    return entity;
  }

  /// 销毁实体并从索引中清理。
  /// 销毁后该 ID 不会被复用。
  void destroy(int entityId) {
    final entity = _entities.remove(entityId);
    if (entity == null) return;
    for (final type in entity.componentTypes) {
      _componentIndex[type]?.remove(entityId);
    }
  }

  /// 替换实体上指定类型组件的第一个实例。
  ///
  /// 用于状态变更（开关切换、烧损标记等）而无需销毁/重建实体。
  /// 实体不存在时抛 [StateError]。
  /// 组件类型不存在时直接附加（首次添加该类型）。
  void replaceComponent<T extends IEcsComponent>(int entityId, T component) {
    final entity = _entities[entityId];
    if (entity == null) {
      throw StateError('replaceComponent: entity $entityId not found');
    }
    final wasMissing = !entity.has<T>();
    entity.replaceFirst(component);
    if (wasMissing) {
      _componentIndex.putIfAbsent(component.runtimeType, () => <int>{});
      _componentIndex[component.runtimeType]!.add(entityId);
    }
  }

  /// 按 ID 查找实体，不存在返回 null。
  EcsEntity? getEntity(int entityId) => _entities[entityId];

  /// 检查实体是否存在。
  bool hasEntity(int entityId) => _entities.containsKey(entityId);

  /// 单组件查询 —— 返回所有包含 T 类型组件的 (entityId, component) 元组。
  Iterable<(int entityId, T component)>
  query1<T extends IEcsComponent>() sync* {
    final ids = _componentIndex[T];
    if (ids == null) return;
    for (final id in ids) {
      final entity = _entities[id];
      if (entity == null) continue;
      final comp = entity.get<T>();
      if (comp != null) yield (id, comp);
    }
  }

  /// 双组件联合查询 —— 返回同时包含 T1 和 T2 的 (entityId, c1, c2) 元组。
  Iterable<(int entityId, T1 c1, T2 c2)>
  query2<T1 extends IEcsComponent, T2 extends IEcsComponent>() sync* {
    final ids1 = _componentIndex[T1];
    final ids2 = _componentIndex[T2];
    if (ids1 == null || ids2 == null) return;
    // 取较小集合作为遍历起点以优化性能。
    final (smaller, larger) = ids1.length <= ids2.length
        ? (ids1, ids2)
        : (ids2, ids1);
    for (final id in smaller) {
      if (!larger.contains(id)) continue;
      final entity = _entities[id];
      if (entity == null) continue;
      final c1 = entity.get<T1>();
      final c2 = entity.get<T2>();
      if (c1 != null && c2 != null) yield (id, c1, c2);
    }
  }

  /// 三组件联合查询 —— 返回同时包含 T1、T2 和 T3 的元组。
  Iterable<(int entityId, T1 c1, T2 c2, T3 c3)> query3<
    T1 extends IEcsComponent,
    T2 extends IEcsComponent,
    T3 extends IEcsComponent
  >() sync* {
    final ids1 = _componentIndex[T1];
    final ids2 = _componentIndex[T2];
    final ids3 = _componentIndex[T3];
    if (ids1 == null || ids2 == null || ids3 == null) return;

    // 取最小集合作为迭代起点。
    final candidates = [ids1, ids2, ids3];
    candidates.sort((a, b) => a.length.compareTo(b.length));
    final smallest = candidates.first;
    final others = candidates.sublist(1);

    for (final id in smallest) {
      if (!others.every((s) => s.contains(id))) continue;
      final entity = _entities[id];
      if (entity == null) continue;
      final c1 = entity.get<T1>();
      final c2 = entity.get<T2>();
      final c3 = entity.get<T3>();
      if (c1 != null && c2 != null && c3 != null) yield (id, c1, c2, c3);
    }
  }

  /// 获取当前世界中的实体总数。
  int get entityCount => _entities.length;

  /// 获取当前世界中注册的所有组件类型。
  Iterable<Type> get registeredComponentTypes => _componentIndex.keys;

  @override
  String toString() =>
      'EcsWorld(entities: $entityCount, componentTypes: ${_componentIndex.length})';
}
