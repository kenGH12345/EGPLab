import 'package:egplab/domains/circuit/canvas/circuit_render_snapshot.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Circuit wire path', () {
    test(
      'diagonal endpoints are routed as a single L-elbow (one corner)',
      () {
        final points = buildOrthogonalWirePath(
          const Offset(10, 20),
          const Offset(110, 80),
        );

        expect(points, hasLength(3));
        for (var i = 0; i < points.length - 1; i++) {
          final a = points[i];
          final b = points[i + 1];
          expect(
            a.dx == b.dx || a.dy == b.dy,
            isTrue,
            reason: 'Wire segment $i must be horizontal or vertical.',
          );
        }
        // Corner hugs the left-most column (x=10) and the target row (y=80).
        expect(points[1], const Offset(10, 80));
        expect(points.first, const Offset(10, 20));
        expect(points.last, const Offset(110, 80));
      },
    );

    test('corner is direction-independent (start<->end swapped)', () {
      final forward = buildOrthogonalWirePath(
        const Offset(10, 20),
        const Offset(110, 80),
      );
      final reverse = buildOrthogonalWirePath(
        const Offset(110, 80),
        const Offset(10, 20),
      );
      // Both share the same hugging corner at the left-most column.
      expect(forward[1], const Offset(10, 80));
      expect(reverse[1], const Offset(10, 80));
    });

    test('already aligned endpoints stay as a single straight segment', () {
      expect(
        buildOrthogonalWirePath(const Offset(10, 20), const Offset(110, 20)),
        [const Offset(10, 20), const Offset(110, 20)],
      );
      expect(
        buildOrthogonalWirePath(const Offset(10, 20), const Offset(10, 80)),
        [const Offset(10, 20), const Offset(10, 80)],
      );
    });
  });
}
