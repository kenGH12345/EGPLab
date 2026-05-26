// ignore_for_file: unused_field

import 'package:forge2d/forge2d.dart';

/// 通用物理碰撞监听器
///
/// 为 Forge2D [World] 提供可插拔的碰撞回调机制。
/// 各实验域（浮力、杠杆等）可以注册自己的回调来处理特定的碰撞事件，
/// 而无需为每个域创建单独的 ContactListener 子类。
///
/// 使用示例：
/// ```dart
/// final listener = PhysicsContactListener(
///   onBeginContact: (contact) => print('Contact began: ${contact.bodyA.userData}'),
///   onPostSolve: (contact, impulse) => recordImpulse(impact),
/// );
/// world.setContactListener(listener);
/// ```
///
/// 设计要点：
/// - 所有回调均为可选（null-safe），未设置的回调会被安全跳过
/// - [Contact] 和 [ContactImpulse] 是 Forge2D 原生类型，直接透传
/// - 回调在 Forge2D 的 stepDt 中同步调用，请注意性能
class PhysicsContactListener extends ContactListener {
  /// 两个 fixture 开始接触时调用
  final void Function(Contact contact)? onBeginContact;

  /// 两个 fixture 结束接触时调用
  final void Function(Contact contact)? onEndContact;

  /// 接触被更新前调用，可在此修改接触的流形（如禁用接触）
  final void Function(Contact contact, Manifold oldManifold)? onPreSolve;

  /// 求解器处理完接触后调用，可获取碰撞冲量
  final void Function(Contact contact, ContactImpulse impulse)? onPostSolve;

  /// 创建通用碰撞监听器
  ///
  /// 所有回调均为可选。未提供的回调会被安全忽略。
  PhysicsContactListener({
    this.onBeginContact,
    this.onEndContact,
    this.onPreSolve,
    this.onPostSolve,
  });

  @override
  void beginContact(Contact contact) {
    super.beginContact(contact);
    onBeginContact?.call(contact);
  }

  @override
  void endContact(Contact contact) {
    super.endContact(contact);
    onEndContact?.call(contact);
  }

  @override
  void preSolve(Contact contact, Manifold oldManifold) {
    super.preSolve(contact, oldManifold);
    onPreSolve?.call(contact, oldManifold);
  }

  @override
  void postSolve(Contact contact, ContactImpulse impulse) {
    super.postSolve(contact, impulse);
    onPostSolve?.call(contact, impulse);
  }
}

/// 碰撞事件数据的不可变快照
///
/// 用于在 Forge2D 回调上下文中捕获碰撞信息，以便后续在 ECS 系统中处理。
/// 因为 Forge2D 可能池化 [Contact] 和 [ContactImpulse] 对象，
/// 所以需要在回调中立即提取所需数据并存储为快照。
class ContactEventSnapshot {
  /// 碰撞中的两个实体的 ID（从 body.userData['entityId'] 提取）
  final String? entityIdA;
  final String? entityIdB;

  /// 碰撞法线冲量（normal impulses），与流形点一一对应
  final List<double> normalImpulses;

  /// 碰撞切线冲量（tangent impulses），与流形点一一对应
  final List<double> tangentImpulses;

  /// 流形点数量（接触点数量）
  final int pointCount;

  /// 事件发生的时间戳（物理帧）
  final int frameStamp;

  ContactEventSnapshot({
    required this.entityIdA,
    required this.entityIdB,
    required this.normalImpulses,
    required this.tangentImpulses,
    required this.pointCount,
    required this.frameStamp,
  });

  /// 从 Forge2D Contact 和 ContactImpulse 创建快照
  ///
  /// 安全地提取所需数据，避免因 Forge2D 对象池化导致的数据失效。
  factory ContactEventSnapshot.fromContact(
    Contact contact,
    ContactImpulse? impulse, {
    int frameStamp = 0,
  }) {
    // 提取实体 ID（假设 userData 是 Map 且包含 'entityId'）
    String? getId(Body body) {
      final data = body.userData;
      if (data is Map) return data['entityId'] as String?;
      return null;
    }

    final idA = getId(contact.bodyA);
    final idB = getId(contact.bodyB);

    // 提取冲量数据（ContactImpulse 使用 Float64List）
    final normalImps = <double>[];
    final tangentImps = <double>[];
    if (impulse != null) {
      for (var i = 0; i < impulse.count; i++) {
        normalImps.add(impulse.normalImpulses[i]);
        tangentImps.add(impulse.tangentImpulses[i]);
      }
    }

    return ContactEventSnapshot(
      entityIdA: idA,
      entityIdB: idB,
      normalImpulses: normalImps,
      tangentImpulses: tangentImps,
      pointCount: contact.manifold.pointCount,
      frameStamp: frameStamp,
    );
  }

  @override
  String toString() {
    return 'ContactEventSnapshot('
        'entities: [$entityIdA, $entityIdB], '
        'points: $pointCount, '
        'normalImpulses: $normalImpulses, '
        'frame: $frameStamp)';
  }
}
