import 'dart:math' as math;
import 'dart:ui';

import '../models/models.dart';

/// Construction geometry (作図) helpers: parallel/perpendicular lines,
/// bisectors, tangents, midpoints and measurements. Canvas units are
/// points (1 cm = 72/2.54 pt) for length display.
const double ptPerCm = 72 / 2.54;

String formatCm(double canvasUnits) =>
    '${(canvasUnits / ptPerCm).toStringAsFixed(1)} cm';

Offset _unit(Offset v) {
  final len = v.distance;
  return len == 0 ? const Offset(1, 0) : v / len;
}

(Offset, Offset) _lineThrough(Offset through, Offset dir, double length) {
  final u = _unit(dir);
  return (through - u * length / 2, through + u * length / 2);
}

/// Line through [through] parallel to segment a-b.
(Offset, Offset) parallelLine(
  Offset a,
  Offset b,
  Offset through, {
  double length = 260,
}) => _lineThrough(through, b - a, length);

/// Line through [through] perpendicular to segment a-b.
(Offset, Offset) perpendicularLine(
  Offset a,
  Offset b,
  Offset through, {
  double length = 260,
}) {
  final d = b - a;
  return _lineThrough(through, Offset(-d.dy, d.dx), length);
}

/// Perpendicular bisector (垂直二等分線) of segment a-b.
(Offset, Offset) perpendicularBisector(
  Offset a,
  Offset b, {
  double length = 300,
}) => perpendicularLine(a, b, (a + b) / 2, length: length);

/// Angle bisector ray from [vertex] between directions to [a] and [b].
(Offset, Offset) angleBisector(
  Offset vertex,
  Offset a,
  Offset b, {
  double length = 240,
}) {
  final dir = _unit(a - vertex) + _unit(b - vertex);
  if (dir.distance < 1e-6) return (vertex, vertex + Offset(0, -length));
  return (vertex, vertex + _unit(dir) * length);
}

/// Tangent lines from [point] to circle (center, radius).
/// Returns 0, 1 or 2 tangent segments (point -> touch point extended).
List<(Offset, Offset)> tangentLines(
  Offset center,
  double radius,
  Offset point, {
  double extend = 60,
}) {
  final d = point - center;
  final dist = d.distance;
  if (dist < radius - 0.5) return const [];
  if ((dist - radius).abs() <= 0.5) {
    final n = _unit(d);
    final t = Offset(-n.dy, n.dx);
    return [(point - t * extend, point + t * extend)];
  }
  final base = math.atan2(d.dy, d.dx);
  final alpha = math.acos((radius / dist).clamp(-1.0, 1.0));
  return [
    for (final s in [1.0, -1.0])
      () {
        final ang = base + s * alpha;
        final touch = center + Offset(math.cos(ang), math.sin(ang)) * radius;
        final dir = _unit(touch - point);
        return (point, touch + dir * extend);
      }(),
  ];
}

Offset midpoint(Offset a, Offset b) => (a + b) / 2;

double distanceBetween(Offset a, Offset b) => (a - b).distance;

/// Polygon area (shoelace), canvas units². Display converts to cm².
double polygonArea(List<Offset> verts) {
  if (verts.length < 3) return 0;
  var sum = 0.0;
  for (var i = 0; i < verts.length; i++) {
    final a = verts[i], b = verts[(i + 1) % verts.length];
    sum += a.dx * b.dy - b.dx * a.dy;
  }
  return sum.abs() / 2;
}

String formatCm2(double canvasArea) =>
    '${(canvasArea / (ptPerCm * ptPerCm)).toStringAsFixed(1)} cm²';

double circleCircumference(double radius) => 2 * math.pi * radius;
double arcLength(double radius, double degrees) =>
    radius * degrees * math.pi / 180;
double circleArea(double radius) => math.pi * radius * radius;

/// Angle at [vertex] between a and b, in degrees (0..180).
double angleDegrees(Offset vertex, Offset a, Offset b) {
  final u = _unit(a - vertex), v = _unit(b - vertex);
  return math.acos((u.dx * v.dx + u.dy * v.dy).clamp(-1.0, 1.0)) *
      180 /
      math.pi;
}

/// Approximate a stroke as a segment: endpoints are the farthest-apart
/// pair of (thinned) points. Good for lines and shape edges.
(Offset, Offset) strokeSegment(Stroke s) {
  final pts = s.points;
  if (pts.isEmpty) return (Offset.zero, Offset.zero);
  if (pts.length == 1) {
    final o = Offset(pts.first.x, pts.first.y);
    return (o, o);
  }
  // Shape strokes store real vertices first/last; freehand lines too.
  var a = Offset(pts.first.x, pts.first.y);
  var b = Offset(pts.last.x, pts.last.y);
  var best = (a - b).distance;
  final step = math.max(1, pts.length ~/ 40);
  for (var i = 0; i < pts.length; i += step) {
    for (var j = i + step; j < pts.length; j += step) {
      final pa = Offset(pts[i].x, pts[i].y);
      final pb = Offset(pts[j].x, pts[j].y);
      final d = (pa - pb).distance;
      if (d > best) {
        best = d;
        a = pa;
        b = pb;
      }
    }
  }
  return (a, b);
}

/// Distinct vertices of a shape stroke (drops closing duplicate and
/// dense curve samples by corner detection).
List<Offset> strokeVertices(Stroke s) {
  final pts = [for (final p in s.points) Offset(p.x, p.y)];
  if (pts.length < 3) return pts;
  final out = <Offset>[pts.first];
  for (var i = 1; i < pts.length - 1; i++) {
    final u = _unit(pts[i] - pts[i - 1]);
    final v = _unit(pts[i + 1] - pts[i]);
    final turn = (u.dx * v.dx + u.dy * v.dy).clamp(-1.0, 1.0);
    if (turn < 0.92 && (pts[i] - out.last).distance > 8) out.add(pts[i]);
  }
  if ((pts.last - out.first).distance > 8) out.add(pts.last);
  return out;
}

/// Approximate a stroke as a circle; null when radii vary too much.
({Offset center, double radius})? strokeCircle(Stroke s) {
  if (s.points.length < 12) return null;
  var cx = 0.0, cy = 0.0;
  for (final p in s.points) {
    cx += p.x;
    cy += p.y;
  }
  final center = Offset(cx / s.points.length, cy / s.points.length);
  final radii = [
    for (final p in s.points) (Offset(p.x, p.y) - center).distance,
  ];
  final mean = radii.reduce((a, b) => a + b) / radii.length;
  if (mean < 18) return null;
  final variance =
      radii.fold(0.0, (a, r) => a + (r - mean) * (r - mean)) / radii.length;
  if (math.sqrt(variance) > mean * 0.14) return null;
  return (center: center, radius: mean);
}

/// Circle/arc point list for compass drawing.
List<InkPoint> circlePoints(
  Offset center,
  double radius, {
  double startDeg = 0,
  double sweepDeg = 360,
  double pressure = 0.5,
}) {
  final steps = math.max(16, (sweepDeg.abs() / 4).ceil());
  return [
    for (var i = 0; i <= steps; i++)
      InkPoint(
        center.dx +
            radius *
                math.cos((startDeg + sweepDeg * i / steps) * math.pi / 180),
        center.dy +
            radius *
                math.sin((startDeg + sweepDeg * i / steps) * math.pi / 180),
        pressure: pressure,
      ),
  ];
}
