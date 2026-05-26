import 'ecs_world.dart';
import 'ecs_system.dart';

/// ECS World with resource support.
///
/// Extends [EcsWorld] with [EcsResource] mixin to enable global data storage
/// that Systems can read/write without coupling to each other.
///
/// Example:
/// ```dart
/// final world = EcsResourceWorld();
/// world.setResource(SolveResultResource(voltages: [...]));
/// final result = world.getResource<SolveResultResource>();
/// ```
class EcsResourceWorld extends EcsWorld with EcsResource {}
