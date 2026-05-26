/// Lever domain — entry point implementing IDomain v2.
///
/// Architecture decisions (architecture §12):
/// - Two-system pipeline: LeverEquilibriumSystem (solver) +
///   LeverResultWriteSystem (postProcess). Justified by three-axis matrix 2.
/// - Does NOT mix in ConnectionConsumer (matrix 4 decision): a lever has
///   no "wires" — weights are spatial anchors, not connections. Forcing
///   the mixin would create zero-use glue code (ISP violation).
/// - Reuses the global ComponentConstructorRegistry singleton, joining
///   circuit and buoyancy as the third domain. Triggers Rule of Three for
///   lifting the registry to core, but the lift itself is a separate
///   refactor (architecture §11.3.4).
library;

import 'package:flutter/widgets.dart';

import '../../core/contracts/base_domain.dart';
import '../../core/ecs/ecs_index.dart';
import '../../core/factory/component_constructor_registry.dart';
import 'canvas/lever_canvas.dart';
import 'ecs/factory/lever_component_constructors.dart';
import 'ecs/lever_systems.dart';

class LeverDomain extends BaseDomain {
  @override
  String get name => 'lever';

  @override
  void registerConstructors(ComponentConstructorRegistry registry) {
    registerLeverComponentConstructors(registry);
  }

  @override
  List<EcsSystem> buildSystems(EcsWorld world) {
    final w = world as EcsResourceWorld;
    w.setResource<LeverSceneConfig>(const LeverSceneConfig());
    return [LeverEquilibriumSystem(), LeverResultWriteSystem()];
  }

  @override
  Widget buildCanvas(BuildContext context, EcsWorld world) {
    return LeverCanvas(world: world);
  }
}
