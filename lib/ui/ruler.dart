import 'dart:math' as math;

import 'package:flutter/material.dart';

/// On-screen ruler geometry, in screen (viewport) coordinates.
/// The drawing edge is the ruler's top long edge; pen strokes that start
/// near it snap onto the edge line so straight lines come out straight.
class RulerGeometry {
  const RulerGeometry({
    required this.center,
    required this.angle,
    required this.length,
    this.height = 56,
  });

  final Offset center;

  /// Radians, direction of the long axis.
  final double angle;
  final double length;
  final double height;

  Offset get _axis => Offset(math.cos(angle), math.sin(angle));
  Offset get _normal => Offset(-math.sin(angle), math.cos(angle));

  /// Endpoints of the drawing (top) edge.
  Offset get edgeStart =>
      center - _axis * (length / 2) - _normal * (height / 2);
  Offset get edgeEnd => center + _axis * (length / 2) - _normal * (height / 2);

  Offset get moveHandle => center;
  Offset get rotateHandle => center + _axis * (length / 2 - 4);
  Offset get closeHandle => center - _axis * (length / 2 - 4);

  /// Drag to change the ruler length.
  Offset get resizeHandle =>
      center + _axis * (length / 2 - 4) + _normal * (height / 2 + 16);

  /// Angle in degrees, normalized to -180..180 (0 = horizontal).
  double get angleDegrees {
    var deg = angle * 180 / 3.141592653589793;
    while (deg > 180) {
      deg -= 360;
    }
    while (deg <= -180) {
      deg += 360;
    }
    return deg;
  }

  /// Snap an angle to horizontal/vertical when within 4 degrees.
  static double snapHorizontalVertical(double angle) {
    const step = 3.141592653589793 / 2;
    final snapped = (angle / step).round() * step;
    return (angle - snapped).abs() < 0.07 ? snapped : angle;
  }

  /// Distance from [p] to the drawing-edge segment.
  double distanceToEdge(Offset p) {
    final a = edgeStart, b = edgeEnd;
    final ab = b - a;
    final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
    if (len2 == 0) return (p - a).distance;
    final t = (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / len2).clamp(
      0.0,
      1.0,
    );
    return (p - (a + ab * t)).distance;
  }

  /// True when [p] is on the ruler body (the translucent rectangle).
  /// Drawing must not start here — only from the snap zone along the
  /// top edge — like a real ruler covering the paper.
  bool containsPoint(Offset p) {
    final rel = p - center;
    final along = rel.dx * _axis.dx + rel.dy * _axis.dy;
    final across = rel.dx * _normal.dx + rel.dy * _normal.dy;
    return along.abs() <= length / 2 && across.abs() <= height / 2;
  }

  /// Project [p] onto the drawing-edge line (clamped to the segment).
  Offset projectOntoEdge(Offset p) {
    final a = edgeStart, b = edgeEnd;
    final ab = b - a;
    final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
    if (len2 == 0) return a;
    final t = (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / len2).clamp(
      0.0,
      1.0,
    );
    return a + ab * t;
  }
}

/// Translucent ruler with cm ticks. Purely visual (IgnorePointer in the
/// editor); dragging/rotating is handled by the editor's pointer logic so
/// it never fights with pen input.
class RulerPainter extends CustomPainter {
  RulerPainter(this.geometry, this.color);
  final RulerGeometry geometry;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final g = geometry;
    canvas.save();
    canvas.translate(g.center.dx, g.center.dy);
    canvas.rotate(g.angle);
    final rect = Rect.fromCenter(
      center: Offset.zero,
      width: g.length,
      height: g.height,
    );
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(8));
    canvas.drawRRect(rrect, Paint()..color = color.withValues(alpha: 0.16));
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = color.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    // Drawing edge highlight (top).
    canvas.drawLine(
      Offset(-g.length / 2, -g.height / 2),
      Offset(g.length / 2, -g.height / 2),
      Paint()
        ..color = color
        ..strokeWidth = 2.6,
    );
    // cm ticks (logical px: 1cm ≈ 37.8) with mm subdivisions.
    const cm = 37.8;
    final tick = Paint()
      ..color = color.withValues(alpha: 0.8)
      ..strokeWidth = 1.1;
    final startX = -g.length / 2 + 14;
    final cms = ((g.length - 28) / cm).floor();
    for (var i = 0; i <= cms; i++) {
      final x = startX + i * cm;
      canvas.drawLine(
        Offset(x, g.height / 2),
        Offset(x, g.height / 2 - 16),
        tick,
      );
      for (var mm = 1; mm < 10; mm++) {
        final mx = x + mm * cm / 10;
        if (mx > g.length / 2 - 12) break;
        final len = mm == 5 ? 10.0 : 6.0;
        canvas.drawLine(
          Offset(mx, g.height / 2),
          Offset(mx, g.height / 2 - len),
          tick,
        );
      }
      final tp = TextPainter(
        text: TextSpan(
          text: '$i',
          style: TextStyle(color: color, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x - tp.width / 2, g.height / 2 - 30));
    }
    canvas.restore();

    // Handles.
    void handle(Offset c, IconData icon) {
      canvas.drawCircle(c, 15, Paint()..color = Colors.white);
      canvas.drawCircle(
        c,
        15,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: String.fromCharCode(icon.codePoint),
          style: TextStyle(
            fontFamily: icon.fontFamily,
            package: icon.fontPackage,
            fontSize: 17,
            color: color,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
    }

    handle(g.closeHandle, Icons.close);
    handle(g.moveHandle, Icons.open_with);
    handle(g.rotateHandle, Icons.rotate_right);
    handle(g.resizeHandle, Icons.swap_horiz);
    // Angle readout near the move handle.
    final deg = g.angleDegrees;
    final label = TextPainter(
      text: TextSpan(
        text: '${deg.toStringAsFixed(0)}°',
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          backgroundColor: Colors.white.withValues(alpha: 0.85),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    label.paint(canvas, g.moveHandle + Offset(-label.width / 2, 20));
  }

  @override
  bool shouldRepaint(RulerPainter old) =>
      old.geometry.center != geometry.center ||
      old.geometry.angle != geometry.angle ||
      old.geometry.length != geometry.length ||
      old.color != color;
}
