import 'dart:math' as math;
import 'dart:ui';

import '../models/models.dart';

/// Vector ink engine: smoothing, pressure-aware rendering, erasing and
/// undo/redo. Kept independent from the editor UI so it can be replaced
/// (e.g. by a PencilKit-backed renderer on iOS) without touching screens.

/// Chaikin corner-cutting; keeps endpoints, removes hand jitter while
/// preserving the writer's intent. [iterations] 1 is enough at 120Hz input.
List<InkPoint> smoothPoints(List<InkPoint> pts, {int iterations = 1}) {
  var current = pts;
  for (var k = 0; k < iterations; k++) {
    if (current.length < 3) return current;
    final out = <InkPoint>[current.first];
    for (var i = 0; i < current.length - 1; i++) {
      final a = current[i], b = current[i + 1];
      out.add(
        InkPoint(
          a.x * 0.75 + b.x * 0.25,
          a.y * 0.75 + b.y * 0.25,
          pressure: a.pressure * 0.75 + b.pressure * 0.25,
          tilt: a.tilt,
          t: a.t,
        ),
      );
      out.add(
        InkPoint(
          a.x * 0.25 + b.x * 0.75,
          a.y * 0.25 + b.y * 0.75,
          pressure: a.pressure * 0.25 + b.pressure * 0.75,
          tilt: b.tilt,
          t: b.t,
        ),
      );
    }
    out.add(current.last);
    current = out;
  }
  return current;
}

/// Drop points closer than [minDistance] (in canvas points) to the previous
/// kept point; keeps storage small on high-rate styluses.
List<InkPoint> thinPoints(List<InkPoint> pts, {double minDistance = 0.6}) {
  if (pts.length < 3) return pts;
  final out = <InkPoint>[pts.first];
  for (var i = 1; i < pts.length - 1; i++) {
    if (pts[i].distanceTo(out.last) >= minDistance) out.add(pts[i]);
  }
  out.add(pts.last);
  return out;
}

double strokeWidthAt(Stroke s, InkPoint p) {
  final base = s.width * s.pen.widthMultiplier;
  if (!s.pen.pressureSensitive) return base;
  // Fountain/brush: light touch = hairline, firm press = full width.
  final f = s.pen == PenType.brush
      ? 0.25 + 1.5 * p.pressure
      : 0.45 + 0.9 * p.pressure;
  return math.max(0.4, base * f);
}

/// Paint one stroke. Pressure-sensitive pens are drawn as per-segment lines
/// with round caps; constant-width pens use a single smooth path.
void paintStroke(Canvas canvas, Stroke s) {
  if (s.points.isEmpty) return;
  final base = Color(s.colorValue);
  final color = base.withValues(alpha: base.a * s.pen.opacity);
  final paint = Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..isAntiAlias = true;
  if (s.pen == PenType.highlighter) {
    paint.blendMode = BlendMode.multiply;
  }
  final pts = s.points;
  if (pts.length == 1) {
    paint.style = PaintingStyle.fill;
    canvas.drawCircle(
      Offset(pts.first.x, pts.first.y),
      strokeWidthAt(s, pts.first) / 2,
      paint,
    );
    return;
  }
  if (s.shape) {
    // Shape strokes: exact straight segments, sharp corners, even width.
    paint.strokeWidth = s.width * s.pen.widthMultiplier;
    final path = Path()..moveTo(pts.first.x, pts.first.y);
    for (var i = 1; i < pts.length; i++) {
      path.lineTo(pts[i].x, pts[i].y);
    }
    canvas.drawPath(path, paint);
    return;
  }
  if (s.pen.pressureSensitive) {
    for (var i = 0; i < pts.length - 1; i++) {
      paint.strokeWidth =
          (strokeWidthAt(s, pts[i]) + strokeWidthAt(s, pts[i + 1])) / 2;
      canvas.drawLine(
        Offset(pts[i].x, pts[i].y),
        Offset(pts[i + 1].x, pts[i + 1].y),
        paint,
      );
    }
    return;
  }
  paint.strokeWidth = strokeWidthAt(s, pts.first);
  final path = Path()..moveTo(pts.first.x, pts.first.y);
  for (var i = 1; i < pts.length - 1; i++) {
    final mid = Offset(
      (pts[i].x + pts[i + 1].x) / 2,
      (pts[i].y + pts[i + 1].y) / 2,
    );
    path.quadraticBezierTo(pts[i].x, pts[i].y, mid.dx, mid.dy);
  }
  path.lineTo(pts.last.x, pts.last.y);
  canvas.drawPath(path, paint);
}

/// Partial eraser: removes the parts of [strokes] within [radius] of [center],
/// splitting strokes into surviving runs. Returns a new list.
List<Stroke> erasePartial(
  List<Stroke> strokes,
  InkPoint center,
  double radius,
) {
  final out = <Stroke>[];
  for (final s in strokes) {
    if (s.distanceToPoint(center) > radius + s.width) {
      out.add(s);
      continue;
    }
    var run = <InkPoint>[];
    void flush() {
      if (run.length >= 2) out.add(s.copyWithPoints(run));
      run = <InkPoint>[];
    }

    for (final p in s.points) {
      if (p.distanceTo(center) <= radius) {
        flush();
      } else {
        run.add(p);
      }
    }
    flush();
  }
  return out;
}

/// Stroke eraser: removes whole strokes touched by the eraser.
List<Stroke> eraseStrokes(
  List<Stroke> strokes,
  InkPoint center,
  double radius,
) {
  return strokes
      .where((s) => s.distanceToPoint(center) > radius + s.width / 2)
      .toList();
}

/// Lasso selection: strokes whose center lies inside [polygon].
List<Stroke> strokesInPolygon(List<Stroke> strokes, List<InkPoint> polygon) {
  if (polygon.length < 3) return const [];
  bool inside(InkPoint p) {
    var result = false;
    var j = polygon.length - 1;
    for (var i = 0; i < polygon.length; i++) {
      final a = polygon[i], b = polygon[j];
      if ((a.y > p.y) != (b.y > p.y) &&
          p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x) {
        result = !result;
      }
      j = i;
    }
    return result;
  }

  return strokes.where((s) {
    if (s.points.isEmpty) return false;
    final cx = s.points.fold(0.0, (a, p) => a + p.x) / s.points.length;
    final cy = s.points.fold(0.0, (a, p) => a + p.y) / s.points.length;
    return inside(InkPoint(cx, cy));
  }).toList();
}

/// Undo/redo over stroke-list snapshots for one page.
class StrokeHistory {
  StrokeHistory({this.limit = 100});
  final int limit;
  final List<List<Stroke>> _undo = [];
  final List<List<Stroke>> _redo = [];

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  /// Call with the stroke list *before* a mutation.
  void push(List<Stroke> before) {
    _undo.add(List.of(before));
    if (_undo.length > limit) _undo.removeAt(0);
    _redo.clear();
  }

  List<Stroke>? undo(List<Stroke> current) {
    if (_undo.isEmpty) return null;
    _redo.add(List.of(current));
    return _undo.removeLast();
  }

  List<Stroke>? redo(List<Stroke> current) {
    if (_redo.isEmpty) return null;
    _undo.add(List.of(current));
    return _redo.removeLast();
  }

  void clear() {
    _undo.clear();
    _redo.clear();
  }
}

/// Shape recognition: if a finished freehand stroke is clearly a straight
/// line, rectangle or ellipse, return the cleaned-up point list; otherwise
/// return null and keep the original stroke. Thresholds are deliberately
/// strict so ordinary handwriting is not converted by mistake:
/// lines must be long and nearly perfectly straight, closed shapes must be
/// large, actually closed, and hug the ideal outline closely.
List<InkPoint>? recognizeShape(List<InkPoint> pts) {
  if (pts.length < 8) return null;
  var pathLen = 0.0;
  var l = double.infinity, t = double.infinity;
  var r = -double.infinity, b = -double.infinity;
  for (var i = 0; i < pts.length; i++) {
    final p = pts[i];
    l = math.min(l, p.x);
    t = math.min(t, p.y);
    r = math.max(r, p.x);
    b = math.max(b, p.y);
    if (i > 0) pathLen += p.distanceTo(pts[i - 1]);
  }
  final w = r - l, h = b - t;
  final first = pts.first, last = pts.last;
  final chord = first.distanceTo(last);
  final pressure = pts.fold(0.0, (a, p) => a + p.pressure) / pts.length;

  // Straight line: long, and every point close to the endpoint segment.
  if (pathLen >= 70 && chord / pathLen > 0.97) {
    final tol = math.max(3.0, pathLen * 0.03);
    var straight = true;
    for (final p in pts) {
      if (Stroke.segmentDistance(p, first, last) > tol) {
        straight = false;
        break;
      }
    }
    if (straight) {
      return [
        InkPoint(first.x, first.y, pressure: pressure),
        InkPoint(last.x, last.y, pressure: pressure),
      ];
    }
  }

  // Closed shapes must be sizeable and actually closed.
  if (w < 50 || h < 50) return null;
  if (chord > math.max(w, h) * 0.18) return null;

  // Rectangle: points hug the bounding-box perimeter and all four corners
  // are visited (an ellipse never reaches the corners).
  final tol = math.max(6.0, math.min(w, h) * 0.07);
  var onPerimeter = 0;
  final cornersHit = List<bool>.filled(4, false);
  for (final p in pts) {
    final edgeDist = math.min(
      math.min(p.x - l, r - p.x),
      math.min(p.y - t, b - p.y),
    );
    if (edgeDist <= tol) onPerimeter++;
    final cornerTol = math.max(w, h) * 0.16;
    if (p.distanceTo(InkPoint(l, t)) <= cornerTol) cornersHit[0] = true;
    if (p.distanceTo(InkPoint(r, t)) <= cornerTol) cornersHit[1] = true;
    if (p.distanceTo(InkPoint(r, b)) <= cornerTol) cornersHit[2] = true;
    if (p.distanceTo(InkPoint(l, b)) <= cornerTol) cornersHit[3] = true;
  }
  if (onPerimeter / pts.length > 0.9 && cornersHit.every((c) => c)) {
    return [
      InkPoint(l, t, pressure: pressure),
      InkPoint(r, t, pressure: pressure),
      InkPoint(r, b, pressure: pressure),
      InkPoint(l, b, pressure: pressure),
      InkPoint(l, t, pressure: pressure),
    ];
  }

  // Ellipse: points lie on the inscribed ellipse and cover all quadrants.
  final cx = (l + r) / 2, cy = (t + b) / 2;
  final rx = w / 2, ry = h / 2;
  var onEllipse = 0;
  final quadrants = List<bool>.filled(4, false);
  for (final p in pts) {
    final nx = (p.x - cx) / rx, ny = (p.y - cy) / ry;
    final v = nx * nx + ny * ny;
    if ((v - 1).abs() < 0.3) onEllipse++;
    quadrants[(p.x >= cx ? 1 : 0) + (p.y >= cy ? 2 : 0)] = true;
  }
  if (onEllipse / pts.length > 0.88 && quadrants.every((q) => q)) {
    return [
      for (var i = 0; i <= 48; i++)
        InkPoint(
          cx + rx * math.cos(i / 48 * 2 * math.pi),
          cy + ry * math.sin(i / 48 * 2 * math.pi),
          pressure: pressure,
        ),
    ];
  }
  return null;
}
