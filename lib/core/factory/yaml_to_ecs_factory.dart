import '../ecs/ecs_world.dart';
import 'declarative_factory.dart';

/// YAML configuration to ECS entity factory.
///
/// Delegates to [DeclarativeFactory]: the YAML kind is treated as the registry
/// key and props are treated as declarative component attributes.
class YamlToEcsFactory {
  final EcsWorld _world;
  final DeclarativeFactory _factory;

  YamlToEcsFactory(this._world, {DeclarativeFactory? factory})
    : _factory = factory ?? DeclarativeFactory.instance;

  int createFromYaml(
    String kind,
    Map<String, dynamic> yaml, {
    double x = 0,
    double y = 0,
  }) {
    return _factory.create(_world, kind, yaml, x: x, y: y);
  }
}
