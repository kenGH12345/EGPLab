typedef Derivative = List<double> Function(double t, List<double> state);

abstract interface class Integrator {
  List<double> step({
    required double t,
    required List<double> state,
    required double dt,
    required Derivative derivative,
  });
}

final class EulerIntegrator implements Integrator {
  const EulerIntegrator();

  @override
  List<double> step({
    required double t,
    required List<double> state,
    required double dt,
    required Derivative derivative,
  }) {
    _validateDt(dt);
    final k1 = derivative(t, List<double>.unmodifiable(state));
    _validateDerivativeLength(state, k1);

    return List<double>.generate(
      state.length,
      (i) => state[i] + dt * k1[i],
      growable: false,
    );
  }
}

final class Rk4Integrator implements Integrator {
  const Rk4Integrator();

  @override
  List<double> step({
    required double t,
    required List<double> state,
    required double dt,
    required Derivative derivative,
  }) {
    _validateDt(dt);

    final y0 = List<double>.unmodifiable(state);
    final k1 = derivative(t, y0);
    _validateDerivativeLength(state, k1);

    final yK2 = _offsetState(state, k1, dt / 2.0);
    final k2 = derivative(t + dt / 2.0, yK2);
    _validateDerivativeLength(state, k2);

    final yK3 = _offsetState(state, k2, dt / 2.0);
    final k3 = derivative(t + dt / 2.0, yK3);
    _validateDerivativeLength(state, k3);

    final yK4 = _offsetState(state, k3, dt);
    final k4 = derivative(t + dt, yK4);
    _validateDerivativeLength(state, k4);

    return List<double>.generate(
      state.length,
      (i) => state[i] + dt * (k1[i] + 2 * k2[i] + 2 * k3[i] + k4[i]) / 6.0,
      growable: false,
    );
  }
}

List<double> _offsetState(
  List<double> state,
  List<double> derivative,
  double scale,
) {
  return List<double>.generate(
    state.length,
    (i) => state[i] + scale * derivative[i],
    growable: false,
  );
}

void _validateDt(double dt) {
  if (!dt.isFinite || dt < 0) {
    throw ArgumentError.value(dt, 'dt', 'must be finite and non-negative');
  }
}

void _validateDerivativeLength(List<double> state, List<double> derivative) {
  if (derivative.length != state.length) {
    throw ArgumentError.value(
      derivative.length,
      'derivative',
      'length must match state length ${state.length}',
    );
  }
}
