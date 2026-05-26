/// Optics domain — entry point implementing IDomain v2.
library;

import 'package:flutter/widgets.dart';

import '../../core/contracts/base_domain.dart';
import '../../core/ecs/ecs_index.dart';
import '../../core/factory/component_constructor_registry.dart';
import 'canvas/optics_canvas.dart';
import 'ecs/factory/optics_component_constructors.dart';
import 'ecs/optics_systems.dart';

class OpticsDomain extends BaseDomain {
  @override
  String get name => 'optics';

  @override
  void registerConstructors(ComponentConstructorRegistry registry) {
    registerOpticsComponentConstructors(registry);
  }

  @override
  List<EcsSystem> buildSystems(EcsWorld world) {
    return [
      RayEmitSystem(),
      RayIntersectionSystem(),
      OpticsResultWriteSystem(),
    ];
  }

  @override
  Widget buildCanvas(BuildContext context, EcsWorld world) {
    return OpticsCanvas(world: world);
  }
}
