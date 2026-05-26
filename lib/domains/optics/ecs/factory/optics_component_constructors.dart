/// Register optics domain ECS component constructors into the shared
/// global ComponentConstructorRegistry singleton.
library;

import '../../../../core/factory/component_constructor_registry.dart';
import '../optics_components.dart';

void registerOpticsComponentConstructors(
  ComponentConstructorRegistry registry,
) {
  registry.register('LightSourceComponent', (p) {
    return LightSourceComponent(
      directionDeg: _asDouble(p['directionDeg'], 0.0),
      maxDistance: _asDouble(p['maxDistance'], 800.0),
    );
  });

  registry.register('MirrorComponent', (p) {
    return MirrorComponent(
      x1: _asDouble(p['x1'], 0.0),
      y1: _asDouble(p['y1'], 0.0),
      x2: _asDouble(p['x2'], 100.0),
      y2: _asDouble(p['y2'], 0.0),
    );
  });

  registry.register('RefractiveSurfaceComponent', (p) {
    return RefractiveSurfaceComponent(
      x1: _asDouble(p['x1'], 0.0),
      y1: _asDouble(p['y1'], 0.0),
      x2: _asDouble(p['x2'], 100.0),
      y2: _asDouble(p['y2'], 0.0),
      refractiveIndex: _asDouble(p['refractiveIndex'], 1.33), // Source: physics.json optics.constants n_water
    );
  });

  registry.register('ScreenComponent', (p) {
    return ScreenComponent(
      x1: _asDouble(p['x1'], 0.0),
      y1: _asDouble(p['y1'], 0.0),
      x2: _asDouble(p['x2'], 100.0),
      y2: _asDouble(p['y2'], 0.0),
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
