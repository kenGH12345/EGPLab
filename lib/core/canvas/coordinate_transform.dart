/// Coordinate transform utilities for physics-to-canvas space mapping.
///
/// Physics Y grows upward; canvas Y grows downward. This utility provides
/// pure static functions to convert between the two coordinate systems and
/// compute common entity positions (submerged bodies, bottom-resting bodies).
///
/// Design: private constructor + static-only methods (non-instantiable).
library;

class CoordinateTransform {
  CoordinateTransform._();

  /// Convert a physics Y value to canvas Y.
  ///
  /// Physics Y=0 maps to [canvasOriginY] on screen. Positive physics Y
  /// (upward) decreases canvas Y.
  static double physicsToCanvasY({
    required double physicsY,
    required double canvasOriginY,
    required double pixelsPerMeter,
  }) =>
      canvasOriginY - physicsY * pixelsPerMeter;

  /// Convert a canvas Y value back to physics Y.
  static double canvasToPhysicsY({
    required double canvasY,
    required double canvasOriginY,
    required double pixelsPerMeter,
  }) =>
      (canvasOriginY - canvasY) / pixelsPerMeter;

  /// Compute the canvas Y for a partially-submerged body.
  ///
  /// The body's top edge sits above the water surface by the unsubmerged
  /// portion: `unsubmergedHeight = bodyHeight * (1 - submergedFraction)`.
  static double submergedEntityY({
    required double waterSurfaceY,
    required double bodyHeight,
    required double submergedFraction,
  }) {
    final fraction = submergedFraction.clamp(0.0, 1.0);
    final unsubmergedHeight = bodyHeight * (1 - fraction);
    return waterSurfaceY - unsubmergedHeight;
  }

  /// Compute the canvas Y for a body resting on the container bottom.
  ///
  /// The body's bottom edge sits [padding] pixels above [containerBottomY].
  static double bottomRestY({
    required double containerBottomY,
    required double bodyHeight,
    required double padding,
  }) =>
      containerBottomY - bodyHeight - padding;
}
