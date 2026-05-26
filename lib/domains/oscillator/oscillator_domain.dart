/// Oscillator domain — entry point implementing BaseDomain.
///
/// Models a spring-mass oscillator: F = -kx, integrated with
/// Euler or RK4 via the core Integrator interface.
library;

import 'package:flutter/widgets.dart';

import '../../core/contracts/base_domain.dart';
import '../../core/ecs/ecs_index.dart';
import '../../core/factory/component_constructor_registry.dart';
import 'canvas/oscillator_canvas.dart';
import 'ecs/oscillator_systems.dart';
import 'ecs/factory/oscillator_component_constructors.dart';

class OscillatorDomain extends BaseDomain {
  @override
  String get name => 'oscillator';

  @override
  void registerConstructors(ComponentConstructorRegistry registry) {
    registerOscillatorComponentConstructors(registry);
  }

  @override
  List<EcsSystem> buildSystems(EcsWorld world) {
    return [
      OscillatorDynamicsSystem(),
      OscillatorResultWriteSystem(),
    ];
  }

  @override
  void setupSystems(EcsWorld world) {
    super.setupSystems(world);
    // Register scene geometry as a Resource so that
    // OscillatorResultWriteSystem can compute render coordinates.
    final w = world as EcsResourceWorld;
    w.setResource<OscillatorSceneConfig>(const OscillatorSceneConfig());
  }

  @override
  Widget buildCanvas(BuildContext context, EcsWorld world) {
    return OscillatorCanvas(world: world);
  }
}
