import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:egplab/core/ecs/ecs_index.dart';

void main() {
  group('Integrator', () {
    test('EulerIntegrator advances constant derivative', () {
      const integrator = EulerIntegrator();

      final next = integrator.step(
        t: 0.0,
        state: const [0.0],
        dt: 0.5,
        derivative: (_, _) => const [2.0],
      );

      expect(next.single, closeTo(1.0, 1e-12));
    });

    test('Rk4Integrator is more accurate than Euler on exponential growth', () {
      const euler = EulerIntegrator();
      const rk4 = Rk4Integrator();
      List<double> derivative(double _, List<double> state) => [state.single];

      final eulerNext = euler.step(
        t: 0.0,
        state: const [1.0],
        dt: 0.5,
        derivative: derivative,
      );
      final rk4Next = rk4.step(
        t: 0.0,
        state: const [1.0],
        dt: 0.5,
        derivative: derivative,
      );
      final expected = math.exp(0.5);

      expect(
        (rk4Next.single - expected).abs(),
        lessThan((eulerNext.single - expected).abs()),
      );
      expect(rk4Next.single, closeTo(expected, 3e-4));
    });

    test('empty state is valid and returns empty state', () {
      const integrator = Rk4Integrator();

      final next = integrator.step(
        t: 0.0,
        state: const [],
        dt: 0.1,
        derivative: (_, _) => const [],
      );

      expect(next, isEmpty);
    });

    test('rejects invalid dt values', () {
      const integrator = EulerIntegrator();

      for (final dt in <double>[-0.1, double.nan, double.infinity]) {
        expect(
          () => integrator.step(
            t: 0.0,
            state: const [1.0],
            dt: dt,
            derivative: (_, _) => const [1.0],
          ),
          throwsA(isA<ArgumentError>()),
        );
      }
    });

    test('rejects derivative length mismatch', () {
      const integrator = Rk4Integrator();

      expect(
        () => integrator.step(
          t: 0.0,
          state: const [1.0, 2.0],
          dt: 0.1,
          derivative: (_, _) => const [1.0],
        ),
        throwsA(isA<ArgumentError>()),
      );
    });
  });
}
