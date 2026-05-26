/// Register lever domain ECS component constructors into the shared global
/// ComponentConstructorRegistry singleton, so YAML loader can build
/// LeverBeamComponent and WeightComponent declaratively.
///
/// Note: this is the third domain joining the shared core factory registry
/// after circuit and buoyancy, which confirms the Rule-of-Three threshold for
/// keeping constructor registration in `lib/core/factory/`.
library;

import '../../../../core/factory/component_constructor_registry.dart';
import '../lever_components.dart';

void registerLeverComponentConstructors(ComponentConstructorRegistry registry) {
  registry.register('LeverBeamComponent', (p) {
    return LeverBeamComponent(
      length: _asDouble(p['length'], 1.0),
      pivotX: _asDouble(p['pivotX'], 0.5),
    );
  });

  registry.register('WeightComponent', (p) {
    return WeightComponent(
      mass: _asDouble(p['mass'], 1.0),
      anchorX: _asDouble(p['anchorX'], 0.5),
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
