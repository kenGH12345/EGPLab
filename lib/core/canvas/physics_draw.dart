/// PhysicsDraw — shared canvas drawing primitives for physics experiments.
///
/// Provides atomic drawing functions (block, force arrow, label, container,
/// liquid fill) used by multiple domain canvases. Each function guarantees
/// canvas save/restore pairing so callers never leak transform state.
///
/// Design principles (mirroring EGPSpace draw-helpers):
/// - Pure static methods on a non-instantiable class
/// - Immutable Opts data classes for every parameter bundle
/// - No domain-specific logic — only canvas geometry and painting
/// - Open-closed: new primitives can be added without modifying callers
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

// ─── Option classes ────────────────────────────────────────────────

/// Options for [PhysicsDraw.drawBlock].
class BlockOpts {
  final double width;
  final double height;
  final Color fillColor;
  final Color strokeColor;
  final double strokeWidth;
  final String? label;
  final Color? labelColor;
  final double labelFontSize;

  const BlockOpts({
    required this.width,
    required this.height,
    this.fillColor = const Color(0xFF455A64),
    this.strokeColor = Colors.black87,
    this.strokeWidth = 1.0,
    this.label,
    this.labelColor = Colors.white,
    this.labelFontSize = 10.0,
  });
}

/// Options for [PhysicsDraw.drawForceArrow].
class ForceArrowOpts {
  final Offset from;
  final Offset to;
  final Color color;
  final double strokeWidth;
  final String? label;
  final double headLength;
  final double headWidth;

  const ForceArrowOpts({
    required this.from,
    required this.to,
    this.color = Colors.red,
    this.strokeWidth = 2.0,
    this.label,
    this.headLength = 8.0,
    this.headWidth = 5.0,
  });
}

/// Options for [PhysicsDraw.drawCenteredLabel].
class CenteredLabelOpts {
  final String text;
  final Color color;
  final double fontSize;
  final FontWeight fontWeight;

  const CenteredLabelOpts({
    required this.text,
    this.color = Colors.white,
    this.fontSize = 10.0,
    this.fontWeight = FontWeight.w600,
  });
}

/// Options for [PhysicsDraw.drawContainer].
class ContainerOpts {
  final double left;
  final double right;
  final double top;
  final double bottom;
  final Color wallColor;
  final double wallStrokeWidth;

  const ContainerOpts({
    required this.left,
    required this.right,
    required this.top,
    required this.bottom,
    this.wallColor = Colors.grey,
    this.wallStrokeWidth = 3.0,
  });
}

/// Options for [PhysicsDraw.drawLiquidFill].
class LiquidFillOpts {
  final double left;
  final double right;
  final double surfaceY;
  final double bottom;
  final Color topColor;
  final Color bottomColor;

  const LiquidFillOpts({
    required this.left,
    required this.right,
    required this.surfaceY,
    required this.bottom,
    this.topColor = const Color(0x4D2196F3),
    this.bottomColor = const Color(0x8C2196F3),
  });
}

/// Options for [PhysicsDraw.drawDashedLine].
class DashedLineOpts {
  final Offset from;
  final Offset to;
  final Color color;
  final double strokeWidth;
  final double dashLength;
  final double gapLength;

  const DashedLineOpts({
    required this.from,
    required this.to,
    this.color = Colors.grey,
    this.strokeWidth = 2.0,
    this.dashLength = 6.0,
    this.gapLength = 4.0,
  });
}

/// Options for [PhysicsDraw.drawLightRay].
class LightRayOpts {
  final Offset from;
  final Offset to;
  final Color color;
  final double strokeWidth;

  const LightRayOpts({
    required this.from,
    required this.to,
    this.color = Colors.amber,
    this.strokeWidth = 1.8,
  });
}

/// Options for [PhysicsDraw.drawLightSource].
class LightSourceOpts {
  final Offset center;
  final double radius;
  final Color color;

  const LightSourceOpts({
    required this.center,
    this.radius = 4.0,
    this.color = Colors.amber,
  });
}

/// Options for [PhysicsDraw.drawBattery].
class BatteryOpts {
  final double voltage;
  final bool vertical;
  final Color positiveColor;
  final Color negativeColor;
  final Color leadColor;
  final double strokeWidth;

  const BatteryOpts({
    this.voltage = 0.0,
    this.vertical = false,
    this.positiveColor = const Color(0xFFDC2626),
    this.negativeColor = const Color(0xFF1E3A8A),
    this.leadColor = const Color(0xFF0F172A),
    this.strokeWidth = 2.0,
  });
}

/// Options for [PhysicsDraw.drawResistor].
class ResistorOpts {
  final double resistance;
  final Color color;
  final double strokeWidth;

  const ResistorOpts({
    this.resistance = 0.0,
    this.color = const Color(0xFF0F172A),
    this.strokeWidth = 2.0,
  });
}

/// Options for [PhysicsDraw.drawSwitch].
class SwitchOpts {
  final bool isClosed;
  final Color closedColor;
  final Color openColor;
  final Color leadColor;
  final Color contactColor;
  final double strokeWidth;

  const SwitchOpts({
    this.isClosed = false,
    this.closedColor = const Color(0xFF16A34A),
    this.openColor = const Color(0xFFDC2626),
    this.leadColor = const Color(0xFF0F172A),
    this.contactColor = const Color(0xFF0F172A),
    this.strokeWidth = 2.0,
  });
}

/// Lighting state enum — mirrors circuit domain's LightingState
/// to keep PhysicsDraw domain-agnostic.
enum DrawLightingState { off, normal, overload, destroyed }

/// Options for [PhysicsDraw.drawBulb].
class BulbOpts {
  final DrawLightingState state;
  final double brightness;
  final Color leadColor;
  final Color crossColor;
  final double strokeWidth;

  const BulbOpts({
    this.state = DrawLightingState.off,
    this.brightness = 0.0,
    this.leadColor = const Color(0xFF0F172A),
    this.crossColor = const Color(0xFF7C2D12),
    this.strokeWidth = 2.0,
  });
}

/// Options for [PhysicsDraw.drawWire].
class WireOpts {
  final List<Offset> points;
  final Color color;
  final double strokeWidth;

  const WireOpts({
    required this.points,
    this.color = const Color(0xFF0F172A),
    this.strokeWidth = 2.0,
  });
}

/// Build an orthogonal (Manhattan) wire path between two points.
///
/// If start and end share the same x or y, returns a straight line.
/// Otherwise, routes via a single L-elbow whose corner sits at the
/// left-most endpoint's column and the other endpoint's row.
///
/// The corner is direction-independent (same result whether called
/// start→end or end→start), making it safe for bidirectional
/// connection stores where endpoint order is non-deterministic.
List<Offset> buildOrthogonalWirePath(Offset start, Offset end) {
  if (start.dx == end.dx || start.dy == end.dy) return [start, end];

  final left = start.dx <= end.dx ? start : end;
  final right = identical(left, start) ? end : start;
  return [start, Offset(left.dx, right.dy), end];
}

/// Options for [PhysicsDraw.drawBeam].
class BeamOpts {
  final double leftX;
  final double rightX;
  final Color color;
  final double strokeWidth;
  final StrokeCap strokeCap;

  const BeamOpts({
    required this.leftX,
    required this.rightX,
    this.color = const Color(0xFF5D4037),
    this.strokeWidth = 6.0,
    this.strokeCap = StrokeCap.round,
  });
}

/// Options for [PhysicsDraw.drawFulcrum].
class FulcrumOpts {
  final double cx;
  final double cy;
  final double halfWidth;
  final double height;
  final Color fillColor;
  final Color strokeColor;
  final double strokeWidth;

  const FulcrumOpts({
    required this.cx,
    required this.cy,
    this.halfWidth = 22.0,
    this.height = 32.0,
    this.fillColor = const Color(0xFF6D4C41),
    this.strokeColor = Colors.black87,
    this.strokeWidth = 1.0,
  });
}

/// Options for [PhysicsDraw.drawRope].
class RopeOpts {
  final Offset from;
  final Offset to;
  final Color color;
  final double strokeWidth;

  const RopeOpts({
    required this.from,
    required this.to,
    this.color = const Color(0xFF616161),
    this.strokeWidth = 1.2,
  });
}

/// Options for [PhysicsDraw.drawTickMarks].
class TickMarksOpts {
  final double leftX;
  final double length;
  final int divisions;
  final double pixelsPerUnit;
  final Color color;
  final double strokeWidth;
  final double tickHalfHeight;

  const TickMarksOpts({
    required this.leftX,
    required this.length,
    this.divisions = 10,
    required this.pixelsPerUnit,
    this.color = const Color(0xFF8D6E63),
    this.strokeWidth = 1.0,
    this.tickHalfHeight = 4.0,
  });
}

/// Options for [PhysicsDraw.drawRuler].
class RulerOpts {
  final double startX;
  final double startY;
  final double endY;
  final double tickX;
  final double tickLength;
  final double maxDepth;
  final double step;
  final Color tickColor;
  final double tickStrokeWidth;
  final Color labelColor;
  final double labelFontSize;
  final String unit;

  const RulerOpts({
    required this.startX,
    required this.startY,
    required this.endY,
    this.tickX = 0,
    this.tickLength = 8.0,
    this.maxDepth = 30.0,
    this.step = 5.0,
    this.tickColor = Colors.black54,
    this.tickStrokeWidth = 1.0,
    this.labelColor = Colors.black54,
    this.labelFontSize = 9.0,
    this.unit = 'cm',
  });
}

/// Options for drawing an angle arc between two directions from a common
/// vertex, with an optional label (e.g. θᵢ, θᵣ).
class AngleArcOpts {
  /// Center of the arc (the hit point / vertex).
  final Offset center;

  /// Start angle in radians (canvas convention: 0 = right, π/2 = down).
  final double startAngleRad;

  /// End angle in radians.
  final double endAngleRad;

  /// Arc radius in pixels.
  final double radius;

  /// Arc stroke color.
  final Color color;

  /// Arc stroke width.
  final double strokeWidth;

  /// Optional label text (e.g. 'θᵢ', 'θᵣ').
  final String? label;

  /// Label font size.
  final double labelFontSize;

  /// Label color (defaults to [color] if null).
  final Color? labelColor;

  const AngleArcOpts({
    required this.center,
    required this.startAngleRad,
    required this.endAngleRad,
    this.radius = 30.0,
    this.color = Colors.orange,
    this.strokeWidth = 1.5,
    this.label,
    this.labelFontSize = 12.0,
    this.labelColor,
  });
}

// ─── PhysicsDraw ───────────────────────────────────────────────────

/// Static-only drawing utility. Cannot be instantiated.
class PhysicsDraw {
  PhysicsDraw._();

  /// Draw a rectangular block (filled + stroked) with an optional centered label.
  ///
  /// [topLeft] is the top-left corner of the block in the current canvas
  /// coordinate space.
  static void drawBlock(Canvas canvas, Offset topLeft, BlockOpts opts) {
    canvas.save();
    final rect = Rect.fromLTWH(topLeft.dx, topLeft.dy, opts.width, opts.height);
    canvas.drawRect(rect, Paint()..color = opts.fillColor);
    canvas.drawRect(
      rect,
      Paint()
        ..color = opts.strokeColor
        ..strokeWidth = opts.strokeWidth
        ..style = PaintingStyle.stroke,
    );
    if (opts.label != null && opts.width >= 14) {
      drawCenteredLabel(
        canvas,
        Offset(topLeft.dx + opts.width / 2, topLeft.dy + opts.height / 2),
        CenteredLabelOpts(
          text: opts.label!,
          color: opts.labelColor ?? Colors.white,
          fontSize: opts.width < 28 ? 7 : opts.labelFontSize,
        ),
      );
    }
    canvas.restore();
  }

  /// Draw a force arrow from [opts.from] to [opts.to] with an arrowhead
  /// and optional label text.
  static void drawForceArrow(Canvas canvas, ForceArrowOpts opts) {
    final dir = opts.to - opts.from;
    if (dir.distance < 1) return;

    canvas.save();
    final paint = Paint()
      ..color = opts.color
      ..strokeWidth = opts.strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(opts.from, opts.to, paint);

    // Arrowhead
    final unit = dir / dir.distance;
    final perp = Offset(-unit.dy, unit.dx);
    final head1 = opts.to - unit * opts.headLength + perp * opts.headWidth;
    final head2 = opts.to - unit * opts.headLength - perp * opts.headWidth;
    final headPath = Path()
      ..moveTo(opts.to.dx, opts.to.dy)
      ..lineTo(head1.dx, head1.dy)
      ..lineTo(head2.dx, head2.dy)
      ..close();
    canvas.drawPath(headPath, Paint()..color = opts.color);

    // Label
    if (opts.label != null) {
      drawCenteredLabel(
        canvas,
        _labelOffsetForArrow(opts, unit),
        CenteredLabelOpts(
          text: opts.label!,
          color: opts.color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      );
    }
    canvas.restore();
  }

  /// Draw centered text at [center].
  static void drawCenteredLabel(Canvas canvas, Offset center, CenteredLabelOpts opts) {
    canvas.save();
    final tp = TextPainter(
      text: TextSpan(
        text: opts.text,
        style: TextStyle(
          color: opts.color,
          fontSize: opts.fontSize,
          fontWeight: opts.fontWeight,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    );
    tp.layout();
    tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy - tp.height / 2));
    canvas.restore();
  }

  /// Draw a U-shaped container (left wall + bottom + right wall).
  static void drawContainer(Canvas canvas, ContainerOpts opts) {
    canvas.save();
    final paint = Paint()
      ..color = opts.wallColor
      ..strokeWidth = opts.wallStrokeWidth
      ..style = PaintingStyle.stroke;
    final path = Path()
      ..moveTo(opts.left, opts.top)
      ..lineTo(opts.left, opts.bottom)
      ..lineTo(opts.right, opts.bottom)
      ..lineTo(opts.right, opts.top);
    canvas.drawPath(path, paint);
    canvas.restore();
  }

  /// Draw a liquid fill rectangle with a vertical gradient and a surface line.
  static void drawLiquidFill(Canvas canvas, LiquidFillOpts opts) {
    canvas.save();
    final rect = Rect.fromLTRB(opts.left, opts.surfaceY, opts.right, opts.bottom);
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [opts.topColor, opts.bottomColor],
      ).createShader(rect);
    canvas.drawRect(rect, paint);

    // Surface line
    canvas.drawLine(
      Offset(opts.left, opts.surfaceY),
      Offset(opts.right, opts.surfaceY),
      Paint()
        ..color = opts.topColor.withValues(alpha: 0.70)
        ..strokeWidth = 2,
    );
    canvas.restore();
  }

  /// Draw a dashed line from [opts.from] to [opts.to].
  static void drawDashedLine(Canvas canvas, DashedLineOpts opts) {
    final delta = opts.to - opts.from;
    final len = delta.distance;
    if (len < 1) return;

    canvas.save();
    final paint = Paint()
      ..color = opts.color
      ..strokeWidth = opts.strokeWidth;
    final unit = delta / len;
    var t = 0.0;
    while (t < len) {
      final start = opts.from + unit * t;
      final end = opts.from + unit * (t + opts.dashLength).clamp(0, len);
      canvas.drawLine(start, end, paint);
      t += opts.dashLength + opts.gapLength;
    }
    canvas.restore();
  }

  /// Draw a light ray segment from [opts.from] to [opts.to].
  static void drawLightRay(Canvas canvas, LightRayOpts opts) {
    final delta = opts.to - opts.from;
    if (delta.distance < 0.5) return;

    canvas.save();
    final paint = Paint()
      ..color = opts.color
      ..strokeWidth = opts.strokeWidth;
    canvas.drawLine(opts.from, opts.to, paint);
    canvas.restore();
  }

  /// Draw a light source indicator (filled circle) at [opts.center].
  static void drawLightSource(Canvas canvas, LightSourceOpts opts) {
    canvas.save();
    final paint = Paint()..color = opts.color;
    canvas.drawCircle(opts.center, opts.radius, paint);
    canvas.restore();
  }

  // ─── Circuit primitives (nominal 50×40, ports at x=0 & x=50, y=20) ──────

  /// Draw IEC battery symbol at [topLeft].
  ///
  /// Nominal bounding box: 50×40 (horizontal) or 40×50 (vertical).
  /// When [BatteryOpts.vertical] is false (default): positive terminal (long
  /// line) at x=20, negative (short) at x=30, horizontal leads at y=20.
  ///
  /// When vertical: long line at top (y=0), short line at bottom (y=48),
  /// leads extend rightward from center-x. Used for textbook-style
  /// rectangular series-circuit layout with the battery on the left edge.
  static void drawBattery(Canvas canvas, Offset topLeft, BatteryOpts opts) {
    canvas.save();
    final ax = topLeft.dx;
    final ay = topLeft.dy;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    if (!opts.vertical) {
      // ── Horizontal mode (default) ──────────────────────────
      // Horizontal leads
      stroke.color = opts.leadColor;
      stroke.strokeWidth = opts.strokeWidth;
      canvas.drawLine(Offset(ax, ay + 20), Offset(ax + 20, ay + 20), stroke);
      canvas.drawLine(Offset(ax + 30, ay + 20), Offset(ax + 50, ay + 20), stroke);

      // Positive terminal — long line
      stroke.color = opts.positiveColor;
      stroke.strokeWidth = 3.0;
      canvas.drawLine(Offset(ax + 20, ay + 5), Offset(ax + 20, ay + 35), stroke);

      // Negative terminal — short line
      stroke.color = opts.negativeColor;
      stroke.strokeWidth = 3.0;
      canvas.drawLine(Offset(ax + 30, ay + 12), Offset(ax + 30, ay + 28), stroke);

      // Voltage label
      if (opts.voltage > 0) {
        drawCenteredLabel(
          canvas,
          Offset(ax + 25, ay - 4),
          CenteredLabelOpts(
            text: '${opts.voltage.toStringAsFixed(1)} V',
            color: const Color(0xFF334155),
            fontSize: 9,
          ),
        );
      }
    } else {
      // ── Vertical mode (textbook left-edge battery) ─────────
      // IEC vertical battery: two vertical leads (top/bottom) +
      // long horizontal line (positive, near top) +
      // short horizontal line (negative, near bottom).
      //
      // Bounding box: 40×48 (nominal). Port center-x = ax+20.
      // Port positive = (ax+20, ay), negative = (ax+20, ay+48).
      final cx = ax + 20.0;

      // Vertical leads (connecting to external wires)
      stroke.color = opts.leadColor;
      stroke.strokeWidth = opts.strokeWidth;
      canvas.drawLine(Offset(cx, ay), Offset(cx, ay + 16), stroke);       // top lead
      canvas.drawLine(Offset(cx, ay + 32), Offset(cx, ay + 48), stroke);  // bottom lead

      // Positive terminal — long horizontal line (width=28)
      stroke.color = opts.positiveColor;
      stroke.strokeWidth = 3.5;
      canvas.drawLine(Offset(cx - 14, ay + 16), Offset(cx + 14, ay + 16), stroke);

      // Negative terminal — short horizontal line (width=16)
      stroke.color = opts.negativeColor;
      stroke.strokeWidth = 3.5;
      canvas.drawLine(Offset(cx - 8, ay + 32), Offset(cx + 8, ay + 32), stroke);

      // Voltage label (left of battery body)
      if (opts.voltage > 0) {
        drawCenteredLabel(
          canvas,
          Offset(ax - 4, ay + 24),
          CenteredLabelOpts(
            text: '${opts.voltage.toStringAsFixed(1)} V',
            color: const Color(0xFF334155),
            fontSize: 9,
          ),
        );
      }
    }

    canvas.restore();
  }

  /// Draw zigzag (ANSI) resistor symbol at [topLeft].
  ///
  /// Nominal bounding box: 50×40. Leads from x=0→10 and x=40→50 at y=20.
  /// 5-segment zigzag between x=10 and x=40.
  static void drawResistor(Canvas canvas, Offset topLeft, ResistorOpts opts) {
    canvas.save();
    final ax = topLeft.dx;
    final ay = topLeft.dy;
    final stroke = Paint()
      ..color = opts.color
      ..strokeWidth = opts.strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Horizontal leads
    canvas.drawLine(Offset(ax, ay + 20), Offset(ax + 10, ay + 20), stroke);
    canvas.drawLine(Offset(ax + 40, ay + 20), Offset(ax + 50, ay + 20), stroke);

    // Zigzag body
    final zigzag = Path()
      ..moveTo(ax + 10, ay + 20)
      ..lineTo(ax + 13, ay + 14)
      ..lineTo(ax + 16, ay + 26)
      ..lineTo(ax + 19, ay + 14)
      ..lineTo(ax + 22, ay + 26)
      ..lineTo(ax + 25, ay + 14)
      ..lineTo(ax + 28, ay + 26)
      ..lineTo(ax + 31, ay + 14)
      ..lineTo(ax + 34, ay + 26)
      ..lineTo(ax + 37, ay + 14)
      ..lineTo(ax + 40, ay + 20);
    canvas.drawPath(zigzag, stroke);

    // Resistance label
    if (opts.resistance > 0) {
      drawCenteredLabel(
        canvas,
        Offset(ax + 25, ay - 4),
        CenteredLabelOpts(
          text: '${opts.resistance.toStringAsFixed(1)}Ω',
          color: const Color(0xFF334155),
          fontSize: 9,
        ),
      );
    }
    canvas.restore();
  }

  /// Draw standard switch symbol at [topLeft].
  ///
  /// Nominal bounding box: 50×40. Two contact dots at x=15 and x=35, y=20.
  /// When closed: green horizontal arm. When open: red angled arm to (33, 8).
  static void drawSwitch(Canvas canvas, Offset topLeft, SwitchOpts opts) {
    canvas.save();
    final ax = topLeft.dx;
    final ay = topLeft.dy;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // Horizontal leads
    stroke.color = opts.leadColor;
    stroke.strokeWidth = opts.strokeWidth;
    canvas.drawLine(Offset(ax, ay + 20), Offset(ax + 15, ay + 20), stroke);
    canvas.drawLine(Offset(ax + 35, ay + 20), Offset(ax + 50, ay + 20), stroke);

    // Contact dots (filled circles, r=2.5)
    final contactPaint = Paint()..color = opts.contactColor;
    canvas.drawCircle(Offset(ax + 15, ay + 20), 2.5, contactPaint);
    canvas.drawCircle(Offset(ax + 35, ay + 20), 2.5, contactPaint);

    // Arm
    stroke.strokeWidth = 2.0;
    if (opts.isClosed) {
      stroke.color = opts.closedColor;
      canvas.drawLine(Offset(ax + 15, ay + 20), Offset(ax + 35, ay + 20), stroke);
    } else {
      stroke.color = opts.openColor;
      canvas.drawLine(Offset(ax + 15, ay + 20), Offset(ax + 33, ay + 8), stroke);
    }
    canvas.restore();
  }

  /// Draw standard light bulb symbol at [topLeft].
  ///
  /// Nominal bounding box: 50×40. Circle at center (25, 20) with radius 12.
  /// X-cross inside the circle. Glow fill color and border vary with
  /// [BulbOpts.state] and [BulbOpts.brightness].
  static void drawBulb(Canvas canvas, Offset topLeft, BulbOpts opts) {
    canvas.save();
    final ax = topLeft.dx;
    final ay = topLeft.dy;
    final cx = ax + 25.0;
    final cy = ay + 20.0;
    final r = 12.0;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // Horizontal leads
    stroke.color = opts.leadColor;
    stroke.strokeWidth = opts.strokeWidth;
    canvas.drawLine(Offset(ax, ay + 20), Offset(ax + 15, ay + 20), stroke);
    canvas.drawLine(Offset(ax + 35, ay + 20), Offset(ax + 50, ay + 20), stroke);

    // Glow fill — opacity driven by brightness (0..1 mapped to 0.2..1.0)
    final intensity = opts.brightness.clamp(0.0, 1.0);
    final glowPaint = Paint()
      ..color = Color.fromARGB(
        (0.2 * 255 + intensity * 0.8 * 255).round().clamp(0, 255),
        250,
        204,
        21,
      );
    canvas.drawCircle(Offset(cx, cy), r, glowPaint);

    // Circle border — color varies with state
    final borderColor = switch (opts.state) {
      DrawLightingState.overload => const Color(0xFFDC2626),
      DrawLightingState.destroyed => const Color(0xFF6B7280),
      _ => const Color(0xFF0F172A),
    };
    stroke.color = borderColor;
    stroke.strokeWidth = 2.0;
    canvas.drawCircle(Offset(cx, cy), r, stroke);

    // X-cross inside the circle
    stroke.color = opts.crossColor;
    stroke.strokeWidth = 1.0;
    canvas.drawLine(Offset(ax + 17, ay + 12), Offset(ax + 33, ay + 28), stroke);
    canvas.drawLine(Offset(ax + 17, ay + 28), Offset(ax + 33, ay + 12), stroke);

    canvas.restore();
  }

  /// Draw orthogonal wire through a list of points.
  ///
  /// Draws straight line segments from [opts.points[0]] → [1] → … → [last].
  /// Caller is responsible for providing points that form an orthogonal path
  /// (typically via [buildOrthogonalWirePath] or equivalent).
  static void drawWire(Canvas canvas, WireOpts opts) {
    if (opts.points.length < 2) return;
    canvas.save();
    final paint = Paint()
      ..color = opts.color
      ..strokeWidth = opts.strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path()..moveTo(opts.points[0].dx, opts.points[0].dy);
    for (final p in opts.points.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path, paint);
    canvas.restore();
  }

  // ─── Helper: scale a force value to pixel length ──────────────────

  /// Map a physical force (Newtons) to a pixel length for arrow drawing.
  ///
  /// Returns 0 for non-positive forces. The mapping is linear from
  /// [minPx] at the smallest force to [maxPx] at [forceCeiling].
  static double scaleForceToPixels(
    double force, {
    double minPx = 15.0,
    double maxPx = 65.0,
    double forceCeiling = 1000.0,
  }) {
    if (force <= 0) return 0;
    return minPx + (maxPx - minPx) * (force.abs().clamp(1, forceCeiling) / forceCeiling);
  }

  // ─── Private ──────────────────────────────────────────────────────

  /// Position label above the arrowhead for upward arrows, below for downward.
  static Offset _labelOffsetForArrow(ForceArrowOpts opts, Offset unit) {
    final tp = TextPainter(
      text: TextSpan(
        text: opts.label ?? '',
        style: const TextStyle(fontSize: 10),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    return unit.dy < 0
        ? Offset(opts.to.dx - tp.width / 2, opts.to.dy - tp.height - 4)
        : Offset(opts.to.dx - tp.width / 2, opts.to.dy + 4);
  }

  // ─── Lever domain primitives ─────────────────────────────────────

  /// Draw a horizontal beam (stroked line).
  static void drawBeam(Canvas canvas, BeamOpts opts) {
    canvas.save();
    final paint = Paint()
      ..color = opts.color
      ..strokeWidth = opts.strokeWidth
      ..strokeCap = opts.strokeCap;
    canvas.drawLine(Offset(opts.leftX, 0), Offset(opts.rightX, 0), paint);
    canvas.restore();
  }

  /// Draw a triangular fulcrum centered at (cx, cy).
  static void drawFulcrum(Canvas canvas, FulcrumOpts opts) {
    canvas.save();
    final path = Path()
      ..moveTo(opts.cx, opts.cy)
      ..lineTo(opts.cx - opts.halfWidth, opts.cy + opts.height)
      ..lineTo(opts.cx + opts.halfWidth, opts.cy + opts.height)
      ..close();
    canvas.drawPath(path, Paint()..color = opts.fillColor);
    canvas.drawPath(
      path,
      Paint()
        ..color = opts.strokeColor
        ..strokeWidth = opts.strokeWidth
        ..style = PaintingStyle.stroke,
    );
    canvas.restore();
  }

  /// Draw a rope (thin line) from one point to another.
  static void drawRope(Canvas canvas, RopeOpts opts) {
    canvas.save();
    final paint = Paint()
      ..color = opts.color
      ..strokeWidth = opts.strokeWidth;
    canvas.drawLine(opts.from, opts.to, paint);
    canvas.restore();
  }

  /// Draw evenly spaced tick marks along a beam.
  static void drawTickMarks(Canvas canvas, TickMarksOpts opts) {
    canvas.save();
    final paint = Paint()
      ..color = opts.color
      ..strokeWidth = opts.strokeWidth;
    for (var i = 0; i <= opts.divisions; i++) {
      final x = opts.leftX + (opts.length * opts.pixelsPerUnit) * (i / opts.divisions);
      canvas.drawLine(Offset(x, -opts.tickHalfHeight), Offset(x, opts.tickHalfHeight), paint);
    }
    canvas.restore();
  }

  // ─── Buoyancy domain primitives ──────────────────────────────────

  /// Draw a depth ruler with labeled tick marks.
  static void drawRuler(Canvas canvas, RulerOpts opts) {
    canvas.save();
    final tickPaint = Paint()
      ..color = opts.tickColor
      ..strokeWidth = opts.tickStrokeWidth;

    final depthPx = opts.endY - opts.startY;

    for (double val = 0; val <= opts.maxDepth; val += opts.step) {
      final t = val / opts.maxDepth;
      final y = opts.startY + t * depthPx;
      canvas.drawLine(
        Offset(opts.tickX, y),
        Offset(opts.tickX + opts.tickLength, y),
        tickPaint,
      );
      drawCenteredLabel(
        canvas,
        Offset(opts.tickX + opts.tickLength + 8, y),
        CenteredLabelOpts(
          text: '${val.toStringAsFixed(0)} ${opts.unit}',
          color: opts.labelColor,
          fontSize: opts.labelFontSize,
          fontWeight: FontWeight.normal,
        ),
      );
    }

    canvas.drawLine(
      Offset(opts.tickX, opts.startY),
      Offset(opts.tickX, opts.endY),
      tickPaint,
    );
    canvas.restore();
  }

  /// Draw an angle arc between two directions from a common vertex,
  /// with an optional label at the midpoint of the arc.
  ///
  /// Canvas convention: 0 radians = right, π/2 = down.
  /// The arc sweeps from [startAngleRad] to [endAngleRad] clockwise.
  static void drawAngleArc(Canvas canvas, AngleArcOpts opts) {
    canvas.save();

    final arcPaint = Paint()
      ..color = opts.color
      ..strokeWidth = opts.strokeWidth
      ..style = PaintingStyle.stroke;

    // Determine sweep direction: always take the shorter arc.
    var start = opts.startAngleRad;
    var end = opts.endAngleRad;
    var sweep = end - start;
    // Normalize to [-π, π]
    while (sweep > math.pi) {
      sweep -= 2 * math.pi;
    }
    while (sweep < -math.pi) {
      sweep += 2 * math.pi;
    }

    // Flutter's drawArc uses clockwise sweep when sweepAngle > 0.
    // We want the shorter arc, so the sweep magnitude should be ≤ π.
    if (sweep < 0) {
      start = end;
      sweep = -sweep;
    }

    final rect = Rect.fromCircle(center: opts.center, radius: opts.radius);
    canvas.drawArc(rect, start, sweep, false, arcPaint);

    // Draw label at midpoint of the arc.
    if (opts.label != null) {
      final midAngle = start + sweep / 2;
      final labelRadius = opts.radius + 14;
      final labelX = opts.center.dx + labelRadius * math.cos(midAngle);
      final labelY = opts.center.dy + labelRadius * math.sin(midAngle);
      drawCenteredLabel(
        canvas,
        Offset(labelX, labelY),
        CenteredLabelOpts(
          text: opts.label!,
          color: opts.labelColor ?? opts.color,
          fontSize: opts.labelFontSize,
          fontWeight: FontWeight.bold,
        ),
      );
    }

    canvas.restore();
  }
}
