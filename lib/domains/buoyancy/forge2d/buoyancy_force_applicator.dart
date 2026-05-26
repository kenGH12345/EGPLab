import 'package:forge2d/forge2d.dart';

/// 浮力物理参数
class BuoyancyPhysicsParams {
  /// 液体密度 (kg/m³)
  final double fluidDensity;
  
  /// 重力加速度 (m/s²)
  final double gravity;
  
  /// 液体表面 Y 坐标 (数学坐标系，Y向上)
  final double fluidSurfaceY;

  const BuoyancyPhysicsParams({
    required this.fluidDensity,
    required this.gravity,
    required this.fluidSurfaceY,
  });
}

/// 浮力计算器
/// 
/// 负责根据阿基米德原理计算并施加浮力。
class BuoyancyForceApplicator {
  /// 线性阻尼，用于减少物体在水面附近的震荡
  final double linearDamping;
  
  /// 角度阻尼
  final double angularDamping;

  const BuoyancyForceApplicator({
    this.linearDamping = 2.0,
    this.angularDamping = 1.0,
  });

  /// 对世界中的所有刚体施加浮力
  void applyForces(World world, BuoyancyPhysicsParams params) {
    for (final body in world.bodies) {
      if (body.bodyType != BodyType.dynamic) continue;
      
      // 获取物体的体积和高度 (假设存储在 userData 中)
      final userData = body.userData;
      if (userData is! Map<String, dynamic>) continue;
      
      final volume = userData['volume'] as double?;
      final height = userData['height'] as double?;
      
      if (volume == null || height == null) continue;
      
      // 计算浸没比例
      final bodyCenterY = body.position.y;
      final bodyTopY = bodyCenterY + height / 2;
      final bodyBottomY = bodyCenterY - height / 2;
      
      double submergedFraction = 0.0;
      
      if (bodyBottomY >= params.fluidSurfaceY) {
        // 完全未浸没
        submergedFraction = 0.0;
      } else if (bodyTopY <= params.fluidSurfaceY) {
        // 完全浸没
        submergedFraction = 1.0;
      } else {
        // 部分浸没
        final submergedHeight = params.fluidSurfaceY - bodyBottomY;
        submergedFraction = (submergedHeight / height).clamp(0.0, 1.0);
      }
      
      // 记录浸没比例到 userData，供后续使用
      userData['submergedFraction'] = submergedFraction;
      
      if (submergedFraction > 0) {
        // 计算排开液体的体积
        final displacedVolume = volume * submergedFraction;
        
        // 计算浮力 F_b = ρ_fluid * V_displaced * g
        final buoyantForceMagnitude = params.fluidDensity * displacedVolume * params.gravity;
        
        // 浮力方向向上 (Y轴正方向)
        final buoyantForce = Vector2(0, buoyantForceMagnitude);
        
        // 施加浮力到物体质心
        body.applyForce(buoyantForce, point: body.worldCenter);
        
        // 施加阻尼以模拟流体阻力
        body.linearDamping = linearDamping * submergedFraction;
        body.angularDamping = angularDamping * submergedFraction;
      } else {
        // 恢复默认阻尼
        body.linearDamping = 0.0;
        body.angularDamping = 0.0;
      }
    }
  }
}
