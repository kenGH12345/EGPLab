import 'package:forge2d/forge2d.dart';

/// 杠杆实验坐标系转换器
/// 
/// 负责在 Forge2D 数学坐标系（Y轴向上，逆时针为正）和 
/// Flutter 屏幕坐标系（Y轴向下，顺时针为正）之间进行转换。
/// 
/// 转换公式：
/// - screenY = sceneHeight - physicsY
/// - screenAngle = -physicsAngle
class LeverViewportTransform {
  /// 将物理坐标转换为屏幕坐标
  /// 
  /// [physicsPos] Forge2D 物理坐标 (Y轴向上)
  /// [sceneHeight] 场景总高度 (用于 Y 轴翻转)
  /// 返回屏幕坐标 (Y轴向下)
  static Vector2 physicsToScreen(Vector2 physicsPos, double sceneHeight, double pixelsPerMeter) {
    return Vector2(
      physicsPos.x * pixelsPerMeter,
      sceneHeight - (physicsPos.y * pixelsPerMeter),
    );
  }

  /// 将屏幕坐标转换为物理坐标
  /// 
  /// [screenPos] 屏幕坐标 (Y轴向下)
  /// [sceneHeight] 场景总高度 (用于 Y 轴翻转)
  /// [pixelsPerMeter] 像素到米的转换比例
  /// 返回 Forge2D 物理坐标 (Y轴向上)
  static Vector2 screenToPhysics(Vector2 screenPos, double sceneHeight, double pixelsPerMeter) {
    return Vector2(
      screenPos.x / pixelsPerMeter,
      (sceneHeight - screenPos.y) / pixelsPerMeter,
    );
  }

  /// 将物理角度转换为屏幕角度
  /// 
  /// [physicsAngle] Forge2D 物理角度 (弧度，逆时针为正)
  /// 返回屏幕角度 (弧度，顺时针为正)
  static double physicsAngleToScreen(double physicsAngle) {
    return -physicsAngle;
  }

  /// 将屏幕角度转换为物理角度
  /// 
  /// [screenAngle] 屏幕角度 (弧度，顺时针为正)
  /// 返回 Forge2D 物理角度 (弧度，逆时针为正)
  static double screenAngleToPhysics(double screenAngle) {
    return -screenAngle;
  }
}
