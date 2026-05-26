import 'package:flutter/foundation.dart';
import 'element_role.dart';
import 'gesture_kind.dart';

/// Composite key for handler registry lookup.
/// [role] — optional role filter; null matches any role (generic fallback).
/// [gesture] — the gesture kind to handle.
@immutable
class HandlerKey {
  final ElementRole? role;
  final GestureKind gesture;

  const HandlerKey({this.role, required this.gesture});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HandlerKey &&
          runtimeType == other.runtimeType &&
          role == other.role &&
          gesture == other.gesture;

  @override
  int get hashCode => Object.hash(role, gesture);

  @override
  String toString() => 'HandlerKey(role=${role?.name ?? "*"}, gesture=${gesture.name})';
}
