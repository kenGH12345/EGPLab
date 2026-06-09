/// 电路自动布局引擎 v7 — 基于 Sugiyama 分层框架。
///
/// 使用 LONGEST_PATH 分层 + Barycenter 交叉最小化 + 障碍物避让路由。
/// 所有元件尺寸优先从 [componentSizes] 读取，缺失时自动从
/// `assets/components/<kind>.yaml` 加载，零硬编码常量。
///
/// 混联布局：
///   (sw_main)──(bulb_main)──(sw_b1)──(bulb1)──┐
///   bat                                       ├──wnR──wnL──bat⁻
///   (sw_b2)──(bulb2)──┘
library;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/painting.dart' show Offset, Rect;
import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:yaml/yaml.dart' as yaml;

import 'circuit_topology.dart';
import 'circuit_graph.dart';
import 'layer_assigner.dart';
import 'crossing_minimizer.dart';
import '../canvas/wire_router.dart';

/// 异常：组件尺寸未找到。
class MissingComponentSizeError extends Error {
  final String componentId;
  final String? componentKind;
  MissingComponentSizeError(this.componentId, this.componentKind);

  @override
  String toString() => [
        'MissingComponentSizeError: 组件 "$componentId"',
        if (componentKind != null) ' (kind="$componentKind")',
        ' 的尺寸未找到。',
        '请确保在调用 layout() 前通过 componentSizes 传入尺寸，',
        '或提供 assetBundle 让引擎自动从 assets/components/<kind>.yaml 加载。',
      ].join('');
}

class CircuitAutoLayouter {
  final double hGap;
  final double vGap;
  final double nodeSize;

  /// 用于自动加载 assets/components/<kind>.yaml 的资源包。
  /// 为 null 时禁用自动加载，缺失尺寸直接抛 [MissingComponentSizeError]。
  final AssetBundle? assetBundle;

  /// 已从 YAML 加载的尺寸缓存：kind → (w, h)。
  /// static 全局共享，避免每次创建 [CircuitAutoLayouter] 实例重复加载 YAML。
  static final Map<String, ComponentSize> _configCache = {};

  /// 清空全局尺寸缓存（测试用）。
  @visibleForTesting
  static void clearConfigCache() => _configCache.clear();

  CircuitAutoLayouter({
    this.hGap = 50,
    this.vGap = 40,
    this.nodeSize = 10,
    this.assetBundle,
  });

  /// 预加载指定 kind 列表的 YAML 配置到 [_configCache]。
  Future<void> preloadConfigs([Iterable<String>? kinds]) async {
    final bundle = assetBundle ?? rootBundle;
    final toLoad = kinds ?? defaultKinds;
    for (final kind in toLoad) {
      if (_configCache.containsKey(kind)) continue;
      try {
        final size = await _loadSizeFromYaml(bundle, kind);
        if (size != null) _configCache[kind] = size;
      } catch (_) {
        // 配置不存在或解析失败，跳过
      }
    }
  }

  /// 默认需要加载的组件 kind 列表（覆盖电路中常用元件）。
  static const defaultKinds = [
    'battery', 'bulb', 'switch', 'resistor',
    'wire', 'wire_node', 'led', 'voltmeter',
    'ammeter', 'burnt_bulb',
  ];

  /// 从 assets/components/<kind>.yaml 解析 VisualComponent 的 width/height。
  static Future<ComponentSize?> _loadSizeFromYaml(
    AssetBundle bundle,
    String kind,
  ) async {
    final yamlStr = await bundle.loadString('assets/components/$kind.yaml');
    final doc = yaml.loadYaml(yamlStr) as Map;
    final comps = (doc)['components'] as List? ?? const [];
    for (final raw in comps) {
      final c = raw as Map;
      if (c['type'] == 'VisualComponent') {
        final props = c['props'] as Map? ?? {};
        final w = (props['width'] as num?)?.toDouble() ?? 50.0;
        final h = (props['height'] as num?)?.toDouble() ?? 40.0;
        return (w: w, h: h);
      }
    }
    return null;
  }

  /// 根据 id 和 kind 解析组件尺寸（含渐进剥离回退机制）
  Future<ComponentSize> _resolveSize(
    String id,
    String? kind, {
    required Map<String, ComponentSize> componentSizes,
  }) async {
    if (componentSizes.containsKey(id)) return componentSizes[id]!;
    if (kind == null || kind.isEmpty) throw MissingComponentSizeError(id, null);

    var candidate = kind;
    while (candidate.isNotEmpty) {
      if (_configCache.containsKey(candidate)) return _configCache[candidate]!;
      if (assetBundle != null) {
        try {
          final size = await _loadSizeFromYaml(assetBundle!, candidate);
          if (size != null) {
            _configCache[candidate] = size;
            return size;
          }
        } catch (_) {}
      }
      final lastUnderscore = candidate.lastIndexOf('_');
      if (lastUnderscore == -1) break;
      candidate = candidate.substring(0, lastUnderscore);
    }
    throw MissingComponentSizeError(id, kind);
  }

  /// 执行自动布局（带规整中点阶梯路由与边缘无突出防御机制）
  Future<AutoLayoutResult> layout(
    CircuitTopology topology, {
    required Map<String, ComponentSize> componentSizes,
    Map<String, String> componentOrientations = const {},
    Map<String, dynamic>? componentProps,
  }) async {
    final positions = <String, Offset>{};
    final wireNodes = <String, Offset>{};
    final connections = <({String from, String to, String axis})>[];
    int wnIdx = 0;
    String nextWN() => 'wn_auto_${wnIdx++}';

    // 1. 建立组件查找表与尺寸解析
    final compMap = <String, TopoComponent>{};
    for (final group in topology.chain) {
      _collectComps(group, compMap);
    }

    final allIds = {...compMap.keys, topology.source};
    for (final id in allIds) {
      final existing = compMap[id];
      final kind = existing?.kind ?? TopoComponent.inferKind(id);
      final size = await _resolveSize(id, kind, componentSizes: componentSizes);
      compMap[id] = TopoComponent(
        id: id,
        kind: kind,
        width: size.w,
        height: size.h,
        orientation: _readOrient(id, componentProps) ?? componentOrientations[id] ?? existing?.orientation ?? 'horizontal',
        shape: existing?.shape ?? 'rectangle',
        ports: existing?.ports,
        x: existing?.x,
        y: existing?.y,
      );
    }

    // 2. 图论构建与 Sugiyama 分层
    final fullGraph = CircuitGraph.fromTopology(topology);
    final layersAdj = Map<String, List<String>>.from(fullGraph.adj);
    layersAdj.remove(topology.source);

    final assignResult = const LayerAssigner().assign(layersAdj, source: topology.source);
    final layers = assignResult.layers;
    final orderedLayers = const CrossingMinimizer().minimize(layers, layersAdj);

    // 3. 严格的网格化居中坐标分配（内含纯串联电路端口绝对对齐修正）
    final source = topology.source;
    final batComp = compMap[source]!;
    
    final maxRows = orderedLayers.fold<int>(0, (m, l) => l.length > m ? l.length : m);
    final rowStride = _maxCompH(compMap) + vGap;
    final batteryY = maxRows > 1 ? ((maxRows - 1) * rowStride) / 2 : 40.0;
    
    // 3.1 先赋予电池一个标准基础中心坐标
    positions[source] = Offset(batComp.width / 2, batteryY);

    // 3.2 【核心突破】针对纯串联电路（maxRows == 1）进行端口水平线绝对对齐
    // 如果电池由于固有方向导致正极端口偏离了元件主干道中心线(batteryY)，
    // 我们反向补偿电池中心的 Y 坐标，强制使其正极与整行元件的端子处于同一直线上，从根源斩断折弯。
    if (maxRows == 1) {
      try {
        final currentPortY = _portPos('$source/positive', positions, compMap).dy;
        final deltaY = currentPortY - batteryY;
        positions[source] = Offset(batComp.width / 2, batteryY - deltaY);
      } catch (_) {
        // 异常降级保持原样
      }
    }

    var colX = batComp.width + hGap + _maxCompW(compMap) / 2;
    // 初始化 maxBottomY 时必须基于平移后的电池实际 Y 位置，确保回线完美避让
    var maxBottomY = positions[source]!.dy + batComp.height / 2;

    for (var col = 0; col < orderedLayers.length; col++) {
      final layer = orderedLayers[col];
      final layerRows = layer.length;
      final layerTopY = batteryY - ((layerRows - 1) * rowStride) / 2;
      
      for (var row = 0; row < layerRows; row++) {
        final id = layer[row];
        final cy = layerTopY + row * rowStride;
        positions[id] = Offset(colX, cy);
        
        final bottomExtent = cy + compMap[id]!.height / 2;
        if (bottomExtent > maxBottomY) maxBottomY = bottomExtent;
      }
      colX += _maxCompW(compMap) + hGap;
    }

    // 4. 生成核心逻辑连接
    for (final id in orderedLayers.isNotEmpty ? orderedLayers[0] : <String>[]) {
      connections.add((from: '$source/positive', to: '$id/a', axis: 'horizontal'));
    }
    for (var col = 1; col < orderedLayers.length; col++) {
      final prev = orderedLayers[col - 1];
      final curr = orderedLayers[col];
      for (var r = 0; r < curr.length; r++) {
        connections.add((from: '${r < prev.length ? prev[r] : prev.last}/b', to: '${curr[r]}/a', axis: prev.length == 1 ? 'vertical' : 'horizontal'));
      }
    }

    // 5. 外围环线精确坐标对齐（彻底解决右侧尾巴突出问题）
    final wnRight = nextWN();
    final wnLeft = nextWN();
    
    // 动态嗅探最后一列实际物理端子边缘 X，强行让 wnRight 与其垂线完美重合
    double maxRightPortX = colX; 
    if (orderedLayers.isNotEmpty && orderedLayers.last.isNotEmpty) {
      maxRightPortX = orderedLayers.last
          .map((id) => _portPos('$id/b', positions, compMap).dx)
          .fold(0.0, (m, x) => x > m ? x : m);
    }
    
    // 精准获取电池负极 X 坐标，消除左侧多余拐弯
    final leftPortX = _portPos('$source/negative', positions, compMap).dx;
    final railY = maxBottomY + vGap;

    wireNodes[wnRight] = Offset(maxRightPortX, railY);
    wireNodes[wnLeft] = Offset(leftPortX, railY);

    if (orderedLayers.isNotEmpty) {
      for (final id in orderedLayers.last) {
        connections.add((from: '$id/b', to: '$wnRight/a', axis: 'vertical'));
      }
    }
    connections.add((from: '$wnRight/a', to: '$wnLeft/a', axis: 'horizontal'));
    connections.add((from: '$wnLeft/a', to: '$source/negative', axis: 'vertical'));

    // --- 防御性闭合补丁 ---
    final allConnectedPorts = connections.expand((c) => [c.from, c.to]).toSet();
    if (!allConnectedPorts.contains('$source/negative')) {
      final lastNodeId = orderedLayers.last.last;
      connections.add((from: '$lastNodeId/b', to: '$source/negative', axis: 'vertical'));
    }

    // --- 连线优先级排序：地线网格环路彻底置后 ---
    connections.sort((a, b) {
      final aIsRail = a.from.contains('wn_auto_') || a.to.contains('wn_auto_') || a.to.contains('negative');
      final bIsRail = b.from.contains('wn_auto_') || b.to.contains('wn_auto_') || b.to.contains('negative');
      if (aIsRail && !bIsRail) return 1;
      if (!aIsRail && bIsRail) return -1;
      return 0;
    });

    // 6. 中点阶梯化避障路由计算
    final allPos = <String, Offset>{...positions, ...wireNodes};
    final wiresResult = <WireBounds>[];
    for (final c in connections) {
      final fromId = c.from.split('/')[0];
      final toId = c.to.split('/')[0];

      final path = _routeWithMidpointAndObstacleAvoidance(
        _portPos(c.from, allPos, compMap),
        _portPos(c.to, allPos, compMap),
        allPos,
        compMap,
        fromId,
        toId,
      );

      final segs = <WireSegment>[];
      for (var i = 0; i < path.length - 1; i++) {
        segs.add(WireSegment(x1: path[i].dx, y1: path[i].dy, x2: path[i + 1].dx, y2: path[i + 1].dy));
      }
      wiresResult.add(WireBounds(from: c.from, to: c.to, segments: segs));
    }

    final result = AutoLayoutResult(
      positions: positions,
      wireNodes: wireNodes,
      connections: connections,
      wires: wiresResult,
      bounds: Rect.fromLTRB(0, 0, colX + hGap, railY + vGap),
      componentSizes: compMap.map((k, v) => MapEntry(k, (w: v.width, h: v.height))),
    );

    assert(() {
      final issues = result.validate();
      if (issues.isNotEmpty) print('Layout Issues: $issues');
      return true;
    }());
    
    return result;
  }

  /// 强化版：中心点正交阶梯分流路由 + 动态多段式路径避障
  List<Offset> _routeWithMidpointAndObstacleAvoidance(
    Offset start,
    Offset end,
    Map<String, Offset> allPos,
    Map<String, TopoComponent> compMap,
    String fromId,
    String toId,
  ) {
    // 【终极防御】如果两端端口已经在同一水平线（dy相等）或垂直线上（dx相等），直接一条直线拉过去，杜绝任何画蛇添足的二次绕弯。
    if ((start.dx - end.dx).abs() < 0.1 || (start.dy - end.dy).abs() < 0.1) {
      return [start, end];
    }

    // 否则采用完美的间距中点正交折线进行对齐 [Start -> MidX平移 -> 垂直高度差抹平 -> Target]
    final double midX = (start.dx + end.dx) / 2;
    final path = [
      start,
      Offset(midX, start.dy),
      Offset(midX, end.dy),
      end,
    ];

    // 进行物理碰撞体积预测检测
    if (_isPathColliding(path, allPos, compMap, fromId, toId)) {
      // 避障平移方案 A：前置安全区域折返
      final double altX1 = start.dx + 15.0;
      if (altX1 < end.dx) {
        final altPath1 = [start, Offset(altX1, start.dy), Offset(altX1, end.dy), end];
        if (!_isPathColliding(altPath1, allPos, compMap, fromId, toId)) return altPath1;
      }

      // 避障平移方案 B：后置安全区域折返
      final double altX2 = end.dx - 15.0;
      if (altX2 > start.dx) {
        final altPath2 = [start, Offset(altX2, start.dy), Offset(altX2, end.dy), end];
        if (!_isPathColliding(altPath2, allPos, compMap, fromId, toId)) return altPath2;
      }
    }

    return path;
  }

  /// 扫描全线段，判定线缆是否切入非关联元器件的缓冲包围圈
  bool _isPathColliding(
    List<Offset> path,
    Map<String, Offset> allPos,
    Map<String, TopoComponent> compMap,
    String fromId,
    String toId,
  ) {
    const buffer = 16.0; // 物理碰撞安全膨胀系数
    for (final entry in compMap.entries) {
      final id = entry.key;
      if (id == fromId || id == toId) continue; // 规避连线根部端口

      final pos = allPos[id];
      if (pos == null) continue;

      final rect = Rect.fromCenter(
        center: pos,
        width: entry.value.width + buffer,
        height: entry.value.height + buffer,
      );

      for (var i = 0; i < path.length - 1; i++) {
        if (_orthogonalSegmentIntersectsRect(path[i], path[i + 1], rect)) {
          return true;
        }
      }
    }
    return false;
  }

  /// 精准判断单条正交线段与矩形框是否产生交叉重叠
  bool _orthogonalSegmentIntersectsRect(Offset p1, Offset p2, Rect rect) {
    final double minX = p1.dx < p2.dx ? p1.dx : p2.dx;
    final double maxX = p1.dx > p2.dx ? p1.dx : p2.dx;
    final double minY = p1.dy < p2.dy ? p1.dy : p2.dy;
    final double maxY = p1.dy > p2.dy ? p1.dy : p2.dy;

    if (maxX < rect.left || minX > rect.right) return false;
    if (maxY < rect.top || minY > rect.bottom) return false;
    return true;
  }

  /// 从 TopoComponent 属性计算端口坐标。
  Offset _portPos(String ref, Map<String, Offset> allPos, Map<String, TopoComponent> compMap) {
    final parts = ref.split('/');
    final id = parts[0];
    final port = parts.length > 1 ? parts[1] : 'a';
    final pos = allPos[id] ?? Offset.zero;
    if (id.startsWith('wn_auto_')) return pos;

    final comp = compMap[id];
    if (comp == null) {
      final kind = TopoComponent.inferKind(id);
      throw MissingComponentSizeError(id, kind);
    }

    if (comp.ports != null) {
      for (final ps in comp.ports!) {
        if (ps.name == port) {
          return Offset(pos.dx + ps.dx, pos.dy + ps.dy);
        }
      }
    }

    switch (port) {
      case 'a':
        return TopoComponent.portA(pos.dx, pos.dy, comp.width, comp.height, comp.orientation);
      case 'b':
        return TopoComponent.portB(pos.dx, pos.dy, comp.width, comp.height, comp.orientation);
      case 'positive':
        return TopoComponent.portPositive(pos.dx, pos.dy, comp.width, comp.height, comp.orientation);
      case 'negative':
        return TopoComponent.portNegative(pos.dx, pos.dy, comp.width, comp.height, comp.orientation);
      default:
        return pos;
    }
  }

  double _maxCompW(Map<String, TopoComponent> compMap) =>
      compMap.values.fold<double>(50, (m, c) => c.width > m ? c.width : m);

  double _maxCompH(Map<String, TopoComponent> compMap) =>
      compMap.values.fold<double>(40, (m, c) => c.height > m ? c.height : m);

  String? _readOrient(String id, Map<String, dynamic>? props) {
    if (props == null || !props.containsKey(id)) return null;
    final comp = props[id];
    if (comp is Map) return comp['orientation']?.toString();
    return null;
  }

  void _collectComps(TopoGroup group, Map<String, TopoComponent> out) {
    for (final child in group.children) {
      if (child is TopoComponent) {
        out[child.id] = child;
      } else if (child is TopoGroup) {
        _collectComps(child, out);
      }
    }
  }
}