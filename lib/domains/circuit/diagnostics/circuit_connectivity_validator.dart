import '../../../core/contracts/diagnostics.dart';
import '../../../core/contracts/domain.dart';
import '../../../core/ecs/ecs_index.dart';
import '../../../core/topology/connectivity_checker.dart';
import '../ecs/circuit_ecs_components.dart';

/// Circuit-domain pre-solve validator.
///
/// Contains NO algorithm: it only translates circuit semantics into the
/// abstract graph consumed by [ConnectivityChecker], then maps the generic
/// result back into circuit diagnostic text. Future hydraulic/magnetic
/// validators follow the same shape.
class CircuitConnectivityValidator implements IDomainPreflight {
  const CircuitConnectivityValidator();

  @override
  List<DiagnosticReport> preflight(
    EcsWorld world,
    List<(String from, String to)> connections,
  ) {
    final allNodes = <String>[];
    final bridgeEdges = <(String, String)>[];
    final sourceSelfBridges = <String, (String, String)>{};
    final seen = <int>{};

    for (final (id, _) in world.query1<PortComponent>()) {
      if (!seen.add(id)) continue;
      final entity = world.getEntity(id);
      if (entity == null) continue;
      final ports = entity.getAll<PortComponent>();
      if (ports.isEmpty) continue;

      final nodeIds = [for (final p in ports) '$id/${p.key}'];
      allNodes.addAll(nodeIds);

      if (entity.get<VoltageSourceComponent>() != null) {
        // Source: positive/negative pair feeds the engine's self-bridge slot;
        // never added as a bridge edge (else it would always read as closed).
        final pos = _terminal(id, ports, 'positive', 0);
        final neg = _terminal(id, ports, 'negative', 1);
        if (pos != null && neg != null) {
          sourceSelfBridges['$id'] = (pos, neg);
        }
      } else if (nodeIds.length >= 2) {
        // Internal conduction; switches bridge regardless of isOpen so that
        // "open the switch, watch the bulb go dark" stays runnable.
        for (var i = 0; i < nodeIds.length - 1; i++) {
          bridgeEdges.add((nodeIds[i], nodeIds[i + 1]));
        }
      }
    }

    // wire_node 实体单端口，从 allNodes 剔除避免 ConnectivityChecker 误报
    final nonWireNodes = allNodes.where((n) {
      final eid = int.tryParse(n.split('/').first);
      return eid == null || !_isWireNode(world, eid);
    }).toList();

    final result = ConnectivityChecker.check(
      allNodes: nonWireNodes,
      wireEdges: connections,
      bridgeEdges: bridgeEdges,
      sourceSelfBridges: sourceSelfBridges,
    );

    final reports = <DiagnosticReport>[];
    final openSourceEntities = <int>{};
    for (final sourceId in result.openSourceIds) {
      final eid = int.tryParse(sourceId.split('/').first);
      if (eid != null) openSourceEntities.add(eid);
      reports.add(DiagnosticReport(
        code: DiagnosticCode.openLoop,
        severity: Severity.warning,
        messageEn: 'Circuit is not a closed loop',
        messageZh: '电路未接成闭合回路',
        referencedEntityIds: eid != null ? [eid] : const [],
      ));
    }

    // Dangling terminals, deduped per entity. Skip entities already flagged as
    // openLoop sources (their unwired terminals are subsumed by the loop fault).
    final danglingEntities = <int>{};
    for (final node in result.danglingNodeIds) {
      final eid = int.tryParse(node.split('/').first);
      if (eid != null && !openSourceEntities.contains(eid)) {
        danglingEntities.add(eid);
      }
    }
    for (final eid in danglingEntities) {
      reports.add(DiagnosticReport(
        code: DiagnosticCode.danglingTerminal,
        severity: Severity.warning,
        messageEn: 'Terminal left unwired',
        messageZh: '端子悬空，未接线',
        referencedEntityIds: [eid],
      ));
    }

    // --- 闭合性检查：孤立端口 + 连通分量 + 元件状态 ---
    _appendClosureDiagnostics(world, connections, allNodes, reports);
    // ----------------------------------------------------

    return reports;
  }

  /// 孤立端口、多连通分量、开关/烧毁状态检测。
  ///
  /// 关键区分：开关断开、元件烧毁是"元件内部状态"，不是"链路连接缺失"。
  /// 因此它们标记为 INFO 而非 WARNING/ERROR。
  void _appendClosureDiagnostics(
    EcsWorld world,
    List<(String from, String to)> connections,
    List<String> allNodes,
    List<DiagnosticReport> reports,
  ) {
    // 1. 孤立端口：port 未出现在任何连接的 from 或 to 中
    // 1. 孤立端口：port 未出现在任何连接的 from 或 to 中
    // wire_node 实体单端口，由 layout 层保证连接，豁免孤立检查
    final wiredNodes = <String>{};
    for (final (from, to) in connections) {
      wiredNodes.add(from);
      wiredNodes.add(to);
    }
    for (final node in allNodes) {
      if (!wiredNodes.contains(node)) {
        final eid = int.tryParse(node.split('/').first);
        if (eid != null && _isWireNode(world, eid)) continue;
        reports.add(DiagnosticReport(
          code: DiagnosticCode.danglingTerminal,
          severity: Severity.warning,
          messageEn: 'Port $node is not connected to any other port',
          messageZh: '端口 $node 未连接到任何其他端口',
          referencedEntityIds: eid != null ? [eid] : const [],
        ));
      }
    }

    // 2. 元件状态：开关断开 / 元件烧毁（INFO 级别，非连接错误）
    for (final (entityId, _) in world.query1<SwitchComponent>()) {
      final entity = world.getEntity(entityId);
      final sw = entity?.get<SwitchComponent>();
      if (sw != null && sw.isOpen) {
        reports.add(DiagnosticReport(
          code: DiagnosticCode.openLoop,
          severity: Severity.info,
          messageEn: 'Switch $entityId is open (component state, not a wiring error)',
          messageZh: '开关 $entityId 处于断开状态（元件状态，非连接错误）',
          referencedEntityIds: [entityId],
        ));
      }
    }
    for (final (entityId, _) in world.query1<BurnoutComponent>()) {
      final entity = world.getEntity(entityId);
      final burn = entity?.get<BurnoutComponent>();
      if (burn != null && burn.destroyed) {
        reports.add(DiagnosticReport(
          code: DiagnosticCode.openLoop,
          severity: Severity.info,
          messageEn: 'Component $entityId is burnt (component state, not a wiring error)',
          messageZh: '元件 $entityId 已烧毁（元件状态，非连接错误）',
          referencedEntityIds: [entityId],
        ));
      }
    }
  }

  String? _terminal(
    int id,
    List<PortComponent> ports,
    String preferredKey,
    int fallbackIndex,
  ) {
    for (final p in ports) {
      if (p.key == preferredKey) return '$id/${p.key}';
    }
    if (ports.length > fallbackIndex) {
      return '$id/${ports[fallbackIndex].key}';
    }
    return null;
  }

  /// wire_node 实体仅有一个 PortComponent(key: "a")，不应被孤立端口检查误报。
  bool _isWireNode(EcsWorld world, int entityId) {
    final entity = world.getEntity(entityId);
    if (entity == null) return false;
    return entity.getAll<PortComponent>().length <= 1;
  }
}
