/// 电路闭合性检查器 —— 区分链路连接与元件状态。
///
/// 在实验加载后、首次求解前调用。检查项（按严重度降序）：
/// - ERROR: 无效端口引用（连接指向不存在的 entity/port）
/// - WARNING: 孤立端口（port 未被任何连接引用）
/// - WARNING: 多连通分量（电路不连通）
/// - INFO: 开关断开（元件状态，非连接错误）
/// - INFO: 元件烧毁（元件状态，非连接错误）
library;

import '../../../core/ecs/ecs_world.dart';
import '../../../core/topology/topology_resource.dart';
import '../ecs/circuit_ecs_components.dart';

enum ClosureIssueType {
  ORPHAN_PORT,
  INVALID_REF,
  DISCONNECTED_COMPONENT,
  SWITCH_OPEN,
  COMPONENT_BURNT,
}

enum ClosureSeverity { INFO, WARNING, ERROR }

class ClosureDiagnostic {
  final ClosureIssueType type;
  final ClosureSeverity severity;
  final String messageEn;
  final String messageZh;
  final List<String> affectedPorts;
  final List<int> affectedEntities;

  const ClosureDiagnostic({
    required this.type,
    required this.severity,
    required this.messageEn,
    required this.messageZh,
    this.affectedPorts = const [],
    this.affectedEntities = const [],
  });
}

class CircuitClosureChecker {
  const CircuitClosureChecker();

  List<ClosureDiagnostic> check(EcsWorld world, TopologyResource topology) {
    final diagnostics = <ClosureDiagnostic>[];

    // 0. 无效端口引用检测
    _checkInvalidRefs(world, topology, diagnostics);

    // 1. 孤立端口检测
    _checkOrphanPorts(world, topology, diagnostics);

    // 2. 连通分量检测
    _checkComponents(topology, diagnostics);

    // 3. 元件状态检测（开关/烧毁 — 不视为连接违规）
    _checkComponentStates(world, diagnostics);

    return diagnostics;
  }

  /// 检测连接是否引用了不存在的 entity 或 port。
  void _checkInvalidRefs(
    EcsWorld world,
    TopologyResource topology,
    List<ClosureDiagnostic> diagnostics,
  ) {
    // 收集所有存在的 portId（从 portToEntity 和已注册 entity 的 PortComponent）
    final validParts = <String>{};
    for (final entry in topology.portToEntity.entries) {
      validParts.add(entry.key);
    }

    // 检查 portAdjacency 中的引用
    for (final entry in topology.portAdjacency.entries) {
      final portId = entry.key;
      // 解析 "entityId/portKey" 格式
      final parts = portId.split('/');
      if (parts.length != 2) {
        diagnostics.add(ClosureDiagnostic(
          type: ClosureIssueType.INVALID_REF,
          severity: ClosureSeverity.ERROR,
          messageEn: 'Invalid port reference format: "$portId"',
          messageZh: '无效端口引用格式："$portId"',
          affectedPorts: [portId],
        ));
        continue;
      }
      final entityId = int.tryParse(parts[0]);
      if (entityId == null) {
        diagnostics.add(ClosureDiagnostic(
          type: ClosureIssueType.INVALID_REF,
          severity: ClosureSeverity.ERROR,
          messageEn: 'Port $portId references non-numeric entity ID',
          messageZh: '端口 $portId 引用了非数字的实体 ID',
          affectedPorts: [portId],
        ));
        continue;
      }
      // 检查 entity 是否存在
      final entity = world.getEntity(entityId);
      if (entity == null) {
        diagnostics.add(ClosureDiagnostic(
          type: ClosureIssueType.INVALID_REF,
          severity: ClosureSeverity.ERROR,
          messageEn: 'Port $portId references non-existent entity $entityId',
          messageZh: '端口 $portId 引用了不存在的实体 $entityId',
          affectedPorts: [portId],
          affectedEntities: [entityId],
        ));
      }
    }
  }

  void _checkOrphanPorts(
    EcsWorld world,
    TopologyResource topology,
    List<ClosureDiagnostic> diagnostics,
  ) {
    for (final (entityId, _) in world.query1<PortComponent>()) {
      final entity = world.getEntity(entityId);
      if (entity == null) continue;
      for (final port in entity.getAll<PortComponent>()) {
        final portId = '$entityId/${port.key}';
        final connected = topology.portAdjacency[portId];
        if (connected == null || connected.isEmpty) {
          diagnostics.add(ClosureDiagnostic(
            type: ClosureIssueType.ORPHAN_PORT,
            severity: ClosureSeverity.WARNING,
            messageEn: 'Port $portId is not connected to any other port',
            messageZh: '端口 $portId 未连接到任何其他端口',
            affectedPorts: [portId],
            affectedEntities: [entityId],
          ));
        }
      }
    }
  }

  void _checkComponents(
    TopologyResource topology,
    List<ClosureDiagnostic> diagnostics,
  ) {
    if (topology.entityAdjacency.isEmpty) return;
    final visited = <int>{};
    final components = <Set<int>>[];

    for (final entityId in topology.entityAdjacency.keys) {
      if (visited.contains(entityId)) continue;
      final component = <int>{};
      _dfs(entityId, topology.entityAdjacency, visited, component);
      components.add(component);
    }

    if (components.length > 1) {
      final allPorts = <String>[];
      for (final comp in components) {
        for (final entry in topology.portToEntity.entries) {
          if (comp.contains(entry.value)) allPorts.add(entry.key);
        }
      }
      diagnostics.add(ClosureDiagnostic(
        type: ClosureIssueType.DISCONNECTED_COMPONENT,
        severity: ClosureSeverity.WARNING,
        messageEn: 'Circuit has ${components.length} disconnected components',
        messageZh: '电路有 ${components.length} 个不连通的分量',
        affectedPorts: allPorts,
        affectedEntities: components.expand((c) => c).toList(),
      ));
    }
  }

  void _dfs(int node, Map<int, Set<int>> adj, Set<int> visited, Set<int> component) {
    visited.add(node);
    component.add(node);
    for (final neighbor in adj[node] ?? const {}) {
      if (!visited.contains(neighbor)) {
        _dfs(neighbor, adj, visited, component);
      }
    }
  }

  void _checkComponentStates(
    EcsWorld world,
    List<ClosureDiagnostic> diagnostics,
  ) {
    for (final (entityId, _) in world.query1<SwitchComponent>()) {
      final entity = world.getEntity(entityId);
      final sw = entity?.get<SwitchComponent>();
      if (sw != null && sw.isOpen) {
        diagnostics.add(ClosureDiagnostic(
          type: ClosureIssueType.SWITCH_OPEN,
          severity: ClosureSeverity.INFO,
          messageEn: 'Switch $entityId is open (component state, not a wiring error)',
          messageZh: '开关 $entityId 处于断开状态（元件状态，非连接错误）',
          affectedEntities: [entityId],
        ));
      }
    }

    for (final (entityId, _) in world.query1<BurnoutComponent>()) {
      final entity = world.getEntity(entityId);
      final burn = entity?.get<BurnoutComponent>();
      if (burn != null && burn.destroyed) {
        diagnostics.add(ClosureDiagnostic(
          type: ClosureIssueType.COMPONENT_BURNT,
          severity: ClosureSeverity.INFO,
          messageEn: 'Component $entityId is burnt (component state, not a wiring error)',
          messageZh: '元件 $entityId 已烧毁（元件状态，非连接错误）',
          affectedEntities: [entityId],
        ));
      }
    }
  }
}
