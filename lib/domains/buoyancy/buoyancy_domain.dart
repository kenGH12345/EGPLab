/// Buoyancy domain — entry point implementing IDomain v2.
library;

import 'package:flutter/widgets.dart';

import '../../core/contracts/base_domain.dart';
import '../../core/ecs/ecs_index.dart';
import '../../core/factory/component_constructor_registry.dart';
import 'canvas/buoyancy_canvas.dart';
import 'ecs/buoyancy_components.dart';
import 'ecs/buoyancy_systems.dart';
import 'ecs/factory/buoyancy_component_constructors.dart';

class BuoyancyDomain extends BaseDomain {
  @override
  String get name => 'buoyancy';

  @override
  void registerConstructors(ComponentConstructorRegistry registry) {
    registerBuoyancyComponentConstructors(registry);
  }

  @override
  List<EcsSystem> buildSystems(EcsWorld world) {
    return [
      BuoyancyEquilibriumSystem(),
      BuoyancyResultWriteSystem(),
      // Enable Forge2D physics backend for real collision detection
      // and rigid-body dynamics (body-body stacking, real friction).
      BuoyancyDynamicsSystem(useForge2D: true),
    ];
  }

  @override
  void setupSystems(EcsWorld world) {
    super.setupSystems(world);
    // Register scene geometry as a Resource so that
    // BuoyancyResultWriteSystem can compute render coordinates.
    final w = world as EcsResourceWorld;
    w.setResource<BuoyancySceneConfig>(const BuoyancySceneConfig());
  }

  @override
  Widget buildCanvas(BuildContext context, EcsWorld world) {
    return BuoyancyCanvas(world: world);
  }
}
