import 'package:flutter/material.dart';

import '../ecs/ecs_index.dart';
import 'physics_draw.dart';

class ForceAnalysisPainter extends CustomPainter {
  final ForceAnalysisResource resource;

  const ForceAnalysisPainter({required this.resource});

  @override
  void paint(Canvas canvas, Size size) {
    for (final vector in resource.vectors) {
      PhysicsDraw.drawForceArrow(canvas, ForceArrowOpts(
        from: vector.from,
        to: vector.to,
        color: vector.color,
        label: vector.label,
        strokeWidth: 2.2,
        headLength: 8,
        headWidth: 5,
      ));
    }
  }

  @override
  bool shouldRepaint(covariant ForceAnalysisPainter oldDelegate) =>
      oldDelegate.resource != resource;
}

class MotionTracePainter extends CustomPainter {
  final MotionTraceResource resource;

  const MotionTracePainter({required this.resource});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    for (final series in resource.seriesById.values) {
      final points = series.points;
      if (points.length < 2) continue;
      for (var i = 1; i < points.length; i++) {
        final ageT = i / (points.length - 1);
        paint.color = Color.lerp(
          Colors.deepPurple.withValues(alpha: 0.18),
          Colors.deepPurpleAccent.withValues(alpha: 0.82),
          ageT,
        )!;
        canvas.drawLine(points[i - 1].position, points[i].position, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant MotionTracePainter oldDelegate) =>
      oldDelegate.resource != resource;
}
