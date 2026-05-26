import 'package:forge2d/forge2d.dart';

/// Forge2D 形状构建器 (无状态)
/// 
/// 负责将 ECS 的 metadata 转换为 Forge2D 的 Shape 和 FixtureDef。
/// 遵循无状态约束，仅提供纯函数。
class Forge2DShapeBuilder {
  /// 默认摩擦系数
  static const double defaultFriction = 0.2;
  /// 默认恢复系数 (弹性)
  static const double defaultRestitution = 0.0;
  /// 默认密度 (kg/m^2)
  static const double defaultDensity = 1.0;

  /// 从 metadata 构建 FixtureDef
  static FixtureDef buildFixtureDef(Map<String, dynamic> metadata) {
    final shape = buildShape(metadata);
    
    final fixtureDef = FixtureDef(shape)
      ..friction = _parseDouble(metadata['friction'], defaultFriction)
      ..restitution = _parseDouble(metadata['restitution'], defaultRestitution)
      ..density = _parseDouble(metadata['density'], defaultDensity);
      
    return fixtureDef;
  }

  /// 从 metadata 构建 Shape
  static Shape buildShape(Map<String, dynamic> metadata) {
    final shapeType = metadata['shape'] as String?;
    
    try {
      switch (shapeType) {
        case 'circle':
          final radius = _parseDouble(metadata['radius'], 0.5);
          final shape = CircleShape()..radius = radius;
          return shape;
          
        case 'box':
        default:
          // 默认为 Box
          final width = _parseDouble(metadata['width'], 1.0);
          final height = _parseDouble(metadata['height'], 1.0);
          // Forge2D 的 setAsBox 接收的是半宽和半高 (hx, hy)
          final shape = PolygonShape()..setAsBoxXY(width / 2, height / 2);
          return shape;
      }
    } catch (e) {
      // 遇到非法参数时，回退到安全的默认形状 (1x1 Box)
      final shape = PolygonShape()..setAsBoxXY(0.5, 0.5);
      return shape;
    }
  }

  /// 安全解析 double
  static double _parseDouble(dynamic value, double defaultValue) {
    if (value == null) return defaultValue;
    if (value is num) return value.toDouble();
    if (value is String) {
      return double.tryParse(value) ?? defaultValue;
    }
    return defaultValue;
  }
}
