import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:egplab/core/layout/circuit_topology.dart';

void main() {
  // ─── 辅助工厂 ───────────────────────────────────────────
  AutoLayoutResult _makeResult({
    Map<String, Offset>? positions,
    Map<String, Offset>? wireNodes,
    List<({String from, String to, String axis})>? connections,
    List<WireBounds>? wires,
  }) =>
      AutoLayoutResult(
        positions: positions ?? {},
        wireNodes: wireNodes ?? {},
        connections: connections ?? [],
        wires: wires ?? [],
        bounds: Rect.zero,
      );

  // ============================================================
  // 原则1+4：点对点 + 无多余折弯
  // 每条线最多 2 段（直线=1段，L形=2段）
  // ============================================================
  group('原则 1+4 — 点对点 + 无多余折弯', () {
    test('直线 = 1 段，通过', () {
      final r = _makeResult(wires: [
        WireBounds(
          from: 'a/positive', to: 'b/a',
          segments: [const WireSegment(x1: 0, y1: 100, x2: 100, y2: 100)],
        ),
      ]);
      expect(r.validateBendCount(), isEmpty);
    });

    test('L 形 = 2 段，通过', () {
      final r = _makeResult(wires: [
        WireBounds(
          from: 'a/b', to: 'wn/a',
          segments: [
            const WireSegment(x1: 100, y1: 100, x2: 100, y2: 200),
            const WireSegment(x1: 100, y1: 200, x2: 200, y2: 200),
          ],
        ),
      ]);
      expect(r.validateBendCount(), isEmpty);
    });

    test('3 段（Z 形）= 违规', () {
      final r = _makeResult(wires: [
        WireBounds(
          from: 'a/b', to: 'b/a',
          segments: [
            const WireSegment(x1: 0, y1: 100, x2: 50, y2: 100),
            const WireSegment(x1: 50, y1: 100, x2: 50, y2: 200),
            const WireSegment(x1: 50, y1: 200, x2: 100, y2: 200),
          ],
        ),
      ]);
      expect(r.validateBendCount(), hasLength(1));
    });
  });

  // ============================================================
  // 原则2：无重叠
  // 同 y 水平线段区间不重叠 / 同 x 竖直线段区间不重叠
  // ============================================================
  group('原则2 — 无重叠', () {
    test('无重叠串联 = 通过', () {
      final r = _makeResult(wires: [
        WireBounds(from: 'a', to: 'b', segments: [
          const WireSegment(x1: 50, y1: 100, x2: 100, y2: 100),
        ]),
        WireBounds(from: 'b', to: 'c', segments: [
          const WireSegment(x1: 150, y1: 100, x2: 200, y2: 100),
        ]),
      ]);
      expect(r.validateNoOverlap(), isEmpty);
    });

    test('水平重叠 = 检出', () {
      final r = _makeResult(wires: [
        WireBounds(from: 'a', to: 'x', segments: [
          const WireSegment(x1: 0, y1: 100, x2: 150, y2: 100),
        ]),
        WireBounds(from: 'b', to: 'y', segments: [
          const WireSegment(x1: 50, y1: 100, x2: 200, y2: 100),
        ]),
      ]);
      expect(r.validateNoOverlap(), hasLength(1));
    });

    test('竖直重叠 = 检出', () {
      final r = _makeResult(wires: [
        WireBounds(from: 'a', to: 'x', segments: [
          const WireSegment(x1: 100, y1: 0, x2: 100, y2: 150),
        ]),
        WireBounds(from: 'b', to: 'y', segments: [
          const WireSegment(x1: 100, y1: 50, x2: 100, y2: 200),
        ]),
      ]);
      expect(r.validateNoOverlap(), hasLength(1));
    });

    test('端点接触不重叠（L 形拐点、汇流交点）', () {
      final r = _makeResult(wires: [
        // 同一 wire 水平相接
        WireBounds(from: 'a', to: 'b', segments: [
          const WireSegment(x1: 0, y1: 100, x2: 100, y2: 100),
          const WireSegment(x1: 100, y1: 100, x2: 200, y2: 100),
        ]),
        // 不同 wire 端口相接
        WireBounds(from: 'b', to: 'c', segments: [
          const WireSegment(x1: 200, y1: 100, x2: 300, y2: 100),
        ]),
        // L 形拐点相接
        WireBounds(from: 'c', to: 'd', segments: [
          const WireSegment(x1: 300, y1: 100, x2: 300, y2: 200),
          const WireSegment(x1: 300, y1: 200, x2: 400, y2: 200),
        ]),
      ]);
      expect(r.validateNoOverlap(), isEmpty);
    });
  });

  // ============================================================
  // 原则3：单一方向
  // 每个线段必须纯水平 (dx≠0, dy=0) 或纯竖直 (dx=0, dy≠0)
  // ============================================================
  group('原则3 — 单一方向', () {
    test('水平+竖直混合 = 通过', () {
      final r = _makeResult(wires: [
        WireBounds(from: 'a', to: 'wn', segments: [
          const WireSegment(x1: 100, y1: 100, x2: 100, y2: 200), // 竖
          const WireSegment(x1: 100, y1: 200, x2: 200, y2: 200), // 横
        ]),
      ]);
      expect(r.validateSegmentDirection(), isEmpty);
    });

    test('斜线 = 违规', () {
      final r = _makeResult(wires: [
        WireBounds(from: 'a', to: 'b', segments: [
          const WireSegment(x1: 0, y1: 0, x2: 100, y2: 80), // 斜线 dx≠0 dy≠0
        ]),
      ]);
      expect(r.validateSegmentDirection(), hasLength(1));
    });
  });

  // ============================================================
  // 原则5：无悬空端口
  // 每个非 wire_node 元件的两个端口都必须连接
  // ============================================================
  group('原则5 — 无悬空端口', () {
    test('串联双端口 = 通过', () {
      final r = _makeResult(
        positions: {'battery': Offset(25, 100), 'bulb': Offset(125, 100)},
        connections: [
          (from: 'battery/positive', to: 'bulb/a', axis: 'horizontal'),
          (from: 'bulb/b', to: 'battery/negative', axis: 'horizontal'),
        ],
      );
      expect(r.validatePortsConnected(), isEmpty);
    });

    test('并联所有双端口 = 通过', () {
      final r = _makeResult(
        positions: {'battery': Offset(25, 100), 'sw1': Offset(125, 80),
          'bulb1': Offset(225, 80), 'sw2': Offset(125, 140),
          'bulb2': Offset(225, 140)},
        wireNodes: {'wnR': Offset(325, 180), 'wnL': Offset(50, 180)},
        connections: [
          (from: 'battery/positive', to: 'sw1/a', axis: 'horizontal'),
          (from: 'battery/positive', to: 'sw2/a', axis: 'horizontal'),
          (from: 'sw1/b', to: 'bulb1/a', axis: 'horizontal'),
          (from: 'sw2/b', to: 'bulb2/a', axis: 'horizontal'),
          (from: 'bulb1/b', to: 'wnR/a', axis: 'vertical'),
          (from: 'bulb2/b', to: 'wnR/a', axis: 'vertical'),
          (from: 'wnR/a', to: 'wnL/a', axis: 'horizontal'),
          (from: 'wnL/a', to: 'battery/negative', axis: 'vertical'),
        ],
      );
      expect(r.validatePortsConnected(), isEmpty);
    });

    test('wire_node 豁免单端口', () {
      final r = _makeResult(
        positions: {'battery': Offset(25, 100), 'bulb': Offset(125, 100)},
        wireNodes: {'wn_auto_0': Offset(150, 180)},
        connections: [
          (from: 'battery/positive', to: 'bulb/a', axis: 'horizontal'),
          (from: 'bulb/b', to: 'wn_auto_0/a', axis: 'vertical'),
          (from: 'wn_auto_0/a', to: 'battery/negative', axis: 'horizontal'),
        ],
      );
      expect(r.validatePortsConnected(), isEmpty);
    });

    test('完全悬空 = 检出', () {
      final r = _makeResult(
        positions: {'battery': Offset(25, 100), 'bulb': Offset(125, 100),
          'resistor': Offset(225, 100)},
        connections: [
          (from: 'battery/positive', to: 'bulb/a', axis: 'horizontal'),
          (from: 'bulb/b', to: 'battery/negative', axis: 'horizontal'),
        ],
      );
      expect(r.validatePortsConnected(), hasLength(1));
    });

    test('单端口悬空 = 检出', () {
      final r = _makeResult(
        positions: {'battery': Offset(25, 100), 'bulb': Offset(125, 100)},
        connections: [
          (from: 'battery/positive', to: 'bulb/a', axis: 'horizontal'),
          // bulb/b 和 battery/negative 均未连接
        ],
      );
      expect(r.validatePortsConnected(), hasLength(2));
    });
  });

  // ============================================================
  // 综合 validate()  — 5 原则同时检
  // ============================================================
  group('综合 validate — 5 原则同时验证', () {
    test('完美串联电路 = 全部通过', () {
      final r = _makeResult(
        positions: {'battery': Offset(25, 100), 'bulb': Offset(125, 100)},
        connections: [
          (from: 'battery/positive', to: 'bulb/a', axis: 'horizontal'),
          (from: 'bulb/b', to: 'battery/negative', axis: 'horizontal'),
        ],
        wires: [
          // 正线: 直线 1 段
          WireBounds(from: 'battery/positive', to: 'bulb/a', segments: [
            const WireSegment(x1: 50, y1: 100, x2: 100, y2: 100),
          ]),
          // 回线: L 形 2 段，绕行避免与正线重叠
          WireBounds(from: 'bulb/b', to: 'battery/negative', segments: [
            const WireSegment(x1: 150, y1: 100, x2: 150, y2: 200),
            const WireSegment(x1: 150, y1: 200, x2: 50, y2: 200),
          ]),
        ],
      );
      expect(r.validate(), isEmpty,
          reason: '完美布局应通过全部 5 原则');
    });

    test('同时违反原则 1+2+3+5 = 全部检出', () {
      final r = _makeResult(
        positions: {'bat': Offset(25, 100), 'bulb': Offset(125, 100)},
        connections: [
          (from: 'bat/positive', to: 'bulb/a', axis: 'horizontal'),
          // bulb/b 缺失
        ],
        wires: [
          // 3 段: 违反原则1+4
          // 斜线: 违反原则3
          WireBounds(from: 'bat/positive', to: 'bulb/a', segments: [
            const WireSegment(x1: 50, y1: 100, x2: 80, y2: 100), // 水平
            const WireSegment(x1: 80, y1: 100, x2: 80, y2: 140), // 竖直
            const WireSegment(x1: 80, y1: 140, x2: 100, y2: 100), // 斜线!
          ]),
          // 与上一条在 x∈[50,80] y=100 重叠: 违反原则2
          WireBounds(from: 'x', to: 'y', segments: [
            const WireSegment(x1: 50, y1: 100, x2: 90, y2: 100),
          ]),
        ],
      );
      final issues = r.validate();
      expect(issues.where((i) => i.contains('原则1/4')), hasLength(1),
          reason: '3 段 = 违反原则1+4');
      expect(issues.where((i) => i.contains('重叠')), hasLength(1),
          reason: '水平重叠 = 违反原则2');
      expect(issues.where((i) => i.contains('斜线')), hasLength(1),
          reason: '斜线 = 违反原则3');
      expect(issues.where((i) => i.contains('悬空')), hasLength(2),
          reason: 'bat+bulb 各悬空一个端口 = 违反原则5');
      // 总计 1+1+1+2 = 5 条违规
      expect(issues, hasLength(5));
    });
  });
}
