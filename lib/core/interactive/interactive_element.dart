import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'element_id.dart';
import 'element_role.dart';
import 'gesture_kind.dart';

/// Complete declaration of a single interactive element.
/// Canvas/GestureRouter consumes this to perform hit testing and route events.
@immutable
class InteractiveElement {
  final ElementId id;
  final Rect hitBox;
  final Set<GestureKind> supportedGestures;
  final ElementRole role;
  final Map<String, Object?> metadata;

  const InteractiveElement({
    required this.id,
    required this.hitBox,
    required this.supportedGestures,
    required this.role,
    this.metadata = const {},
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is InteractiveElement &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() =>
      'InteractiveElement($id, role=${role.name}, gestures=${supportedGestures.map((g) => g.name).join('|')}, hitBox=$hitBox)';
}
