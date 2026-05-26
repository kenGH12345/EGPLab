/// Register buoyancy domain ECS component constructors into the shared
/// global ComponentConstructorRegistry singleton.
///
/// Rule of Three: with optics joining shortly the singleton becomes used by
/// 3 domains; at that point it should be lifted from
/// `lib/core/factory/component_constructor_registry.dart`
/// into `lib/core/ecs/factory/`. Until then the physical location lags the
/// semantic ownership — accepted technical debt per architecture §11.3.4.
library;

import '../../../../core/factory/component_constructor_registry.dart';
import '../buoyancy_components.dart';

void registerBuoyancyComponentConstructors(
  ComponentConstructorRegistry registry,
) {
  registry.register('FluidComponent', (p) {
    return FluidComponent(
      density: _asDouble(p['density'], 1000.0), // Source: physics.json buoyancy.constants water_density
      gravity: _asDouble(p['gravity'], 9.8),    // Source: physics.json buoyancy.constants g_acceleration
    );
  });

  registry.register('BuoyantBodyComponent', (p) {
    final mass = _asDouble(p['mass'], 1.0);
    final volume = _asDouble(p['volume'], 0.001);
    final density = _asDouble(p['density'], mass / volume);
    // ignore: deprecated_member_use_from_same_package
    final submergence = p['submergence']?.toString() ?? 'full';
    return BuoyantBodyComponent(
      density: density,
      mass: mass,
      volume: volume,
      // ignore: deprecated_member_use
      submergence: submergence,
    );
  });
}

double _asDouble(dynamic v, double fallback) {
  if (v is num) return v.toDouble();
  if (v is String) {
    final parsed = double.tryParse(v.trim());
    if (parsed != null) return parsed;
  }
  return fallback;
}
