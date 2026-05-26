/// Deterministic fixed-step simulation clock.
///
/// The clock converts elapsed wall-clock duration into one or more fixed
/// simulation steps. It does not own timers, Flutter bindings, worlds, or
/// system drivers.
final class SimulationClock {
  SimulationClock({this.fixedStep = const Duration(milliseconds: 16)}) {
    if (fixedStep <= Duration.zero) {
      throw ArgumentError.value(
        fixedStep,
        'fixedStep',
        'must be greater than Duration.zero',
      );
    }
  }

  final Duration fixedStep;

  Duration _accumulated = Duration.zero;

  double get fixedStepSeconds =>
      fixedStep.inMicroseconds / Duration.microsecondsPerSecond;

  Duration get accumulated => _accumulated;

  int accumulate(Duration elapsed) {
    _validateElapsed(elapsed);
    _accumulated += elapsed;
    return _accumulated.inMicroseconds ~/ fixedStep.inMicroseconds;
  }

  List<double> consumeFixedSteps(Duration elapsed) {
    final stepCount = accumulate(elapsed);
    if (stepCount == 0) return const [];

    _accumulated -= fixedStep * stepCount;
    return List<double>.filled(stepCount, fixedStepSeconds, growable: false);
  }

  void reset() {
    _accumulated = Duration.zero;
  }

  void _validateElapsed(Duration elapsed) {
    if (elapsed < Duration.zero) {
      throw ArgumentError.value(elapsed, 'elapsed', 'must not be negative');
    }
  }
}
