import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Drafting overlays (コンパス / 分度器 / 三角定規) in screen
/// coordinates. Painters are visual only; the editor's pointer logic
/// moves/rotates them so they never fight with pen input, mirroring
/// the ruler.

void _handle(Canvas canvas, Offset c, IconData icon, Color color) {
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

void _label(Canvas canvas, Offset at, String text, Color color) {
  final tp = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        color: color,
        fontSize: 13,
        fontWeight: FontWeight.w700,
        backgroundColor: Colors.white.withValues(alpha: 0.85),
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
}

/// Compass: fixed center pin + radius arm. Drag the pin to move the
/// center, drag the arm end to change radius.
class CompassGeometry {
  const CompassGeometry({required this.center, required this.radius});
  final Offset center;

  /// Screen px.
  final double radius;
  Offset get armEnd => center + Offset(radius, 0);
  Offset get closeHandle => center + const Offset(-34, -34);
}

class CompassPainter extends CustomPainter {
  CompassPainter(this.g, this.color, {required this.radiusLabel});
  final CompassGeometry g;
  final Color color;
  final String radiusLabel;

  @override
  void paint(Canvas canvas, Size size) {
    final circlePaint = Paint()
      ..color = color.withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.drawCircle(g.center, g.radius, circlePaint);
    // Legs of the compass.
    final leg = Paint()
      ..color = color
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final hinge = g.center + Offset(g.radius / 2, -g.radius * 0.72 - 26);
    canvas.drawLine(hinge, g.center, leg);
    canvas.drawLine(hinge, g.armEnd, leg);
    canvas.drawCircle(hinge, 7, Paint()..color = color);
    // Radius line.
    canvas.drawLine(
      g.center,
      g.armEnd,
      Paint()
        ..color = color.withValues(alpha: 0.75)
        ..strokeWidth = 1.6,
    );
    canvas.drawCircle(g.center, 4, Paint()..color = color);
    _label(
      canvas,
      (g.center + g.armEnd) / 2 + const Offset(0, -14),
      'r = $radiusLabel',
      color,
    );
    _handle(canvas, g.center, Icons.open_with, color);
    _handle(canvas, g.armEnd, Icons.swap_horiz, color);
    _handle(canvas, g.closeHandle, Icons.close, color);
  }

  @override
  bool shouldRepaint(CompassPainter old) =>
      old.g.center != g.center ||
      old.g.radius != g.radius ||
      old.radiusLabel != radiusLabel ||
      old.color != color;
}

/// Protractor: semicircle with degree ticks. [angle] is the base
/// direction (radians); [targetDeg] is the marked angle from the base.
class ProtractorGeometry {
  const ProtractorGeometry({
    required this.center,
    required this.angle,
    this.radius = 150,
  });
  final Offset center;
  final double angle;
  final double radius;
  Offset get rotateHandle =>
      center + Offset(math.cos(angle), math.sin(angle)) * radius;
  Offset get closeHandle => center + const Offset(-34, 30);
  Offset pointAt(double degFromBase, [double? r]) {
    final a = angle + degFromBase * math.pi / 180;
    return center + Offset(math.cos(a), math.sin(a)) * (r ?? radius);
  }
}

class ProtractorPainter extends CustomPainter {
  ProtractorPainter(this.g, this.color, {required this.targetDeg});
  final ProtractorGeometry g;
  final Color color;
  final double targetDeg;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(g.center.dx, g.center.dy);
    canvas.rotate(g.angle);
    final r = g.radius;
    final path = Path()
      ..moveTo(-r, 0)
      ..arcToPoint(Offset(r, 0), radius: Radius.circular(r))
      ..close();
    canvas.drawPath(path, Paint()..color = color.withValues(alpha: 0.14));
    canvas.drawPath(
      path,
      Paint()
        ..color = color.withValues(alpha: 0.6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    final tick = Paint()
      ..color = color.withValues(alpha: 0.85)
      ..strokeWidth = 1.1;
    for (var deg = 0; deg <= 180; deg += 5) {
      final a = deg * math.pi / 180;
      final inner = deg % 30 == 0
          ? r - 22
          : deg % 10 == 0
          ? r - 15
          : r - 9;
      canvas.drawLine(
        Offset(math.cos(a) * inner, math.sin(a) * inner),
        Offset(math.cos(a) * r, math.sin(a) * r),
        tick,
      );
      if (deg % 30 == 0) {
        final tp = TextPainter(
          text: TextSpan(
            text: '$deg',
            style: TextStyle(color: color, fontSize: 11),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final at = Offset(math.cos(a) * (r - 36), math.sin(a) * (r - 36));
        tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
      }
    }
    // Target angle ray.
    final ta = targetDeg * math.pi / 180;
    canvas.drawLine(
      Offset.zero,
      Offset(math.cos(ta) * (r + 26), math.sin(ta) * (r + 26)),
      Paint()
        ..color = Colors.red.shade600
        ..strokeWidth = 2.2,
    );
    canvas.restore();
    canvas.drawCircle(g.center, 4, Paint()..color = color);
    _label(
      canvas,
      g.center + const Offset(0, 26),
      '${targetDeg.round()}°',
      Colors.red.shade700,
    );
    _handle(canvas, g.center, Icons.open_with, color);
    _handle(canvas, g.rotateHandle, Icons.rotate_right, color);
    _handle(canvas, g.closeHandle, Icons.close, color);
  }

  @override
  bool shouldRepaint(ProtractorPainter old) =>
      old.g.center != g.center ||
      old.g.angle != g.angle ||
      old.targetDeg != targetDeg ||
      old.color != color;
}

/// Set square (三角定規): right triangle overlay. The hypotenuse is
/// the drawing edge; legs give 90°/45° (or 30°/60°) references.
class TriangleRulerGeometry {
  const TriangleRulerGeometry({
    required this.center,
    required this.angle,
    this.size = 230,
    this.kind60 = false,
  });
  final Offset center;
  final double angle;
  final double size;

  /// false = 45-45-90, true = 30-60-90.
  final bool kind60;

  List<Offset> get vertices {
    final w = size;
    final h = kind60 ? size * 0.577 : size;
    final local = [
      Offset(-w / 2, h / 2),
      Offset(w / 2, h / 2),
      Offset(-w / 2, -h / 2),
    ];
    final cos = math.cos(angle), sin = math.sin(angle);
    return [
      for (final p in local)
        center + Offset(p.dx * cos - p.dy * sin, p.dx * sin + p.dy * cos),
    ];
  }

  Offset get rotateHandle => vertices[1];
  Offset get closeHandle => center + const Offset(-34, -34);

  /// Distance to the hypotenuse (drawing edge).
  double distanceToHypotenuse(Offset p) {
    final v = vertices;
    final a = v[1], b = v[2];
    final ab = b - a;
    final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
    if (len2 == 0) return (p - a).distance;
    final t = (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / len2).clamp(
      0.0,
      1.0,
    );
    return (p - (a + ab * t)).distance;
  }

  Offset projectOntoHypotenuse(Offset p) {
    final v = vertices;
    final a = v[1], b = v[2];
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

class TriangleRulerPainter extends CustomPainter {
  TriangleRulerPainter(this.g, this.color);
  final TriangleRulerGeometry g;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final v = g.vertices;
    final path = Path()
      ..moveTo(v[0].dx, v[0].dy)
      ..lineTo(v[1].dx, v[1].dy)
      ..lineTo(v[2].dx, v[2].dy)
      ..close();
    canvas.drawPath(path, Paint()..color = color.withValues(alpha: 0.14));
    canvas.drawPath(
      path,
      Paint()
        ..color = color.withValues(alpha: 0.6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    // Hypotenuse highlight (drawing edge).
    canvas.drawLine(
      v[1],
      v[2],
      Paint()
        ..color = color
        ..strokeWidth = 2.6,
    );
    // Inner cut-out triangle like a real set square.
    final c = (v[0] + v[1] + v[2]) / 3;
    final inner = Path();
    for (var i = 0; i < 3; i++) {
      final p = c + (v[i] - c) * 0.52;
      if (i == 0) {
        inner.moveTo(p.dx, p.dy);
      } else {
        inner.lineTo(p.dx, p.dy);
      }
    }
    inner.close();
    canvas.drawPath(
      inner,
      Paint()
        ..color = color.withValues(alpha: 0.5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    _label(canvas, c, g.kind60 ? '30°・60°' : '45°', color);
    _handle(canvas, g.center, Icons.open_with, color);
    _handle(canvas, g.rotateHandle, Icons.rotate_right, color);
    _handle(canvas, g.closeHandle, Icons.close, color);
  }

  @override
  bool shouldRepaint(TriangleRulerPainter old) =>
      old.g.center != g.center ||
      old.g.angle != g.angle ||
      old.g.kind60 != g.kind60 ||
      old.color != color;
}
