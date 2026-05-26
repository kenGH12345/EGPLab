import 'package:flutter_test/flutter_test.dart';
import 'dart:ui';
import 'package:egplab/core/mechanics/mechanics.dart';
import 'package:egplab/domains/buoyancy/forge2d/forge2d_buoyancy_solver.dart';

void main() {
  group('Forge2DBuoyancySolver', () {
    late Forge2DBuoyancySolver solver;

    setUp(() {
      solver = Forge2DBuoyancySolver();
    });

    test('应该正确初始化', () {
      expect(solver.name, 'Forge2DBuoyancySolver');
      expect(solver.supportedExperiments.contains(ExperimentType.buoyancy), isTrue);
    });

    test('物体在流体中受重力和浮力作用', () {
      // 构造输入
      final input = MechanicsInput(
        timestamp: 0.0,
        dt: 1.0 / 60.0,
        entities: [
          MechanicsState(
            entityId: 'body1',
            entityType: MechanicsEntityType.rigidBody,
            mass: 1.0,
            position: const Offset(100, 100), // 屏幕坐标，Y向下
            velocity: const Offset(0, 0),
            acceleration: const Offset(0, 0),
            angularVelocity: 0,
            angle: 0,
            metadata: {
              'mass': 1.0, // 1 kg
              'volume': 0.001, // 0.001 m³ (1升)
              'height': 0.1, // 0.1 m
              'width': 0.1, // 0.1 m
              'shape': 'rectangle',
            },
          ),
        ],
        experimentParams: {
          'gravity': 9.8,
          'fluidDensity': 1000.0, // 水的密度
          'sceneHeight': 600.0,
          'fluidSurfaceY': 300.0, // 屏幕坐标，水面在中间
        },
      );

      // 求解
      final result = solver.solve(input);

      // 验证结果
      expect(result.newStates.length, 1);
      final newState = result.newStates.first;
      
      // 验证渲染快照
      final snapshot = result.renderSnapshot['snapshot'] as Map<String, dynamic>?;
      expect(snapshot, isNotNull);
      expect(snapshot!.containsKey('body1'), isTrue);
      
      final bodyData = snapshot['body1'] as Map<String, dynamic>;
      expect(bodyData['buoyantForce'], isNotNull);
      expect(bodyData['netForce'], isNotNull);
      expect(bodyData['verticalState'], isNotNull);
    });
  });
}
