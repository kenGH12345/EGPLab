/// 电路拓扑描述 —— 纯串并联结构，无坐标。
///
/// LLM 只需输出拓扑，引擎负责排版。
///
/// 示例（混联电路）：
/// ```dart
/// CircuitTopology(
///   source: 'battery',
///   chain: [
///     TopoGroup.series([TopoComponent(id: 'sw_main'), TopoComponent(id: 'bulb_main')]),
///     TopoGroup.parallel([
///       [TopoComponent(id: 'sw_b1'), TopoComponent(id: 'bulb1')],
///       [TopoComponent(id: 'sw_b2'), TopoComponent(id: 'bulb2')],
///     ]),
///   ],
/// );
/// ```
library;

import 'package:flutter/painting.dart' show Offset, Rect;

/// 组件尺寸解析结果。
typedef ComponentSize = ({double w, double h});

/// 拓扑节点 —— 元件或子组。
sealed class TopoNode {
  const TopoNode();
}

/// 端口规格：相对元件左上角的偏移。
class PortSpec {
  final String name;   // "a" | "b" | "positive" | "negative" | ...
  final double dx;     // 相对元件左上角的 x 偏移
  final double dy;     // 相对元件左上角的 y 偏移

  const PortSpec({required this.name, required this.dx, required this.dy});
}

/// 单个元件引用。
///
/// 🔒 属性完整性: [id]/[width]/[height] 必需；[x]/[y] null = 引擎计算；[ports] null = 自动推断。
class TopoComponent extends TopoNode {
  final String id;
  final double width;
  final double height;
  final double? x;
  final double? y;
  final String shape;
  final String orientation; // 'horizontal' | 'vertical'
  final List<PortSpec>? ports;
  /// 组件种类，对应 assets/components/<kind>.yaml。
  /// 为 null 时尝试从 id 推断（id 去掉数字后缀）。
  final String? kind;

  TopoComponent({
    required this.id,
    this.width = 50,
    this.height = 40,
    this.x,
    this.y,
    this.shape = 'rectangle',
    this.orientation = 'horizontal',
    this.ports,
    this.kind,
  });

  /// 从 JSON 构造（向后兼容字符串格式）。
  factory TopoComponent.fromJson(dynamic json) {
    if (json is String) return TopoComponent(id: json);
    final map = json as Map<String, dynamic>;
    return TopoComponent(
      id: map['id'] as String,
      width: (map['w'] as num?)?.toDouble() ?? 50,
      height: (map['h'] as num?)?.toDouble() ?? 40,
      x: (map['x'] as num?)?.toDouble(),
      y: (map['y'] as num?)?.toDouble(),
      shape: map['shape'] as String? ?? 'rectangle',
      orientation: map['orientation'] as String? ?? 'horizontal',
      ports: (map['ports'] as List?)
          ?.map((p) => PortSpec(
                name: (p as Map<String, dynamic>)['name'] as String,
                dx: ((p)['dx'] as num).toDouble(),
                dy: ((p)['dy'] as num).toDouble(),
              ))
          .toList(),
      kind: map['kind'] as String? ?? inferKind(map['id'] as String),
    );
  }

  /// 从 id 推断 kind（匹配字母+下划线最长前缀，直到遇到数字）。
  /// 不保证与 YAML 文件名精确匹配——由 _resolveSize() 做渐进剥离容错。
  static String inferKind(String id) {
    final match = RegExp(r'^[a-zA-Z_]+').firstMatch(id);
    return match?.group(0) ?? id;
  }

  /// 根据元件中心坐标和方向计算默认端口坐标
  /// 横放: a=左中 (cx - w/2, cy)  b=右中 (cx + w/2, cy)
  /// 竖放: a=上中 (cx, cy - w/2)  b=下中 (cx, cy + w/2)  ← 旋转90°后w变竖向
  static Offset portA(double cx, double cy, double w, double h, String orientation) {
    return orientation == 'vertical'
        ? Offset(cx, cy - w / 2)
        : Offset(cx - w / 2, cy);
  }

  static Offset portB(double cx, double cy, double w, double h, String orientation) {
    return orientation == 'vertical'
        ? Offset(cx, cy + w / 2)
        : Offset(cx + w / 2, cy);
  }

  static Offset portPositive(double cx, double cy, double w, double h, String orientation) {
    // IEC: 横放正极=右(B)，竖放正极=上(A)
    return orientation == 'vertical'
        ? portA(cx, cy, w, h, orientation)
        : portB(cx, cy, w, h, orientation);
  }

  static Offset portNegative(double cx, double cy, double w, double h, String orientation) {
    // IEC: 横放负极=左(A)，竖放负极=下(B)
    return orientation == 'vertical'
        ? portB(cx, cy, w, h, orientation)
        : portA(cx, cy, w, h, orientation);
  }

  Map<String, dynamic> toJson() {
    final m = <String, dynamic>{
      'id': id,
      if (width != 50) 'w': width,
      if (height != 40) 'h': height,
      if (x != null) 'x': x,
      if (y != null) 'y': y,
      if (shape != 'rectangle') 'shape': shape,
      if (orientation != 'horizontal') 'orientation': orientation,
      if (kind != null) 'kind': kind,
    };
    if (ports != null) m['ports'] = ports!.map((p) => {'name': p.name, 'dx': p.dx, 'dy': p.dy}).toList();
    return m;
  }
}

/// 串并联组。
class TopoGroup extends TopoNode {
  /// "series" 或 "parallel"
  final String type;
  final List<TopoNode> children;

  const TopoGroup({required this.type, required this.children});

  /// 串联组：元件从左到右排列。
  factory TopoGroup.series(List<TopoComponent> components) => TopoGroup(
        type: 'series',
        children: components.toList(),
      );

  /// 并联组：每个子组是一个支路，垂直排列。
  factory TopoGroup.parallel(List<List<TopoComponent>> branches) => TopoGroup(
        type: 'parallel',
        children: branches.map((comps) {
          if (comps.length == 1) return comps.single;
          return TopoGroup.series(comps);
        }).toList(),
      );

  /// 从 JSON 构造（向后兼容字符串格式）。
  factory TopoGroup.fromJson(Map<String, dynamic> json) {
    final type = json['type'] as String;
    final children = (json['children'] as List)
        .map((c) {
          if (c is String) return TopoComponent.fromJson(c);
          if (c is List) return TopoGroup.series(c.map((e) => TopoComponent.fromJson(e)).toList());
          return TopoGroup.fromJson(c as Map<String, dynamic>);
        })
        .toList();
    return TopoGroup(type: type, children: children);
  }
}

/// 顶层拓扑描述。
class CircuitTopology {
  final String source;
  final List<TopoGroup> chain;

  const CircuitTopology({required this.source, required this.chain});

  factory CircuitTopology.fromJson(Map<String, dynamic> json) => CircuitTopology(
    source: json['source'] as String,
    chain: (json['chain'] as List)
        .map((g) => TopoGroup.fromJson(g as Map<String, dynamic>))
        .toList(),
  );

  Map<String, dynamic> toJson() => {
    'source': source,
    'chain': chain.map((g) => _groupToJson(g)).toList(),
  };

  Map<String, dynamic> _groupToJson(TopoGroup g) => {
    'type': g.type,
    'children': g.children.map((c) {
      if (c is TopoComponent) return c.toJson();
      return _groupToJson(c as TopoGroup);
    }).toList(),
  };
}

/// 纯横/纯竖的电线段。
class WireSegment {
  final double x1, y1, x2, y2;
  bool get isHorizontal => y1 == y2;

  const WireSegment({required this.x1, required this.y1, required this.x2, required this.y2});

  Rect get box => Rect.fromLTRB(
    x1 < x2 ? x1 : x2, y1 < y2 ? y1 : y2,
    x1 > x2 ? x1 : x2, y1 > y2 ? y1 : y2,
  );

  @override
  String toString() => isHorizontal
      ? '横: ($x1,$y1)→($x2,$y2)'
      : '竖: ($x1,$y1)→($x2,$y2)';
}

/// 连接线的包围盒信息。
class WireBounds {
  final String from;
  final String to;
  /// 分解后的纯横/纯竖线段
  final List<WireSegment> segments;

  const WireBounds({required this.from, required this.to, required this.segments});

  /// 总包围盒（所有 segments 的并集）
  Rect get box {
    if (segments.isEmpty) return Rect.zero;
    return segments.fold(segments.first.box, (a, s) => a.expandToInclude(s.box));
  }
}

/// 自动布局结果。
///
/// ## 闭合电路 5 原则
/// 每个 [AutoLayoutResult] 的输出必须满足以下 5 条原则。
/// 全部由 [validate()] 在 debug 模式下自动验证。
///
/// | # | 原则 | 含义 | 验证方法 |
/// |---|------|------|---------|
/// | 1 | **点对点** | 每条线连接两个端口，无多余中间节点 | `validateBendCount()` |
/// | 2 | **无重叠** | 同方向电线段不共享同一区间 | `validateNoOverlap()` |
/// | 3 | **单一方向** | 每个线段纯横 (dy=0) 或纯竖 (dx=0) | `validateSegmentDirection()` |
/// | 4 | **无多余折弯** | 每条线 ≤1 个折弯（始终 L 形或直线） | `validateBendCount()` |
/// | 5 | **无悬空端口** | 每个元件的两个端口都必须连接 | `validatePortsConnected()` |
class AutoLayoutResult {
  /// 元件 id → 画布坐标 (topLeft)
  final Map<String, Offset> positions;
  /// 生成的 wire_node id → 坐标
  final Map<String, Offset> wireNodes;
  /// 连接线列表（已解析 port）
  final List<({String from, String to, String axis})> connections;
  /// 连接线包围盒（元件 + 线缆一体化视图）
  final List<WireBounds> wires;
  /// 整体外接矩形
  final Rect bounds;
  /// 元件 id → (w, h) 真实尺寸（来自 YAML 配置）。
  /// 为空时分析器回退默认 50×40。
  final Map<String, ComponentSize> componentSizes;

  const AutoLayoutResult({
    required this.positions,
    required this.wireNodes,
    required this.connections,
    required this.wires,
    required this.bounds,
    this.componentSizes = const {},
  });

  /// 检查所有线段是否有非端点接触的真重叠。
  /// 返回所有重叠问题描述列表，空 = 无重叠。
  List<String> validateNoOverlap() {
    final issues = <String>[];

    // 水平段按 y 分组
    final hByY = <double, List<({double x1, double x2, String desc})>>{};
    for (final w in wires) {
      for (final s in w.segments) {
        if (!s.isHorizontal) continue;
        hByY.putIfAbsent(s.y1, () => []).add((
          x1: s.x1 < s.x2 ? s.x1 : s.x2,
          x2: s.x1 > s.x2 ? s.x1 : s.x2,
          desc: '${w.from}→${w.to}',
        ));
      }
    }
    for (final entry in hByY.entries) {
      final segs = entry.value;
      for (var i = 0; i < segs.length; i++) {
        for (var j = i + 1; j < segs.length; j++) {
          if (segs[i].x2 <= segs[j].x1 || segs[j].x2 <= segs[i].x1) continue;
          issues.add('水平段重叠（y=${entry.key}）: ${segs[i].desc} [${segs[i].x1},${segs[i].x2}] '
              '与 ${segs[j].desc} [${segs[j].x1},${segs[j].x2}]');
        }
      }
    }

    // 竖直段按 x 分组（仅真竖直：x1 == x2）
    final vByX = <double, List<({double y1, double y2, String desc})>>{};
    for (final w in wires) {
      for (final s in w.segments) {
        if (s.x1 != s.x2) continue; // 不是竖直段（水平 / 斜线）
        vByX.putIfAbsent(s.x1, () => []).add((
          y1: s.y1 < s.y2 ? s.y1 : s.y2,
          y2: s.y1 > s.y2 ? s.y1 : s.y2,
          desc: '${w.from}→${w.to}',
        ));
      }
    }
    for (final entry in vByX.entries) {
      final segs = entry.value;
      for (var i = 0; i < segs.length; i++) {
        for (var j = i + 1; j < segs.length; j++) {
          if (segs[i].y2 <= segs[j].y1 || segs[j].y2 <= segs[i].y1) continue;
          issues.add('竖直段重叠（x=${entry.key}）: ${segs[i].desc} [${segs[i].y1},${segs[i].y2}] '
              '与 ${segs[j].desc} [${segs[j].y1},${segs[j].y2}]');
        }
      }
    }

    return issues;
  }

  /// 检查原则1+4：点对点 + 无多余折弯。
  /// 每条线的分段数必须为 1（直线）或 2（L 形，1 个折弯）。
  List<String> validateBendCount() {
    final issues = <String>[];
    for (final w in wires) {
      if (w.segments.length > 2) {
        issues.add('${w.from}→${w.to} 有 ${w.segments.length} 个线段'
            '（原则1/4违规：点对点最多 2 段 = 1 折弯）');
      }
    }
    return issues;
  }

  /// 检查原则3：单一方向。
  /// 每个线段必须纯水平 (dy=0 → isHorizontal) 或纯竖直 (dx=0 → x1==x2)。
  List<String> validateSegmentDirection() {
    final issues = <String>[];
    for (final w in wires) {
      for (var i = 0; i < w.segments.length; i++) {
        final s = w.segments[i];
        if (!s.isHorizontal && s.x1 != s.x2) {
          issues.add('${w.from}→${w.to} 第 $i 段 (${s.x1},${s.y1})→(${s.x2},${s.y2})'
              ' 为斜线（原则3违规）');
        }
      }
    }
    return issues;
  }

  /// 检查原则5：每个非 wire_node 元件的两个端口都必须连接。
  /// 返回所有问题描述列表，空 = 无悬空端口。
  List<String> validatePortsConnected() {
    final issues = <String>[];

    // 提取所有连接中的 component→{ports} 映射
    final portMap = <String, Set<String>>{};
    for (final c in connections) {
      for (final ref in [c.from, c.to]) {
        final parts = ref.split('/');
        if (parts.length != 2) continue;
        portMap.putIfAbsent(parts[0], () => {}).add(parts[1]);
      }
    }

    // 检查每个非 wire_node 元件的端口连接数
    for (final id in positions.keys) {
      if (id.startsWith('wn_auto_')) continue; // wire_node 单端口，豁免
      final ports = portMap[id];
      if (ports == null) {
        issues.add('元件 "$id" 完全悬空：未出现在任何连接中');
      } else if (ports.length < 2) {
        issues.add('元件 "$id" 悬空一个端口：只有 "${ports.first}" 连接，缺少第二个端口');
      }
    }

    return issues;
  }

  /// 对布局结果执行全部 5 原则验证。
  /// 返回所有问题描述列表，空 = 全部通过。
  List<String> validate() => [
    ...validateBendCount(),
    ...validateNoOverlap(),
    ...validateSegmentDirection(),
    ...validatePortsConnected(),
  ];
}
