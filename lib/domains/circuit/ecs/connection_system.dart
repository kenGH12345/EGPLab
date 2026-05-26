import '../../../core/ecs/ecs_system.dart';
import '../../../core/ecs/ecs_world.dart';
import 'circuit_ecs_components.dart';

/// 连接线渲染资源 —— 由 [ConnectionSystem] 写入，UI 层 _ConnectionPainter 消费。
///
/// 每条线段记录起止两端在世界坐标系中的位置（像素）。
/// 端口位置 = 实体 [PositionComponent] + 端口偏移；
/// 当前端口偏移未声明时退化到组件几何中心。
class ConnectionLinesResource {
  final List<({double x1, double y1, double x2, double y2})> lines;

  const ConnectionLinesResource({required this.lines});

  factory ConnectionLinesResource.empty() =>
      const ConnectionLinesResource(lines: []);
}

/// ECS resource that stores the node count for MNA matrix sizing.
class NodeCountResource {
  /// Number of independent nodes (excluding ground).
  final int count;

  const NodeCountResource({required this.count});
}

/// ECS resource that stores port-to-node mappings.
class PortNodeMapResource {
  /// portId string (e.g., "entityId/positive") -> node index.
  final Map<String, int> portToNode;

  /// Active node IDs (excluding ground).
  final List<String> activeNodes;

  /// Ground node ID.
  final String groundNode;

  const PortNodeMapResource({
    required this.portToNode,
    required this.activeNodes,
    required this.groundNode,
  });
}

/// Connection management system —— handles entity connections and builds port-to-node mapping.
///
/// This replaces `DomainGraph.populateEquipotentials()`.
/// Uses Union-Find to merge ports that are connected by wire.
///
/// Each tick:
/// 1. Collect all PortComponent from entities.
/// 2. Read ConnectionComponent (or external connection data) to establish connections.
/// 3. Run Union-Find to group ports into equipotential sets.
/// 4. Identify ground node (first battery negative port).
/// 5. Write NodeCountResource and PortNodeMapResource to world.
class ConnectionSystem extends EcsSystem {
  /// External connection declarations — populated before tick.
  /// Maps: portId ("entityId/portKey") -> connected portId set.
  final Map<String, Set<String>> connections = {};

  /// Equipotential representative for each port id.
  /// Computed during update.
  Map<String, String> equipotentials = {};

  @override
  SystemStage get stage => SystemStage.simulation;

  @override
  void update(EcsWorld world, {double dt = 0.0}) {
    // 1. Collect all port IDs
    final allPorts = <String>[];
    final entityPorts = <int, List<String>>{};

    for (final (id, _) in world.query1<PortComponent>()) {
      final entity = world.getEntity(id);
      if (entity == null) continue;
      final ports = entity.getAll<PortComponent>();
      if (ports.isEmpty) continue;

      entityPorts[id] = [];
      for (final port in ports) {
        final portId = '$id/${port.key}';
        allPorts.add(portId);
        entityPorts[id]!.add(portId);
      }
    }

    // 2. Union-Find initialization
    final uf = _UnionFind(allPorts);

    // 3. Merge ports connected by wires (external connections)
    for (final entry in connections.entries) {
      final from = entry.key;
      for (final to in entry.value) {
        uf.union(from, to);
      }
    }

    // 4. Build equipotential map
    equipotentials = {};
    for (final portId in allPorts) {
      equipotentials[portId] = uf.find(portId);
    }

    // 5. Build node sets (group by equipotential representative)
    final nodeSets = <String, Set<String>>{};
    for (final entry in equipotentials.entries) {
      nodeSets.putIfAbsent(entry.value, () => <String>{});
      nodeSets[entry.value]!.add(entry.key);
    }

    // 6. Identify ground node — first battery negative port
    String groundNodeId;
    String? batteryNegPort;
    for (final (id, _) in world.query1<VoltageSourceComponent>()) {
      final entity = world.getEntity(id);
      if (entity == null) continue;
      final ports = entity.getAll<PortComponent>();
      // Battery negative is typically the second port
      if (ports.length >= 2) {
        final portId = '$id/${ports[1].key}';
        batteryNegPort = equipotentials[portId] ?? portId;
        break;
      }
    }
    groundNodeId =
        batteryNegPort ??
        (nodeSets.isNotEmpty ? nodeSets.keys.first : '__no_node__');

    // 7. Build active node list and port-to-node mapping
    final activeNodes = nodeSets.keys.where((n) => n != groundNodeId).toList();
    final portToNode = <String, int>{};

    for (var i = 0; i < activeNodes.length; i++) {
      final nodeId = activeNodes[i];
      for (final port in nodeSets[nodeId]!) {
        portToNode[port] = i;
      }
    }

    // 8. Write resources
    if (world is EcsResource) {
      final resWorld = world;
      resWorld.setResource(NodeCountResource(count: activeNodes.length));
      resWorld.setResource(
        PortNodeMapResource(
          portToNode: portToNode,
          activeNodes: activeNodes,
          groundNode: groundNodeId,
        ),
      );

      // 9. 计算连接线坐标（供 UI 层 _ConnectionPainter 直接消费）。
      resWorld.setResource(_buildConnectionLines(world));
    }
  }

  /// 根据 [connections] 生成可渲染的线段列表。
  /// 每条 (from, to) 连接 → 一条线段，端口位置退化到组件几何中心。
  ConnectionLinesResource _buildConnectionLines(EcsWorld world) {
    final lines = <({double x1, double y1, double x2, double y2})>[];
    final visited = <String>{};

    for (final entry in connections.entries) {
      final from = entry.key;
      for (final to in entry.value) {
        // 双向 connections 去重：保证一对端口只画一条线。
        final pairKey = (from.compareTo(to) < 0) ? '$from|$to' : '$to|$from';
        if (!visited.add(pairKey)) continue;

        final pFrom = _portWorldPosition(world, from);
        final pTo = _portWorldPosition(world, to);
        if (pFrom == null || pTo == null) continue;
        lines.add((x1: pFrom.$1, y1: pFrom.$2, x2: pTo.$1, y2: pTo.$2));
      }
    }
    return ConnectionLinesResource(lines: lines);
  }

  /// 解析 portId 为世界坐标 (x, y)。返回 null 表示端口找不到对应实体。
  ///
  /// K-1 端口几何偏移规则（architecture §13.2 / DEC-2026-05-K-1）：
  /// 端口坐标 = 实体几何中心 + 端口侧偏移向量。
  /// 第一端口（positive / a / anode）位于元件**左侧**（-X），
  /// 第二端口（negative / b / cathode）位于元件**右侧**（+X）。
  /// 这样并联拓扑下两条连线视觉上清晰分离，不再重叠。
  (double, double)? _portWorldPosition(EcsWorld world, String portId) {
    final slashIdx = portId.indexOf('/');
    if (slashIdx <= 0) return null;
    final entityId = int.tryParse(portId.substring(0, slashIdx));
    if (entityId == null) return null;

    final entity = world.getEntity(entityId);
    if (entity == null) return null;
    final pos = entity.get<PositionComponent>();
    if (pos == null) return null;

    final visual = entity.get<VisualComponent>();
    final w = visual?.width ?? 64;
    final h = visual?.height ?? 64;
    final cx = pos.x + w / 2;
    final cy = pos.y + h / 2;

    final portKey = portId.substring(slashIdx + 1);
    final (dx, dy) = _portOffsetFromKey(portKey, w, h);
    return (cx + dx, cy + dy);
  }

  /// 端口键 -> 相对元件中心的偏移向量。
  ///
  /// 语义约定：portKey 是 yaml 元件 ports[].key 字段的字符串值。
  /// - positive / a / anode → 左侧端口（-X 偏移到元件左缘）
  /// - negative / b / cathode → 右侧端口（+X 偏移到元件右缘）
  /// - 未知键 → 退化为中心（0,0），保持向后兼容
  ///
  /// 偏移量取元件视觉宽度的 40%（不到边缘 50% 留出视觉余量），
  /// 这样连线终点落在元件外接矩形内部偏边的位置，视觉上仍像"接到元件上"。
  (double, double) _portOffsetFromKey(String key, double width, double height) {
    const leftKeys = {'positive', 'a', 'anode'};
    const rightKeys = {'negative', 'b', 'cathode'};
    final ratio = 0.4;
    if (leftKeys.contains(key)) return (-width * ratio, 0.0);
    if (rightKeys.contains(key)) return (width * ratio, 0.0);
    return (0.0, 0.0);
  }

  /// Load external connection declarations (from AssemblySpec).
  void setConnections(List<(String from, String to)> connList) {
    connections.clear();
    for (final (from, to) in connList) {
      connections.putIfAbsent(from, () => <String>{});
      connections.putIfAbsent(to, () => <String>{});
      connections[from]!.add(to);
      connections[to]!.add(from);
    }
  }
}

/// Simple Union-Find implementation for equipotential grouping.
class _UnionFind {
  final Map<String, String> _parent = {};

  _UnionFind(Iterable<String> elements) {
    for (final e in elements) {
      _parent[e] = e;
    }
  }

  String find(String x) {
    if (_parent[x] != x) {
      _parent[x] = find(_parent[x]!);
    }
    return _parent[x]!;
  }

  void union(String a, String b) {
    final ra = find(a);
    final rb = find(b);
    if (ra != rb) {
      _parent[rb] = ra;
    }
  }
}
