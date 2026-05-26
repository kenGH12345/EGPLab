import 'dart:ui' as ui;
import 'package:forge2d/forge2d.dart';
import '../../mechanics/mechanics_state.dart';
import '../../mechanics/mechanics_entity_type.dart';
import 'forge2d_shape_builder.dart';

/// Forge2D 实体映射器
/// 
/// 负责维护 ECS `MechanicsState` 与 Forge2D `Body` 之间的双向状态同步。
class Forge2DBodyMapper {
  final Map<String, Body> _bodyMap = {};

  /// 将 ECS 状态同步到 Forge2D World
  void syncInputToWorld(World world, List<MechanicsState> states) {
    final currentEntityIds = <String>{};

    for (final state in states) {
      currentEntityIds.add(state.entityId);

      if (!_bodyMap.containsKey(state.entityId)) {
        // 1. 首次出现的实体，创建 Body
        _createBody(world, state);
      } else {
        // 2. 已存在的实体，同步状态 (如强制拖拽位置、速度突变)
        _updateBody(state);
      }
    }

    // 3. 消失的实体，从 World 中销毁
    final idsToRemove = _bodyMap.keys.where((id) => !currentEntityIds.contains(id)).toList();
    for (final id in idsToRemove) {
      final body = _bodyMap.remove(id);
      if (body != null) {
        world.destroyBody(body);
      }
    }
  }

  /// 从 Forge2D World 提取结果，生成新的 ECS 状态
  List<MechanicsState> extractResultFromWorld(List<MechanicsState> previousStates, double dt) {
    return previousStates.map((state) {
      final body = _bodyMap[state.entityId];
      if (body == null || !state.isActive) {
        return state;
      }

      // 计算加速度 (a = (v - v0) / dt)
      // 注意：Forge2D 不直接暴露加速度，需要通过速度差计算
      final currentVelocity = body.linearVelocity;
      final previousVelocity = Vector2(state.velocity.dx, state.velocity.dy);
      
      Vector2 acceleration = Vector2.zero();
      if (dt > 0) {
        acceleration = (currentVelocity.clone()..sub(previousVelocity))..scale(1 / dt);
      }

      return state.copyWith(
        position: _toOffset(body.position),
        velocity: _toOffset(body.linearVelocity),
        acceleration: _toOffset(acceleration),
        angle: body.angle,
        angularVelocity: body.angularVelocity,
      );
    }).toList();
  }

  /// 清理所有映射
  void clear() {
    _bodyMap.clear();
  }

  void _createBody(World world, MechanicsState state) {
    final bodyDef = BodyDef()
      ..position = _toVector2(state.position)
      ..angle = state.angle
      ..linearVelocity = _toVector2(state.velocity)
      ..angularVelocity = state.angularVelocity
      ..type = _mapBodyType(state.entityType)
      ..userData = {'entityId': state.entityId, 'entityType': state.entityType, ...state.metadata}; // 绑定 ID 和元数据

    final body = world.createBody(bodyDef);
    
    // 构建并附加 Fixture
    final fixtureDef = Forge2DShapeBuilder.buildFixtureDef(state.metadata);
    body.createFixture(fixtureDef);

    // 如果指定了质量，且不是静态物体，则覆盖计算出的质量
    // Forge2D 默认通过 density * area 计算质量。如果 ECS 强制指定了 mass，我们需要调整
    if (state.mass > 0 && state.entityType == MechanicsEntityType.rigidBody) {
      final massData = body.getMassData();
      if (massData.mass > 0) {
        // 按比例缩放转动惯量
        massData.I = massData.I * (state.mass / massData.mass);
      } else {
        // 如果原质量为0，给一个默认的转动惯量
        massData.I = state.mass * 0.1;
      }
      massData.mass = state.mass;
      body.setMassData(massData);
    }

    _bodyMap[state.entityId] = body;
  }

  void _updateBody(MechanicsState state) {
    final body = _bodyMap[state.entityId]!;
    
    // 检查位置是否被外部强制修改 (例如拖拽)
    // 允许一定的浮点数误差
    final currentPos = _toVector2(state.position);
    if (_distanceSquared(body.position, currentPos) > 0.0001 || 
        (body.angle - state.angle).abs() > 0.001) {
      body.setTransform(currentPos, state.angle);
    }

    // 检查速度是否被外部强制修改
    final currentVel = _toVector2(state.velocity);
    if (_distanceSquared(body.linearVelocity, currentVel) > 0.0001) {
      body.linearVelocity.setFrom(currentVel);
    }
    
    if ((body.angularVelocity - state.angularVelocity).abs() > 0.001) {
      body.angularVelocity = state.angularVelocity;
    }

    // 同步激活状态
    body.setActive(state.isActive);
  }

  BodyType _mapBodyType(MechanicsEntityType type) {
    switch (type) {
      case MechanicsEntityType.container:
        return BodyType.static;
      case MechanicsEntityType.rigidBody:
      default:
        return BodyType.dynamic;
    }
  }

  Vector2 _toVector2(ui.Offset offset) {
    return Vector2(offset.dx, offset.dy);
  }

  ui.Offset _toOffset(Vector2 vector) {
    return ui.Offset(vector.x, vector.y);
  }

  double _distanceSquared(Vector2 a, Vector2 b) {
    final dx = a.x - b.x;
    final dy = a.y - b.y;
    return dx * dx + dy * dy;
  }
}
