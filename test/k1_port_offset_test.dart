// K-1 P1 端口几何偏移规则 unit test。
//
// 验收标准 (AC-K-1-1, AC-K-1-2, AC-K-1-3)：
// - 第一端口 (positive/a/anode) 在元件左侧；第二端口 (negative/b/cathode) 在右侧
// - 并联场景两条连线视觉端点不重合
// - 单元件两个端口世界坐标 X 差值 = 配置的偏移量

import 'package:flutter_test/flutter_test.dart';
import 'package:egplab/core/ecs/ecs_index.dart';
import 'package:egplab/core/contracts/port.dart' show PortDirection;
import 'package:egplab/domains/circuit/ecs/circuit_ecs_index.dart';

void main() {
  group('K-1 端口偏移规则', () {
    test('battery: positive 端口在 X 负侧，negative 端口在 X 正侧', () {
      final world = EcsResourceWorld();
      final battery = world.spawn([
        const PositionComponent(x: 100, y: 100),
        const VisualComponent(shape: 'rectangle', width: 64, height: 64),
        const PortComponent(key: 'positive', direction: PortDirection.output),
        const PortComponent(key: 'negative', direction: PortDirection.output),
      ]);
      final bulb = world.spawn([
        const PositionComponent(x: 300, y: 100),
        const VisualComponent(shape: 'rectangle', width: 64, height: 64),
        const PortComponent(key: 'a', direction: PortDirection.bidirectional),
        const PortComponent(key: 'b', direction: PortDirection.bidirectional),
      ]);

      final sys = ConnectionSystem();
      sys.setConnections([
        ('${battery.id}/positive', '${bulb.id}/a'),
        ('${battery.id}/negative', '${bulb.id}/b'),
      ]);
      sys.update(world);

      final res = world.getResource<ConnectionLinesResource>();
      expect(res, isNotNull);
      expect(res!.lines.length, 2, reason: '应生成 2 条连线（positive→a, negative→b）');

      // battery 中心 = (132, 132); bulb 中心 = (332, 132); 偏移 = 64 * 0.4 = 25.6
      const center1X = 132.0;
      const center2X = 332.0;
      const offset = 25.6;

      final startsX = res.lines.map((l) => l.x1).toList()..sort();
      expect(
        startsX[0],
        closeTo(center1X - offset, 0.01),
        reason: 'positive 端口应位于电池中心左侧',
      );
      expect(
        startsX[1],
        closeTo(center1X + offset, 0.01),
        reason: 'negative 端口应位于电池中心右侧',
      );

      final endsX = res.lines.map((l) => l.x2).toList()..sort();
      expect(
        endsX[0],
        closeTo(center2X - offset, 0.01),
        reason: 'a 端口应位于灯泡中心左侧',
      );
      expect(
        endsX[1],
        closeTo(center2X + offset, 0.01),
        reason: 'b 端口应位于灯泡中心右侧',
      );
    });

    test('并联：两个灯泡共享同一对电池端口，连线起点不全部重合', () {
      final world = EcsResourceWorld();
      final battery = world.spawn([
        const PositionComponent(x: 50, y: 100),
        const VisualComponent(shape: 'rectangle', width: 64, height: 64),
        const PortComponent(key: 'positive', direction: PortDirection.output),
        const PortComponent(key: 'negative', direction: PortDirection.output),
      ]);
      final bulb1 = world.spawn([
        const PositionComponent(x: 250, y: 50),
        const VisualComponent(shape: 'rectangle', width: 64, height: 64),
        const PortComponent(key: 'a', direction: PortDirection.bidirectional),
        const PortComponent(key: 'b', direction: PortDirection.bidirectional),
      ]);
      final bulb2 = world.spawn([
        const PositionComponent(x: 250, y: 200),
        const VisualComponent(shape: 'rectangle', width: 64, height: 64),
        const PortComponent(key: 'a', direction: PortDirection.bidirectional),
        const PortComponent(key: 'b', direction: PortDirection.bidirectional),
      ]);

      final sys = ConnectionSystem();
      sys.setConnections([
        ('${battery.id}/positive', '${bulb1.id}/a'),
        ('${battery.id}/positive', '${bulb2.id}/a'),
        ('${battery.id}/negative', '${bulb1.id}/b'),
        ('${battery.id}/negative', '${bulb2.id}/b'),
      ]);
      sys.update(world);

      final res = world.getResource<ConnectionLinesResource>();
      expect(res!.lines.length, 4);

      final uniqueStarts = res.lines
          .map((l) => '${l.x1.toStringAsFixed(2)},${l.y1.toStringAsFixed(2)}')
          .toSet();
      expect(
        uniqueStarts.length,
        greaterThan(1),
        reason: '并联连线起点不应全部重合，端口偏移规则未生效',
      );
    });

    test('未知端口键退化为元件中心（向后兼容）', () {
      final world = EcsResourceWorld();
      final a = world.spawn([
        const PositionComponent(x: 0, y: 0),
        const VisualComponent(shape: 'rectangle', width: 64, height: 64),
        const PortComponent(
          key: 'unknown_key',
          direction: PortDirection.bidirectional,
        ),
      ]);
      final b = world.spawn([
        const PositionComponent(x: 200, y: 0),
        const VisualComponent(shape: 'rectangle', width: 64, height: 64),
        const PortComponent(
          key: 'unknown_key',
          direction: PortDirection.bidirectional,
        ),
      ]);

      final sys = ConnectionSystem();
      sys.setConnections([('${a.id}/unknown_key', '${b.id}/unknown_key')]);
      sys.update(world);

      final res = world.getResource<ConnectionLinesResource>();
      expect(res!.lines.length, 1);
      // 中心 = (32, 32) 和 (232, 32)，无偏移
      expect(res.lines.first.x1, closeTo(32, 0.01));
      expect(res.lines.first.x2, closeTo(232, 0.01));
    });
  });
}
