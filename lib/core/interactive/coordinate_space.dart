import 'dart:math' as math;
import 'package:flutter/painting.dart';

/// Defines a coordinate transformation between screen space (from GestureDetector)
/// and a domain's local coordinate space (where hitBoxes are defined).
///
/// Each domain's Canvas can declare which CoordinateSpace it uses;
/// GestureRouter automatically applies the inverse transform before hit testing.
abstract interface class CoordinateSpace {
  /// Human-readable name for debugging and logging.
  String get name;

  /// Transforms a screen-space point into this coordinate space.
  Offset screenToSpace(Offset screen);

  /// Transforms a local-space hitBox back into screen space.
  /// Used to draw interaction highlight frames.
  Rect spaceToScreen(Rect local);

  /// Hit test within this coordinate space.
  /// Default implementation uses Rect.contains.
  bool hitTest(Offset pointInSpace, Rect hitBox) => hitBox.contains(pointInSpace);
}

/// Screen coordinate space — default identity transform.
class ScreenCoordinateSpace implements CoordinateSpace {
  const ScreenCoordinateSpace();

  @override
  String get name => 'screen';

  @override
  Offset screenToSpace(Offset s) => s;

  @override
  Rect spaceToScreen(Rect r) => r;

  @override
  bool hitTest(Offset pointInSpace, Rect hitBox) => hitBox.contains(pointInSpace);
}

/// Rotated coordinate space — for domains like lever where the scene is tilted.
///
/// [pivotScreen] is the rotation center in screen coordinates.
/// [tiltRadians] is the clockwise tilt angle applied by the domain's painter.
/// screen→space applies the inverse rotation (-tiltRadians).
class RotatedCoordinateSpace implements CoordinateSpace {
  final Offset pivotScreen;
  final double tiltRadians;

  const RotatedCoordinateSpace({
    required this.pivotScreen,
    required this.tiltRadians,
  });

  @override
  String get name => 'rotated(${tiltRadians.toStringAsFixed(3)} rad)';

  @override
  Offset screenToSpace(Offset s) {
    // Short-circuit: avoid floating point drift at near-zero angles.
    if (tiltRadians.abs() < 1e-6) return s;

    final dx = s.dx - pivotScreen.dx;
    final dy = s.dy - pivotScreen.dy;
    final cos = math.cos(-tiltRadians);
    final sin = math.sin(-tiltRadians);
    return Offset(
      dx * cos - dy * sin + pivotScreen.dx,
      dx * sin + dy * cos + pivotScreen.dy,
    );
  }

  @override
  Rect spaceToScreen(Rect r) {
    if (tiltRadians.abs() < 1e-6) return r;

    final corners = [
      r.topLeft,
      r.topRight,
      r.bottomRight,
      r.bottomLeft,
    ];
    final screenCorners = corners.map(_rotatePoint);
    final xs = screenCorners.map((p) => p.dx);
    final ys = screenCorners.map((p) => p.dy);
    return Rect.fromLTRB(
      _min(xs),
      _min(ys),
      _max(xs),
      _max(ys),
    );
  }

  @override
  bool hitTest(Offset pointInSpace, Rect hitBox) => hitBox.contains(pointInSpace);

  Offset _rotatePoint(Offset p) {
    final dx = p.dx - pivotScreen.dx;
    final dy = p.dy - pivotScreen.dy;
    final cos = math.cos(tiltRadians);
    final sin = math.sin(tiltRadians);
    return Offset(
      dx * cos - dy * sin + pivotScreen.dx,
      dx * sin + dy * cos + pivotScreen.dy,
    );
  }
}

double _min(Iterable<double> values) =>
    values.reduce((a, b) => a < b ? a : b);

double _max(Iterable<double> values) =>
    values.reduce((a, b) => a > b ? a : b);
