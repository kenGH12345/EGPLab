import 'package:flutter_test/flutter_test.dart';
import 'package:egplab/core/ecs/ecs_index.dart';

void main() {
  group('SimulationClock', () {
    test('rejects non-positive fixed step', () {
      expect(
        () => SimulationClock(fixedStep: Duration.zero),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('consumes deterministic fixed steps and keeps remainder', () {
      final clock = SimulationClock(
        fixedStep: const Duration(milliseconds: 16),
      );

      final steps = clock.consumeFixedSteps(const Duration(milliseconds: 50));

      expect(steps, hasLength(3));
      expect(steps, everyElement(clock.fixedStepSeconds));
      expect(clock.accumulated, const Duration(milliseconds: 2));
    });

    test('reset clears accumulator', () {
      final clock = SimulationClock(
        fixedStep: const Duration(milliseconds: 16),
      );

      expect(
        clock.consumeFixedSteps(const Duration(milliseconds: 20)),
        hasLength(1),
      );
      expect(clock.accumulated, const Duration(milliseconds: 4));

      clock.reset();

      expect(clock.accumulated, Duration.zero);
      expect(
        clock.consumeFixedSteps(const Duration(milliseconds: 15)),
        isEmpty,
      );
      expect(clock.accumulated, const Duration(milliseconds: 15));
    });

    test('rejects negative elapsed duration', () {
      final clock = SimulationClock();

      expect(
        () => clock.consumeFixedSteps(const Duration(milliseconds: -1)),
        throwsA(isA<ArgumentError>()),
      );
    });
  });
}
