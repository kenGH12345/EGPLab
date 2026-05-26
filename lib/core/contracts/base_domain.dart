import 'package:flutter/widgets.dart';

import '../ecs/ecs_index.dart';
import '../factory/component_constructor_registry.dart';
import '../factory/declarative_factory.dart';
import '../factory/component_type_registry.dart';
import 'domain.dart';

abstract class BaseDomain implements IDomain {
  EcsSystemDriver? _driver;
  late final IComponentRegistry _componentRegistry;

  BaseDomain() {
    final registry = ComponentConstructorRegistry.instance;
    registerConstructors(registry);
    _componentRegistry = SharedComponentIndex(
      DeclarativeFactory.instance.registry,
    ) as IComponentRegistry;
  }

  void registerConstructors(ComponentConstructorRegistry registry) {}

  List<EcsSystem> buildSystems(EcsWorld world);

  @override
  IComponentRegistry get componentRegistry => _componentRegistry;

  @override
  IDomainAnalyzer? get analyzer => null;

  @override
  void setupSystems(EcsWorld world) {
    _driver = EcsSystemDriver(world: world, systems: buildSystems(world));
  }

  @override
  EcsSystemDriver get driver {
    final d = _driver;
    if (d == null) {
      throw StateError('$name.setupSystems(world) must run first.');
    }
    return d;
  }

  @override
  void preTick(EcsWorld world) {}

  @override
  void postTick(EcsWorld world) {}

  @override
  Widget buildCanvas(BuildContext context, EcsWorld world);
}
