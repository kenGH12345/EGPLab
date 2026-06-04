/// 布局 DRC（Design Rule Check）—— 连接线碰撞检测器。
///
/// 在 ConnectionSystem 生成 ConnectionLinesResource 之后调用，
/// 检查每条线段的路径是否穿过了不该穿过的元件边界框。
///
/// 设计原则：
/// - 纯几何计算，不依赖电路求解结果
/// - 在 preflight 之后、solve 之前调用
/// - 返回 WARNING 级别的诊断报告（不阻断加载，但明确提醒）
library;

import 'package:flutter/painting.dart';

import '../../../core/contracts/diagnostics.dart';
import '../../../core/ecs/core_ecs_components.dart'
    show PositionComponent, OrientationComponent, ComponentOrientation;
import '../../../core/ecs/ecs_world.dart';
import '../ecs/circuit_ecs_components.dart'
    show VoltageSourceComponent, RatedPowerComponent, SwitchComponent;

/// 每条线段穿过的元件信息。
class WireCollision {
  final int wireIndex;
  final Offset segStart;
  final Offset segEnd;
  final int entityId;
  final String entityKind;

  const WireCollision({
    required this.wireIndex,
    required this.segStart,
    required this.segEnd,
    required this.entityId,
    required this.entityKind,
  });
}

class LayoutDrcChecker {
  const LayoutDrcChecker();

  /// 检查线坐标列表是否穿过任何元件的边界框。
  ///
  /// [lines] — ConnectionLinesResource.lines 的记录列表
  /// [world] — ECS world 用于获取元件位置和尺寸
  ///
  /// 返回 [DiagnosticReport] 列表，每个报告描述一条碰撞。
  List<DiagnosticReport> check(
    List<({double x1, double y1, double x2, double y2})> lines,
    EcsWorld world,
  ) {
    final reports = <DiagnosticReport>[];
    final componentBoxes = _collectComponentBoxes(world);
    if (componentBoxes.isEmpty) return reports;

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final seg = (Offset(line.x1, line.y1), Offset(line.x2, line.y2));

      for (final box in componentBoxes) {
        // 跳过线段端点所在的元件（端口连接的元件自然处于端点）
        final startHit = _hitTest(box, seg.$1);
        final endHit = _hitTest(box, seg.$2);
        if (startHit || endHit) continue;

        // 检线段是否穿过元件内部
        if (_segmentCrossesRect(seg.$1, seg.$2, box.bounds)) {
          reports.add(DiagnosticReport(
            code: DiagnosticCode.wireCrossesComponent,
            severity: Severity.warning,
            messageEn:
                'Wire segment $i crosses component "${box.kind}" (entity#${box.entityId}) '
                'at (${seg.$1.dx.toStringAsFixed(0)},${seg.$1.dy.toStringAsFixed(0)})'
                '→(${seg.$2.dx.toStringAsFixed(0)},${seg.$2.dy.toStringAsFixed(0)}). '
                'Add "axis" to this connection or adjust component positions.',
            messageZh:
                '线段 $i 穿过元件"${box.kind}"（实体#${box.entityId}），'
                '坐标(${seg.$1.dx.toStringAsFixed(0)},${seg.$1.dy.toStringAsFixed(0)})'
                '→(${seg.$2.dx.toStringAsFixed(0)},${seg.$2.dy.toStringAsFixed(0)})。'
                '请为此连接添加 axis 声明或调整元件位置。',
            referencedEntityIds: [box.entityId],
          ));
        }
      }
    }
    return reports;
  }

  // ── Component bounding box collection ────────────────────────────────

  List<_ComponentBox> _collectComponentBoxes(EcsWorld world) {
    final boxes = <_ComponentBox>[];
    for (final (id, _) in world.query1<PositionComponent>()) {
      final entity = world.getEntity(id);
      if (entity == null) continue;
      final pos = entity.get<PositionComponent>();
      if (pos == null) continue;

      final isVerticalBattery =
          entity.get<OrientationComponent>()?.orientation ==
              ComponentOrientation.vertical &&
          entity.get<VoltageSourceComponent>() != null;

      final double w, h;
      final String kind;

      // Component size matching visual renderer (PhysicsDraw):
      // horizontal: 50×40, vertical battery: 40×50
      if (isVerticalBattery) {
        w = 40; h = 50; kind = 'battery(vertical)';
      } else if (entity.get<VoltageSourceComponent>() != null) {
        w = 50; h = 40; kind = 'battery';
      } else if (entity.get<RatedPowerComponent>() != null) {
        w = 50; h = 40; kind = 'bulb';
      } else if (entity.get<SwitchComponent>() != null) {
        w = 50; h = 40; kind = 'switch';
      } else {
        // wire_node: 没有视觉大小，不需要检查碰撞
        continue;
      }

      boxes.add(_ComponentBox(
        entityId: id,
        kind: kind,
        bounds: Rect.fromLTWH(pos.x, pos.y, w, h),
      ));
    }
    return boxes;
  }

  // ── Geometry helpers ───────────────────────────────────────────────────

  /// Point-in-rect test.
  bool _hitTest(_ComponentBox box, Offset p) => box.bounds.contains(p);

  /// Checks whether line segment [a]–[b] crosses (not just touches) rect [r].
  ///
  /// Uses the Liang–Barsky insight: if the segment's parameter interval
  /// along either axis falls entirely outside [r], no intersection.
  bool _segmentCrossesRect(Offset a, Offset b, Rect r) {
    // Quick reject: both endpoints on same side of rect → no cross
    if (a.dx < r.left && b.dx < r.left) return false;
    if (a.dx > r.right && b.dx > r.right) return false;
    if (a.dy < r.top && b.dy < r.top) return false;
    if (a.dy > r.bottom && b.dy > r.bottom) return false;

    // Need actual intersection — parameterised segment
    final dx = b.dx - a.dx;
    final dy = b.dy - a.dy;
    final p = <double>[-dx, dx, -dy, dy];
    final q = <double>[
      a.dx - r.left,
      r.right - a.dx,
      a.dy - r.top,
      r.bottom - a.dy,
    ];

    double u1 = 0.0, u2 = 1.0;
    for (var i = 0; i < 4; i++) {
      if (p[i] == 0) {
        // Segment parallel to this clip edge
        if (q[i] < 0) return false;
      } else {
        final t = q[i] / p[i];
        if (p[i] < 0) {
          if (t > u2) return false;
          if (t > u1) u1 = t;
        } else {
          if (t < u1) return false;
          if (t < u2) u2 = t;
        }
      }
    }
    // True intersection exists and parameter range is valid
    return u1 < u2;
  }
}

class _ComponentBox {
  final int entityId;
  final String kind;
  final Rect bounds;
  const _ComponentBox({
    required this.entityId,
    required this.kind,
    required this.bounds,
  });
}
