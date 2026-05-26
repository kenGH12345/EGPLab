import 'package:forge2d/forge2d.dart';

/// 浮力实验坐标系转换器
/// 
/// 负责在 Forge2D 数学坐标系（Y轴向上）和 Flutter 屏幕坐标系（Y轴向下）之间进行转换。
/// 转换公式：screenY = sceneHeight - physicsY
class BuoyancyViewportTransform {
  /// 将物理坐标转换为屏幕坐标
  /// 
  /// [physicsPos] Forge2D 物理坐标 (Y轴向上)
  /// [sceneHeight] 场景总高度 (用于 Y 轴翻转)
  /// 返回屏幕坐标 (Y轴向下)
  static Vector2 physicsToScreen(Vector2 physicsPos, double sceneHeight) {
    return Vector2(
      physicsPos.x,
      sceneHeight - physicsPos.y,
    );
  }

  /// 将屏幕坐标转换为物理坐标
  /// 
  /// [screenPos] 屏幕坐标 (Y轴向下)
  /// [sceneHeight] 场景总高度 (用于 Y 轴翻转)
  /// 返回 Forge2D 物理坐标 (Y轴向上)
  static Vector2 screenToPhysics(Vector2 screenPos, double sceneHeight) {
    return Vector2(
      screenPos.x,
      sceneHeight - screenPos.y,
    );
  }
}
