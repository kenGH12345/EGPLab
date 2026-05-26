import 'package:flutter_test/flutter_test.dart';
import 'package:forge2d/forge2d.dart';
import 'package:egplab/domains/buoyancy/forge2d/buoyancy_force_applicator.dart';

void main() {
  group('BuoyancyForceApplicator', () {
    late World world;
    late Body body;
    late BuoyancyForceApplicator applicator;
    late Map<String, dynamic> userData;

    setUp(() {
      world = World(Vector2(0, -9.8)); // 重力向下
      applicator = const BuoyancyForceApplicator();
      
      final bodyDef = BodyDef()
        ..type = BodyType.dynamic
        ..position = Vector2(0, 0);
        
      body = world.createBody(bodyDef);
      
      userData = {
        'volume': 1.0, // 1 m³
        'height': 1.0, // 1 m
      };
      body.userData = userData;
    });

    test('完全未浸没时，浮力为0，浸没比例为0', () {
      // 物体底部在水面之上
      body.setTransform(Vector2(0, 2.0), 0);
      
      final params = BuoyancyPhysicsParams(
        fluidDensity: 1000.0,
        gravity: 9.8,
        fluidSurfaceY: 0.0,
      );
      
      applicator.applyForces(world, params);
      
      expect(userData['submergedFraction'], 0.0);
      // 无法直接获取施加的力，但可以通过阻尼验证
      expect(body.linearDamping, 0.0);
    });

    test('完全浸没时，浸没比例为1，施加最大浮力', () {
      // 物体顶部在水面之下
      body.setTransform(Vector2(0, -2.0), 0);
      
      final params = BuoyancyPhysicsParams(
        fluidDensity: 1000.0,
        gravity: 9.8,
        fluidSurfaceY: 0.0,
      );
      
      applicator.applyForces(world, params);
      
      expect(userData['submergedFraction'], 1.0);
      expect(body.linearDamping, applicator.linearDamping);
    });

    test('部分浸没时，浸没比例在0到1之间', () {
      // 物体中心在水面上，高度为1，所以一半在水下
      body.setTransform(Vector2(0, 0.0), 0);
      
      final params = BuoyancyPhysicsParams(
        fluidDensity: 1000.0,
        gravity: 9.8,
        fluidSurfaceY: 0.0,
      );
      
      applicator.applyForces(world, params);
      
      expect(userData['submergedFraction'], 0.5);
      expect(body.linearDamping, applicator.linearDamping * 0.5);
    });
  });
}
