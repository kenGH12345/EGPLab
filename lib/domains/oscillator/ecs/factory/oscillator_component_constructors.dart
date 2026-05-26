/// Register oscillator domain ECS component constructors into the shared
/// global ComponentConstructorRegistry singleton.
library;

import '../../../../core/factory/component_constructor_registry.dart';
import '../oscillator_components.dart';

void registerOscillatorComponentConstructors(
    ComponentConstructorRegistry registry) {
  registry.register('SpringParamsComponent', (p) {
    return SpringParamsComponent(
      k: _asDouble(p['k'], 10.0),
      m: _asDouble(p['m'], 1.0),
      x0: _asDouble(p['x0'], 0.1),
      v0: _asDouble(p['v0'], 0.0),
      integratorType: p['integratorType'] as String? ?? 'rk4',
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
