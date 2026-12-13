import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:studynote/ink/geometry_tools.dart';
import 'package:studynote/ink/ink_engine.dart';
import 'package:studynote/ink/shape_recognition.dart';
import 'package:studynote/models/models.dart';
import 'package:studynote/ui/math_text.dart';

/// Sample points along a polyline with slight hand jitter.
List<InkPoint> trace(List<Offset> verts, {bool close = false}) {
  final pts = <InkPoint>[];
  final all = close ? [...verts, verts.first] : verts;
  var seed = 7;
  double jitter() {
    seed = (seed * 1103515245 + 12345) & 0x7fffffff;
    return (seed % 100) / 100 * 3 - 1.5;
  }

  for (var i = 0; i < all.length - 1; i++) {
    final a = all[i], b = all[i + 1];
    final steps = math.max(4, (a - b).distance ~/ 9);
    for (var k = 0; k < steps; k++) {
      final t = k / steps;
      pts.add(
        InkPoint(
          a.dx + (b.dx - a.dx) * t + jitter(),
          a.dy + (b.dy - a.dy) * t + jitter(),
        ),
      );
    }
  }
  pts.add(InkPoint(all.last.dx, all.last.dy));
  return pts;
}

List<InkPoint> circleTrace(Offset c, double r, {double sweep = 360}) => [
  for (var i = 0; i <= 60; i++)
    InkPoint(
      c.dx + r * math.cos(sweep * i / 60 * math.pi / 180),
      c.dy + r * math.sin(sweep * i / 60 * math.pi / 180),
    ),
];

void main() {
  group('shape recognition v2', () {
    test('line snaps horizontal', () {
      final r = recognizeShapeV2(trace([Offset(0, 100), Offset(300, 106)]));
      expect(r?.kind, RecognizedShape.line);
      expect(r!.points.last.y, closeTo(r.points.first.y, 0.01));
    });
    test('circle', () {
      final r = recognizeShapeV2(circleTrace(Offset(200, 200), 90));
      expect(r?.kind, RecognizedShape.circle);
    });
    test('ellipse', () {
      final pts = [
        for (var i = 0; i <= 60; i++)
          InkPoint(
            200 + 140 * math.cos(i / 60 * 2 * math.pi),
            200 + 70 * math.sin(i / 60 * 2 * math.pi),
          ),
      ];
      expect(recognizeShapeV2(pts)?.kind, RecognizedShape.ellipse);
    });
    test('equilateral triangle', () {
      final r = recognizeShapeV2(
        trace([
          Offset(200, 60),
          Offset(320, 268),
          Offset(80, 268),
        ], close: true),
      );
      expect(r?.kind, RecognizedShape.equilateral);
    });
    test('right triangle', () {
      final r = recognizeShapeV2(
        trace([
          Offset(80, 80),
          Offset(80, 300),
          Offset(340, 300),
        ], close: true),
      );
      expect(r?.kind, RecognizedShape.rightTriangle);
    });
    test('isosceles triangle', () {
      final r = recognizeShapeV2(
        trace([
          Offset(200, 60),
          Offset(330, 300),
          Offset(74, 300),
        ], close: true),
      );
      expect(
        r?.kind,
        anyOf(RecognizedShape.isosceles, RecognizedShape.equilateral),
      );
    });
    test('square and rectangle', () {
      expect(
        recognizeShapeV2(
          trace([
            Offset(80, 80),
            Offset(280, 84),
            Offset(284, 284),
            Offset(76, 280),
          ], close: true),
        )?.kind,
        RecognizedShape.square,
      );
      expect(
        recognizeShapeV2(
          trace([
            Offset(60, 90),
            Offset(360, 86),
            Offset(364, 240),
            Offset(56, 244),
          ], close: true),
        )?.kind,
        RecognizedShape.rectangle,
      );
    });
    test('parallelogram and trapezoid', () {
      expect(
        recognizeShapeV2(
          trace([
            Offset(140, 80),
            Offset(380, 84),
            Offset(320, 260),
            Offset(80, 256),
          ], close: true),
        )?.kind,
        RecognizedShape.parallelogram,
      );
      expect(
        recognizeShapeV2(
          trace([
            Offset(160, 80),
            Offset(320, 82),
            Offset(400, 260),
            Offset(80, 258),
          ], close: true),
        )?.kind,
        RecognizedShape.trapezoid,
      );
    });
    test('pentagon polygon', () {
      final verts = [
        for (var i = 0; i < 5; i++)
          Offset(
            220 + 130 * math.cos(-math.pi / 2 + i * 2 * math.pi / 5),
            220 + 130 * math.sin(-math.pi / 2 + i * 2 * math.pi / 5),
          ),
      ];
      expect(
        recognizeShapeV2(trace(verts, close: true))?.kind,
        RecognizedShape.polygon,
      );
    });
    test('arrow', () {
      final r = recognizeShapeV2(
        trace([
          Offset(60, 200),
          Offset(340, 196),
          Offset(300, 162),
          Offset(338, 198),
          Offset(302, 234),
        ]),
      );
      expect(r?.kind, RecognizedShape.arrow);
    });
    test('star', () {
      final verts = <Offset>[];
      for (var i = 0; i < 10; i++) {
        final radius = i.isEven ? 140.0 : 58.0;
        final a = -math.pi / 2 + i * math.pi / 5;
        verts.add(Offset(220 + radius * math.cos(a), 220 + radius * math.sin(a)));
      }
      expect(
        recognizeShapeV2(trace(verts, close: true))?.kind,
        RecognizedShape.star,
      );
    });
    test('arc', () {
      final r = recognizeShapeV2(circleTrace(Offset(220, 220), 120, sweep: 150));
      expect(r?.kind, RecognizedShape.arc);
    });
    test('parabola', () {
      final pts = [
        for (var i = 0; i <= 40; i++)
          () {
            final x = -140.0 + i * 7;
            return InkPoint(220 + x, 320 - x * x / 90);
          }(),
      ];
      expect(recognizeShapeV2(pts)?.kind, RecognizedShape.parabola);
    });
    test('handwriting scribble is not converted', () {
      final pts = [
        for (var i = 0; i <= 50; i++)
          InkPoint(60.0 + i * 5, 200 + 26 * math.sin(i * 1.7)),
      ];
      expect(recognizeShapeV2(pts), isNull);
    });
    test('grid snap', () {
      final r = recognizeShapeV2(
        trace([
          Offset(83, 81),
          Offset(283, 79),
          Offset(281, 281),
          Offset(79, 283),
        ], close: true),
        grid: 40,
      );
      expect(r, isNotNull);
      for (final p in r!.points) {
        expect(p.x % 40, closeTo(0, 0.01));
        expect(p.y % 40, closeTo(0, 0.01));
      }
    });
  });

  group('geometry tools', () {
    test('parallel/perpendicular/bisectors', () {
      final (a, b) = parallelLine(Offset(0, 0), Offset(100, 0), Offset(0, 50));
      expect(a.dy, closeTo(50, 0.01));
      expect(b.dy, closeTo(50, 0.01));
      final (c, d) = perpendicularBisector(Offset(0, 0), Offset(100, 0));
      expect(c.dx, closeTo(50, 0.01));
      expect(d.dx, closeTo(50, 0.01));
      final (v, e) = angleBisector(
        Offset.zero,
        Offset(100, 0),
        Offset(0, 100),
      );
      expect(v, Offset.zero);
      expect(e.dx, closeTo(e.dy, 0.01));
    });
    test('tangent lines touch circle', () {
      final lines = tangentLines(Offset.zero, 50, Offset(130, 0));
      expect(lines.length, 2);
      for (final (p, touch) in lines) {
        expect(p, Offset(130, 0));
        // Touch point (before extension) lies near circle: segment
        // distance from origin equals radius.
        final seg = Stroke.segmentDistance(
          InkPoint(0, 0),
          InkPoint(p.dx, p.dy),
          InkPoint(touch.dx, touch.dy),
        );
        expect(seg, closeTo(50, 1.5));
      }
      expect(tangentLines(Offset.zero, 50, Offset(10, 0)), isEmpty);
    });
    test('measurements', () {
      expect(midpoint(Offset(0, 0), Offset(10, 20)), Offset(5, 10));
      expect(
        polygonArea([Offset(0, 0), Offset(10, 0), Offset(10, 10), Offset(0, 10)]),
        100,
      );
      expect(circleCircumference(10), closeTo(62.83, 0.01));
      expect(arcLength(10, 180), closeTo(31.42, 0.01));
      expect(
        angleDegrees(Offset.zero, Offset(1, 0), Offset(0, 1)),
        closeTo(90, 0.01),
      );
      expect(formatCm(ptPerCm * 5), '5.0 cm');
    });
    test('stroke circle approximation', () {
      final s = Stroke(
        pen: PenType.ball,
        colorValue: 0,
        width: 2,
        points: circleTrace(Offset(100, 100), 60),
        shape: true,
      );
      final c = strokeCircle(s);
      expect(c, isNotNull);
      expect(c!.radius, closeTo(60, 2));
    });
  });

  group('smoothing strength', () {
    test('raw keeps points, strong removes spike', () {
      final pts = [
        for (var i = 0; i < 20; i++) InkPoint(i * 10.0, i == 10 ? 90 : 100),
      ];
      final raw = smoothStrokePoints(pts, 0);
      expect(raw.any((p) => p.y == 90), isTrue);
      final strong = smoothStrokePoints(pts, 2);
      expect(strong.every((p) => p.y > 94), isTrue);
    });
  });

  group('math text extensions', () {
    test('functions, lim, vec, abs, binom', () {
      expect(formatMath(r'\sin x + \log_2 8'), contains('sin'));
      expect(formatMath(r'\lim_{x \to 0} f(x)'), contains('lim'));
      expect(formatMath(r'\vec{v}'), contains('v'));
      expect(formatMath(r'\abs{x-1}'), '|x-1|');
      expect(formatMath(r'\binom{n}{k}'), 'C(n, k)');
      expect(formatMath(r'\sqrt[3]{8}'), contains('√(8)'));
    });
    test('matrix and cases', () {
      final m = formatMath(r'\begin{pmatrix} a & b \\ c & d \end{pmatrix}');
      expect(m, contains('a  b'));
      expect(m, contains('\n'));
      final c = formatMath(r'\begin{cases} x+y=1 \\ x-y=2 \end{cases}');
      expect(c, contains('x+y=1'));
    });
    test('settings JSON backward compatible', () {
      final s = AppSettings.fromJson({'shapeSnapEnabled': false});
      expect(s.shapeHoldSnapEnabled, isTrue);
      expect(s.smoothingStrength, 1.0);
      final round = AppSettings.fromJson(
        AppSettings(smoothingStrength: 1.6, shapeGridSnapEnabled: true)
            .toJson(),
      );
      expect(round.smoothingStrength, 1.6);
      expect(round.shapeGridSnapEnabled, isTrue);
    });
  });
}
