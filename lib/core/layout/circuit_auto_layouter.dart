/// 电路自动布局引擎 v6 — 基于 Sugiyama 分层框架。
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
  ///
  /// 如果 [kinds] 为 null，则加载 [defaultKinds]。
  /// 调用后，layout() 可直接使用缓存尺寸，无需每次都读 YAML。
  Future<void> preloadConfigs([Iterable<String>? kinds]) async {
    final bundle = assetBundle ?? rootBundle;
    final toLoad = kinds ?? defaultKinds;
    for (final kind in toLoad) {
      if (_configCache.containsKey(kind)) continue;
      try {
        final size = await _loadSizeFromYaml(bundle, kind);
        if (size != null) _configCache[kind] = size;
      } catch (_) {
        // 配置不存在或解析失败，跳过（后续用到时会抛 MissingComponentSizeError）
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

  /// 根据 id 和 kind 解析组件尺寸：
  /// 1. 先查 [componentSizes]（调用方显式传入）
  /// 2. 渐进剥离回退：完整 kind → 逐段剥离 _后缀 → 每次尝试缓存 + assetBundle
  /// 3. 全部失败时抛 [MissingComponentSizeError]
  Future<ComponentSize> _resolveSize(
    String id,
    String? kind, {
    required Map<String, ComponentSize> componentSizes,
  }) async {
    // 1. 调用方显式传入
    if (componentSizes.containsKey(id)) return componentSizes[id]!;

    if (kind == null || kind.isEmpty) throw MissingComponentSizeError(id, null);

    // 2. 渐进剥离回退：iron_block_main → iron_block → iron
    var candidate = kind;
    while (candidate.isNotEmpty) {
      // 2a. 预加载缓存
      if (_configCache.containsKey(candidate)) return _configCache[candidate]!;
      // 2b. 即时加载 YAML（捕获文件缺失异常，允许渐进剥离继续）
      if (assetBundle != null) {
        try {
          final size = await _loadSizeFromYaml(assetBundle!, candidate);
          if (size != null) {
            _configCache[candidate] = size;
            return size;
          }
        } catch (_) {
          // asset 不存在或解析失败，继续剥离后缀尝试
        }
      }
      // 2c. 剥离最后一段 _xxx 后缀
      final lastUnderscore = candidate.lastIndexOf('_');
      if (lastUnderscore == -1) break;
      candidate = candidate.substring(0, lastUnderscore);
    }

    // 3. 全部失败
    throw MissingComponentSizeError(id, kind);
  }

  /// 执行自动布局。
  ///
  /// [componentSizes] 为必须：调用方必须从 YAML 配置读取所有元件尺寸并传入。
  /// 当 [assetBundle] 非 null 时，缺失的尺寸会自动从
  /// `assets/components/<kind>.yaml` 加载。
  Future<AutoLayoutResult> layout(
    CircuitTopology topology, {
    required Map<String, ComponentSize> componentSizes,
    @Deprecated('使用 spec 参数代替') Map<String, String> componentOrientations = const {},
    Map<String, dynamic>? componentProps,
  }) async {
    final positions = <String, Offset>{};
    final wireNodes = <String, Offset>{};
    final connections = <({String from, String to, String axis})>[];
    int wnIdx = 0;
    String nextWN() => 'wn_auto_${wnIdx++}';

    // 建立 id → TopoComponent 查找表（含 kind 信息）
    final compMap = <String, TopoComponent>{};
    for (final group in topology.chain) {
      _collectComps(group, compMap);
    }

    // ── 底层改造：所有元件尺寸从 YAML 配置读取，零硬编码 ──
    // 1. 收集所有需要解析尺寸的 id（chain 中的 + source）
    final allIds = {...compMap.keys, topology.source};
    for (final id in allIds) {
      final existing = compMap[id];
      final kind = existing?.kind ?? TopoComponent.inferKind(id);
      // 2. 按优先级解析尺寸：componentSizes → _configCache → assetBundle YAML
      final size = await _resolveSize(id, kind, componentSizes: componentSizes);
      // 3. 用解析出的尺寸重建/更新 TopoComponent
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
    // ────────────────────────────────────────────────────────────────────────

    // 1. 构建有向图（移除 source 避免被分层）
    final fullGraph = CircuitGraph.fromTopology(topology);
    final layersAdj = Map<String, List<String>>.from(fullGraph.adj);
    layersAdj.remove(topology.source);

    // 2. LONGEST_PATH 分层
    final assignResult = const LayerAssigner().assign(
      layersAdj,
      source: topology.source,
    );
    final layers = assignResult.layers;

    // 3. Barycenter 交叉最小化
    final orderedLayers = const CrossingMinimizer().minimize(layers, layersAdj);

    // 4. 按层放置元件
    final source = topology.source;
    // 调用方（ExperimentProvider）必须通过 componentSizes 传入 source 元件尺寸
    final batComp = compMap[source];
    if (batComp == null) {
      throw StateError(
        'CircuitAutoLayouter: source 元件 "$source" 的尺寸未提供。\n'
        '请在调用 layout() 时通过 componentSizes 传入 "$source" 的真实尺寸（从 YAML 配置读取）。',
      );
    }
    // 注入 source 到 compMap，确保 _portPos 和位置计算用同一套尺寸
    compMap.putIfAbsent(source, () => batComp);
    final nBranches = orderedLayers.fold<int>(0, (m, l) => l.length > m ? l.length : m);
    final totalH = nBranches > 1 ? (nBranches - 1) * (_maxCompH(compMap) + vGap) : 0.0;
    final topY = totalH / 2;
    // 所有坐标为中心点 (cx, cy)
    final batteryCx = batComp.width / 2;
    positions[source] = Offset(batteryCx, topY);

    var colX = batteryCx + batComp.width / 2 + hGap + _maxCompW(compMap) / 2;
    var maxBottomY = topY + batComp.height / 2;

    for (var col = 0; col < orderedLayers.length; col++) {
      final layer = orderedLayers[col];
      final n = layer.length;
      if (n == 0) continue;

      for (var row = 0; row < n; row++) {
        final id = layer[row];
        final comp = compMap[id]!;
        final cy = (n == 1)
            ? topY
            : (nBranches <= 1)
                ? topY
                : topY - (nBranches - 1) * (_maxCompH(compMap) + vGap) / 2 +
                    row * (_maxCompH(compMap) + vGap);

        positions[id] = Offset(colX, cy);
        if (cy + comp.height / 2 > maxBottomY) maxBottomY = cy + comp.height / 2;
      }
      colX += _maxCompW(compMap) + hGap;
    }

    // 防止负坐标
    final minCenterY = positions.values.fold(topY, (m, p) => p.dy < m ? p.dy : m);
    if (minCenterY < _maxCompH(compMap) / 2) {
      final shift = _maxCompH(compMap) / 2 - minCenterY + vGap;
      positions.updateAll((_, p) => Offset(p.dx, p.dy + shift));
      maxBottomY += shift;
    }

    // 5. 生成连接线
    // source → 第 0 层
    for (final id in orderedLayers.isNotEmpty ? orderedLayers[0] : <String>[]) {
      connections.add((from: '$source/positive', to: '$id/a', axis: 'horizontal'));
    }

    // 层间连接
    for (var col = 1; col < orderedLayers.length; col++) {
      final prev = orderedLayers[col - 1];
      final curr = orderedLayers[col];
      if (prev.length == 1 && curr.length == 1) {
        connections.add((from: '${prev[0]}/b', to: '${curr[0]}/a', axis: 'horizontal'));
      } else {
        for (var r = 0; r < curr.length; r++) {
          final fromId = r < prev.length ? prev[r] : prev.last;
          final axis = prev.length == 1 ? 'vertical' : 'horizontal';
          connections.add((from: '$fromId/b', to: '${curr[r]}/a', axis: axis));
        }
      }
    }

    // 6. 汇流排 — wnRight/wnLeft 中心对齐元件 b端口 x，点对点直连
    final wnBottomY = maxBottomY + vGap;
    final wnRight = nextWN();
    final wnRightCx = orderedLayers.isNotEmpty && orderedLayers.last.isNotEmpty
        ? positions[orderedLayers.last.last]!.dx + (compMap[orderedLayers.last.last]?.width ?? 64) / 2
        : batteryCx + batComp.width / 2;
    wireNodes[wnRight] = Offset(wnRightCx, wnBottomY + nodeSize / 2);

    final wnLeft = nextWN();
    final wnLeftCx = batteryCx + batComp.width / 2;
    wireNodes[wnLeft] = Offset(wnLeftCx, wnBottomY + nodeSize / 2);

    if (orderedLayers.isNotEmpty) {
      final lastLayer = orderedLayers.last;
      if (lastLayer.length > 1) {
        // 并联汇流：只让最下面的元件(bottom)连 wnRight，上面的元件先下到 bottom 的 b端口
        // 避免多条竖线在同一 x 上重叠
        final bottomId = lastLayer.last;
        for (var i = 0; i < lastLayer.length - 1; i++) {
          connections.add((from: '${lastLayer[i]}/b', to: '$bottomId/b', axis: 'vertical'));
        }
        connections.add((from: '$bottomId/b', to: '$wnRight/a', axis: 'vertical'));
      } else {
        for (final id in lastLayer) {
          connections.add((from: '$id/b', to: '$wnRight/a', axis: 'vertical'));
        }
      }
    }
    connections.add((from: '$wnRight/a', to: '$wnLeft/a', axis: 'horizontal'));
    connections.add((from: '$wnLeft/a', to: '$source/negative', axis: 'vertical'));

    final bounds = Rect.fromLTRB(
      0,
      topY - _maxCompH(compMap) / 2 - vGap,
      wnRightCx + _maxCompW(compMap) / 2 + hGap / 2,
      wnBottomY + nodeSize + vGap,
    );

    // 7. 线段分解（简单正交路由）
    final allPos = <String, Offset>{...positions, ...wireNodes};

    final wiresResult = <WireBounds>[];
    for (final c in connections) {
      final p1 = _portPos(c.from, allPos, compMap);
      final p2 = _portPos(c.to, allPos, compMap);
      final path = _routeWire(p1, p2);
      final segs = <WireSegment>[];
      for (var i = 0; i < path.length - 1; i++) {
        segs.add(WireSegment(
          x1: path[i].dx, y1: path[i].dy,
          x2: path[i + 1].dx, y2: path[i + 1].dy,
        ));
      }
      wiresResult.add(WireBounds(from: c.from, to: c.to, segments: segs));
    }

    final result = AutoLayoutResult(
      positions: positions,
      wireNodes: wireNodes,
      connections: connections,
      wires: wiresResult,
      bounds: bounds,
      componentSizes: compMap.map((k, v) => MapEntry(k, (w: v.width, h: v.height))),
    );

    // debug 模式：验证 5 原则（无重叠 + 无悬空端口）
    assert(() {
      final issues = result.validate();
      if (issues.isNotEmpty) {
        throw StateError(
          '布局原则违规（${issues.length} 项）：\n${issues.join('\n')}',
        );
      }
      return true;
    }());
    
    return result;
  }

  /// L 形正交路由，起点在上方时优先右拐避免垂直线段穿过源元件。
  List<Offset> _routeWire(Offset start, Offset end) {
    if (start.dx == end.dx || start.dy == end.dy) return [start, end];
    // start 在 end 上方（如竖放电池正极→元件）→ 先右后下
    if (start.dy < end.dy) return [start, Offset(end.dx, start.dy), end];
    return WireRouter.orthogonalL(start, end);
  }

  /// 从 TopoComponent 属性计算端口坐标。
  Offset _portPos(String ref, Map<String, Offset> allPos, Map<String, TopoComponent> compMap) {
    final parts = ref.split('/');
    final id = parts[0];
    final port = parts.length > 1 ? parts[1] : 'a';
    final pos = allPos[id] ?? Offset.zero;
    final isWN = id.startsWith('wn_auto_');

    // pos 已是中心坐标，直接返回
    if (isWN) return pos;

    final comp = compMap[id];
    if (comp == null) {
      final kind = TopoComponent.inferKind(id);
      throw MissingComponentSizeError(id, kind);
    }

    // 优先使用 ports 定义
    if (comp.ports != null) {
      for (final ps in comp.ports!) {
        if (ps.name == port) {
          return Offset(pos.dx + ps.dx, pos.dy + ps.dy);
        }
      }
    }

    // pos = 中心坐标，直接调用 TopoComponent.portXxx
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

  /// 从 componentProps 读取指定 id 的 orientation 配置。
  /// componentProps 来自 AssemblySpec.components[i].props。
  String? _readOrient(String id, Map<String, dynamic>? props) {
    if (props == null || !props.containsKey(id)) return null;
    final comp = props[id];
    if (comp is Map) return comp['orientation']?.toString();
    return null;
  }

  double _maxCompH(Map<String, TopoComponent> compMap) =>
      compMap.values.fold<double>(40, (m, c) => c.height > m ? c.height : m);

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
