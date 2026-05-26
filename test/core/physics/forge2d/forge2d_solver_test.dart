import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:egplab/core/mechanics/mechanics_input.dart';
import 'package:egplab/core/mechanics/mechanics_state.dart';
import 'package:egplab/core/mechanics/mechanics_entity_type.dart';
import 'package:egplab/core/physics/forge2d/forge2d_solver.dart';

void main() {
  group('Forge2DMechanicsSolver Tests', () {
    late Forge2DMechanicsSolver solver;

    setUp(() {
      solver = Forge2DMechanicsSolver();
    });

    test('Free fall test (Gravity acceleration)', () {
      // 初始状态：静止在 (0, 0)
      final initialState = MechanicsState.atRest(
        entityId: 'box1',
        position: const Offset(0, 0),
        mass: 1.0,
        entityType: MechanicsEntityType.rigidBody,
        metadata: {'shape': 'box', 'width': 1.0, 'height': 1.0},
      );

      // 模拟 1 秒的自由落体 (dt = 1.0)
      // 注意：为了精确，我们分 10 步，每步 0.1 秒
      MechanicsState currentState = initialState;
      for (int i = 0; i < 10; i++) {
        final input = MechanicsInput(
          timestamp: i * 0.1,
          dt: 0.1,
          entities: [currentState],
          experimentParams: {'gravity': 9.8},
        );
        final result = solver.solve(input);
        currentState = result.newStates.first;
      }

      // 验证速度 v = gt = 9.8 * 1.0 = 9.8
      expect(currentState.velocity.dy, closeTo(9.8, 0.1));
      // 验证位置 y = 0.5 * g * t^2 = 4.9 (解析解)
      // 但由于离散积分 (Euler integration)，10步 dt=0.1 的结果是 5.39
      expect(currentState.position.dy, closeTo(5.39, 0.1));
    });

    test('Collision test (Bounce with restitution)', () {
      // 两个物体相向运动
      final box1 = MechanicsState(
        entityId: 'box1',
        position: const Offset(-5, 0),
        velocity: const Offset(2, 0),
        acceleration: Offset.zero,
        mass: 1.0,
        entityType: MechanicsEntityType.rigidBody,
        metadata: {
          'shape': 'box', 
          'width': 1.0, 
          'height': 1.0,
          'restitution': 1.0, // 完全弹性碰撞
          'friction': 0.0,
        },
      );

      final box2 = MechanicsState(
        entityId: 'box2',
        position: const Offset(5, 0),
        velocity: const Offset(-2, 0),
        acceleration: Offset.zero,
        mass: 1.0,
        entityType: MechanicsEntityType.rigidBody,
        metadata: {
          'shape': 'box', 
          'width': 1.0, 
          'height': 1.0,
          'restitution': 1.0, // 完全弹性碰撞
          'friction': 0.0,
        },
      );

      // 模拟 5 秒，足够它们相撞并反弹
      // 初始距离 10，相对速度 4，预计 2.5 秒时相撞
      List<MechanicsState> currentStates = [box1, box2];
      for (int i = 0; i < 50; i++) {
        final input = MechanicsInput(
          timestamp: i * 0.1,
          dt: 0.1,
          entities: currentStates,
          experimentParams: {'gravity': 0.0}, // 关闭重力
        );
        final result = solver.solve(input);
        currentStates = result.newStates;
      }

      final finalBox1 = currentStates.firstWhere((s) => s.entityId == 'box1');
      final finalBox2 = currentStates.firstWhere((s) => s.entityId == 'box2');

      // 验证反弹：速度方向应该反转
      expect(finalBox1.velocity.dx, closeTo(-2.0, 0.1));
      expect(finalBox2.velocity.dx, closeTo(2.0, 0.1));
      
      // 验证没有穿透：它们的位置应该在相反的方向
      expect(finalBox1.position.dx, lessThan(0));
      expect(finalBox2.position.dx, greaterThan(0));
    });

    test('Lifecycle test (Reset clears world)', () {
      final box1 = MechanicsState.atRest(
        entityId: 'box1',
        position: const Offset(0, 0),
        mass: 1.0,
        entityType: MechanicsEntityType.rigidBody,
      );

      // 1. 添加一个物体并步进
      final input1 = MechanicsInput(
        timestamp: 0.0,
        dt: 0.1,
        entities: [box1],
      );
      solver.solve(input1);

      // 2. 重置求解器
      solver.reset();

      // 3. 添加一个新物体（同位置），如果没有重置干净，可能会发生碰撞
      final box2 = MechanicsState.atRest(
        entityId: 'box2',
        position: const Offset(0, 0),
        mass: 1.0,
        entityType: MechanicsEntityType.rigidBody,
      );

      final input2 = MechanicsInput(
        timestamp: 0.0,
        dt: 0.1,
        entities: [box2],
        experimentParams: {'gravity': 0.0},
      );
      
      final result = solver.solve(input2);
      final finalBox2 = result.newStates.first;

      // 如果重置成功，box2 不会受到 box1 的影响（不会因为重叠而产生巨大的排斥力）
      expect(finalBox2.velocity.dx, closeTo(0.0, 0.001));
      expect(finalBox2.velocity.dy, closeTo(0.0, 0.001));
    });
  });
}
