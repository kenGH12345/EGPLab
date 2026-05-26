import 'ecs_component.dart';

/// Canvas 2D position — universal spatial coordinate for any renderable entity.
///
/// Domain-agnostic. Used across circuit / buoyancy / optics / ... domains.
/// Origin is top-left of the canvas; x grows rightward, y grows downward.
class PositionComponent extends IEcsComponent {
  /// Horizontal coordinate in pixels.
  final double x;

  /// Vertical coordinate in pixels.
  final double y;

  const PositionComponent({required this.x, required this.y});
}

/// Visual description — generic rendering metadata for any domain.
///
/// Defines geometry, icon and color for an entity; does NOT encode physics.
/// Renderers interpret these fields to paint the entity on a Flutter canvas.
class VisualComponent extends IEcsComponent {
  /// Geometry shape (rectangle / circle / triangle / etc.).
  final String shape;

  /// Flutter Material icon name (e.g. battery_full / lightbulb). Null = pure shape.
  final String? icon;

  /// Primary color name (e.g. amber / blue). Renderer resolves to a concrete Color.
  final String? primaryColor;

  /// Rendering width in pixels.
  final double width;

  /// Rendering height in pixels.
  final double height;

  const VisualComponent({
    required this.shape,
    this.icon,
    this.primaryColor,
    this.width = 64.0,
    this.height = 64.0,
  });
}
