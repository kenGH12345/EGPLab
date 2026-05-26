import 'package:flutter_test/flutter_test.dart';
import 'package:forge2d/forge2d.dart';
import 'package:egplab/domains/buoyancy/forge2d/buoyancy_viewport_transform.dart';

void main() {
  group('BuoyancyViewportTransform', () {
    const double sceneHeight = 100.0;

    test('physicsToScreen 应该正确翻转 Y 轴', () {
      // 物理坐标：底部 (y=0)
      final physicsBottom = Vector2(10.0, 0.0);
      final screenBottom = BuoyancyViewportTransform.physicsToScreen(physicsBottom, sceneHeight);
      expect(screenBottom.x, 10.0);
      expect(screenBottom.y, 100.0); // 屏幕底部

      // 物理坐标：顶部 (y=100)
      final physicsTop = Vector2(10.0, 100.0);
      final screenTop = BuoyancyViewportTransform.physicsToScreen(physicsTop, sceneHeight);
      expect(screenTop.x, 10.0);
      expect(screenTop.y, 0.0); // 屏幕顶部

      // 物理坐标：中间 (y=50)
      final physicsMid = Vector2(10.0, 50.0);
      final screenMid = BuoyancyViewportTransform.physicsToScreen(physicsMid, sceneHeight);
      expect(screenMid.x, 10.0);
      expect(screenMid.y, 50.0); // 屏幕中间
    });

    test('screenToPhysics 应该正确翻转 Y 轴', () {
      // 屏幕坐标：底部 (y=100)
      final screenBottom = Vector2(10.0, 100.0);
      final physicsBottom = BuoyancyViewportTransform.screenToPhysics(screenBottom, sceneHeight);
      expect(physicsBottom.x, 10.0);
      expect(physicsBottom.y, 0.0); // 物理底部

      // 屏幕坐标：顶部 (y=0)
      final screenTop = Vector2(10.0, 0.0);
      final physicsTop = BuoyancyViewportTransform.screenToPhysics(screenTop, sceneHeight);
      expect(physicsTop.x, 10.0);
      expect(physicsTop.y, 100.0); // 物理顶部

      // 屏幕坐标：中间 (y=50)
      final screenMid = Vector2(10.0, 50.0);
      final physicsMid = BuoyancyViewportTransform.screenToPhysics(screenMid, sceneHeight);
      expect(physicsMid.x, 10.0);
      expect(physicsMid.y, 50.0); // 物理中间
    });

    test('转换应该是可逆的', () {
      final originalPhysics = Vector2(25.5, 73.2);
      final screen = BuoyancyViewportTransform.physicsToScreen(originalPhysics, sceneHeight);
      final restoredPhysics = BuoyancyViewportTransform.screenToPhysics(screen, sceneHeight);
      
      expect(restoredPhysics.x, closeTo(originalPhysics.x, 1e-6));
      expect(restoredPhysics.y, closeTo(originalPhysics.y, 1e-6));
    });
  });
}
