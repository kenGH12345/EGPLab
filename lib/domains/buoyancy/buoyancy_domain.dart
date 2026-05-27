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
      // Use logic-based dynamics (verified working for sinking/floating).
      // Forge2D backend is temporarily disabled due to sinking regression
      // (objects don't sink when ρ_body > ρ_fluid).
      // TODO: Fix Forge2D backend and re-enable after verification.
      BuoyancyDynamicsSystem(useForge2D: false),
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
