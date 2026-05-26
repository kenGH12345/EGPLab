import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:egplab/core/canvas/canvas.dart';
import 'package:egplab/core/ecs/ecs_index.dart';

void main() {
  group('ForceAnalysisResource', () {
    test('stores immutable force vectors', () {
      final vectors = [
        const ForceVectorSnapshot(
          id: 'f1',
          from: Offset.zero,
          to: Offset(0, 10),
          magnitudeN: 9.8,
          label: 'G',
          color: Color(0xFFFF0000),
        ),
      ];

      final resource = ForceAnalysisResource(vectors);
      vectors.clear();

      expect(resource.vectors, hasLength(1));
      expect(() => resource.vectors.add(resource.vectors.first), throwsUnsupportedError);
    });

    test('empty constructor yields isEmpty true and empty list', () {
      const resource = ForceAnalysisResource.empty();
      expect(resource.isEmpty, isTrue);
      expect(resource.vectors, isEmpty);
    });

    test('ForceVectorSnapshot equality and hashCode', () {
      const a = ForceVectorSnapshot(
        id: 'f1',
        from: Offset.zero,
        to: Offset(0, 10),
        magnitudeN: 9.8,
        label: 'G',
        color: Color(0xFFFF0000),
      );
      const b = ForceVectorSnapshot(
        id: 'f1',
        from: Offset.zero,
        to: Offset(0, 10),
        magnitudeN: 9.8,
        label: 'G',
        color: Color(0xFFFF0000),
      );
      const c = ForceVectorSnapshot(
        id: 'f1',
        from: Offset.zero,
        to: Offset(0, 10),
        magnitudeN: 5.0,
        label: 'G',
        color: Color(0xFFFF0000),
      );

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
    });

    test('resource with multiple vectors is not isEmpty', () {
      final resource = ForceAnalysisResource([
        const ForceVectorSnapshot(
          id: 'f1', from: Offset.zero, to: Offset(0, 10),
          magnitudeN: 9.8, label: 'G', color: Color(0xFFFF0000),
        ),
        const ForceVectorSnapshot(
          id: 'f2', from: Offset(10, 0), to: Offset(10, 10),
          magnitudeN: 5.0, label: 'N', color: Color(0xFF0000FF),
        ),
      ]);
      expect(resource.isEmpty, isFalse);
      expect(resource.vectors, hasLength(2));
    });
  });

  group('MotionTraceResource', () {
    test('caps trace points by maxPoints', () {
      var resource = const MotionTraceResource.empty();
      for (var i = 0; i < 5; i++) {
        resource = resource.append('body', Offset(i.toDouble(), 0), maxPoints: 3, epsilon: 0);
      }

      final points = resource.seriesById['body']!.points;
      expect(points, hasLength(3));
      expect(points.first.position, const Offset(2, 0));
      expect(points.last.position, const Offset(4, 0));
    });

    test('skips points inside epsilon', () {
      var resource = const MotionTraceResource.empty();
      resource = resource.append('body', Offset.zero, epsilon: 1.0);
      resource = resource.append('body', const Offset(0.5, 0), epsilon: 1.0);

      expect(resource.seriesById['body']!.points, hasLength(1));
    });

    test('empty resource has no series', () {
      const resource = MotionTraceResource.empty();
      expect(resource.seriesById, isEmpty);
    });

    test('multiple series tracked independently', () {
      var resource = const MotionTraceResource.empty();
      resource = resource.append('body1', Offset.zero, epsilon: 0);
      resource = resource.append('body2', const Offset(10, 10), epsilon: 0);
      resource = resource.append('body1', const Offset(1, 0), epsilon: 0);

      expect(resource.seriesById, hasLength(2));
      expect(resource.seriesById['body1']!.points, hasLength(2));
      expect(resource.seriesById['body2']!.points, hasLength(1));
    });

    test('MotionTracePoint equality and hashCode', () {
      const a = MotionTracePoint(position: Offset(1, 2), sequence: 0);
      const b = MotionTracePoint(position: Offset(1, 2), sequence: 0);
      const c = MotionTracePoint(position: Offset(1, 2), sequence: 1);

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
    });

    test('MotionTraceSeries equality and hashCode', () {
      final a = MotionTraceSeries(id: 's1', points: [
        const MotionTracePoint(position: Offset(0, 0), sequence: 0),
      ]);
      final b = MotionTraceSeries(id: 's1', points: [
        const MotionTracePoint(position: Offset(0, 0), sequence: 0),
      ]);
      final c = MotionTraceSeries(id: 's2', points: [
        const MotionTracePoint(position: Offset(0, 0), sequence: 0),
      ]);

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
    });

    test('append within epsilon returns same instance (no allocation)', () {
      var resource = const MotionTraceResource.empty();
      resource = resource.append('body', Offset.zero, epsilon: 1.0);
      final afterEpsilon = resource.append('body', const Offset(0.1, 0), epsilon: 1.0);

      expect(identical(afterEpsilon, resource), isTrue);
    });
  });

  group('AidTransitionOpacity', () {
    testWidgets('Duration.zero applies target opacity immediately', (tester) async {
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: AidTransitionOpacity(
            visible: false,
            duration: Duration.zero,
            child: SizedBox(width: 10, height: 10),
          ),
        ),
      );

      final opacity = tester.widget<Opacity>(find.byType(Opacity));
      expect(opacity.opacity, 0.0);
    });

    testWidgets('visible=true with Duration.zero renders at full opacity', (tester) async {
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: AidTransitionOpacity(
            visible: true,
            duration: Duration.zero,
            child: SizedBox(width: 10, height: 10),
          ),
        ),
      );

      final opacity = tester.widget<Opacity>(find.byType(Opacity));
      expect(opacity.opacity, 1.0);
    });

    testWidgets('positive duration uses TweenAnimationBuilder', (tester) async {
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: AidTransitionOpacity(
            visible: false,
            duration: Duration(milliseconds: 300),
            child: SizedBox(width: 10, height: 10),
          ),
        ),
      );

      expect(find.byType(TweenAnimationBuilder<double>), findsOneWidget);
    });
  });
}
