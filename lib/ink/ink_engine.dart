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

/// Actual painted width (canvas units) for a pen at [pressure].
/// Single source of truth so the hover circle can match the line.
double strokeWidthFor(PenType pen, double width, double pressure) {
  final base = width * pen.widthMultiplier;
  if (!pen.pressureSensitive) return base;
  // Strong contrast: fountain goes hairline→broad, brush even more so.
  final f = switch (pen) {
    PenType.brush => 0.12 + 1.9 * pressure,
    PenType.fountain => 0.22 + 1.55 * pressure,
    _ => 0.55 + 0.75 * pressure, // pencil
  };
  return math.max(0.35, base * f);
}

/// Segment speed in canvas units per millisecond (0 when untimed).
double _segmentSpeed(InkPoint a, InkPoint b) {
  final dt = b.t - a.t;
  if (dt <= 0) return 0;
  return a.distanceTo(b) / dt;
}

double strokeWidthAt(Stroke s, InkPoint p) =>
    strokeWidthFor(s.pen, s.width, p.pressure);

/// Paint one stroke. Each pen has a distinct character:
/// ball = even smooth line, fountain = pressure width + ink density,
/// pencil = graphite grain, mechanical = fine even line,
/// brush = tapered entry/exit with pressure+speed width,
/// highlighter = wide translucent square-edged band.
/// [fast] is for the live stroke while drawing: skips grain/texture so
/// the pen tip never lags; the committed stroke paints full quality.
/// Cached outline paths for even-width strokes. Building the smoothed
/// path was repeated on every repaint; the path only depends on the
/// points, so reuse it until the points change (count/endpoint check,
/// same validation as Stroke.bounds).
final Expando<(int, InkPoint?, InkPoint?, Path)> _pathCache = Expando();

Path _cachedPath(Stroke s, Path Function() build) {
  final pts = s.points;
  final hit = _pathCache[s];
  if (hit != null &&
      hit.$1 == pts.length &&
      identical(hit.$2, pts.isEmpty ? null : pts.first) &&
      identical(hit.$3, pts.isEmpty ? null : pts.last)) {
    return hit.$4;
  }
  final path = build();
  _pathCache[s] = (
    pts.length,
    pts.isEmpty ? null : pts.first,
    pts.isEmpty ? null : pts.last,
    path,
  );
  return path;
}

void paintStroke(Canvas canvas, Stroke s, {bool fast = false}) {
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
    // Square-edged band like a real marker chisel tip.
    paint.strokeCap = StrokeCap.butt;
    paint.strokeJoin = StrokeJoin.miter;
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
    final path = _cachedPath(s, () {
      final path = Path()..moveTo(pts.first.x, pts.first.y);
      for (var i = 1; i < pts.length; i++) {
        path.lineTo(pts[i].x, pts[i].y);
      }
      return path;
    });
    canvas.drawPath(path, paint);
    return;
  }
  if (s.pen == PenType.pencil && !fast) {
    _paintPencil(canvas, s, base);
    return;
  }
  if (s.pen.pressureSensitive) {
    final n = pts.length - 1;
    for (var i = 0; i < n; i++) {
      final a = pts[i], b = pts[i + 1];
      var w = (strokeWidthAt(s, a) + strokeWidthAt(s, b)) / 2;
      var alpha = base.a * s.pen.opacity;
      if (s.pen == PenType.fountain) {
        // Ink density: pale on light touch, deep when pressed/slow.
        final pressure = (a.pressure + b.pressure) / 2;
        final slow = (1 - _segmentSpeed(a, b) * 1.6).clamp(0.0, 1.0);
        alpha *= 0.55 + 0.45 * math.max(pressure, slow * 0.8);
      } else if (s.pen == PenType.brush) {
        // 入り抜き: taper at both ends; fast strokes thin out.
        final endTaper = math.min(
          math.min(1.0, (i + 1) / 6),
          math.min(1.0, (n - i) / 6),
        );
        final speedThin = (1 - _segmentSpeed(a, b) * 0.55).clamp(0.35, 1.0);
        w *= (0.25 + 0.75 * endTaper) * speedThin;
      } else if (s.pen == PenType.pencil && fast) {
        // Live pencil: one translucent line, grain appears on commit.
        alpha *= 0.55 + 0.45 * (a.pressure + b.pressure) / 2;
      }
      paint
        ..color = base.withValues(alpha: alpha.clamp(0.0, 1.0))
        ..strokeWidth = math.max(0.35, w);
      canvas.drawLine(Offset(a.x, a.y), Offset(b.x, b.y), paint);
    }
    return;
  }
  paint.strokeWidth = strokeWidthAt(s, pts.first);
  final path = _cachedPath(s, () {
    final path = Path()..moveTo(pts.first.x, pts.first.y);
    for (var i = 1; i < pts.length - 1; i++) {
      final mid = Offset(
        (pts[i].x + pts[i + 1].x) / 2,
        (pts[i].y + pts[i + 1].y) / 2,
      );
      path.quadraticBezierTo(pts[i].x, pts[i].y, mid.dx, mid.dy);
    }
    path.lineTo(pts.last.x, pts.last.y);
    return path;
  });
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

/// Undo/redo over page snapshots: strokes plus (optionally) text boxes,
/// so eraser-deleting a text box can be undone too. Callers that only
/// pass strokes keep the old behaviour (texts untouched).
class StrokeHistory {
  StrokeHistory({this.limit = 100});
  final int limit;
  final List<(List<Stroke>, List<TextItem>?)> _undo = [];
  final List<(List<Stroke>, List<TextItem>?)> _redo = [];

  /// Text snapshot restored by the most recent undo/redo, or null when
  /// that snapshot did not include texts.
  List<TextItem>? restoredTexts;

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  static List<TextItem>? _copyTexts(List<TextItem>? texts) =>
      texts?.map((t) => t.copy()).toList();

  /// Call with the stroke list *before* a mutation.
  void push(List<Stroke> before, {List<TextItem>? texts}) {
    _undo.add((List.of(before), _copyTexts(texts)));
    if (_undo.length > limit) _undo.removeAt(0);
    _redo.clear();
  }

  List<Stroke>? undo(List<Stroke> current, {List<TextItem>? currentTexts}) {
    if (_undo.isEmpty) return null;
    _redo.add((List.of(current), _copyTexts(currentTexts)));
    final (strokes, texts) = _undo.removeLast();
    restoredTexts = texts;
    return strokes;
  }

  List<Stroke>? redo(List<Stroke> current, {List<TextItem>? currentTexts}) {
    if (_redo.isEmpty) return null;
    _undo.add((List.of(current), _copyTexts(currentTexts)));
    final (strokes, texts) = _redo.removeLast();
    restoredTexts = texts;
    return strokes;
  }

  void clear() {
    _undo.clear();
    _redo.clear();
    restoredTexts = null;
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

/// Deterministic 0..1 hash from coordinates, so pencil grain is stable
/// across repaints (no flickering) without storing extra data.
double _grainHash(double x, double y, int salt) {
  var h = math.sin(x * 127.1 + y * 311.7 + salt * 74.7) * 43758.5453;
  h = h - h.floorToDouble();
  return h;
}

/// Pencil texture: graphite grain instead of a clean vector line.
/// - Darkness follows pressure (light touch = pale, firm = dark).
/// - Each segment is drawn as a few offset hairlines with varying alpha,
///   plus tiny speckles scattered around the core, so edges look rough
///   and papery rather than smooth. Mechanical pencil stays a crisp,
///   even line by contrast.
/// Work is bounded: speckles are spaced by distance and capped per segment.
void _paintPencil(Canvas canvas, Stroke s, Color base) {
  final pts = s.points;
  final paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..isAntiAlias = true;
  final dot = Paint()
    ..style = PaintingStyle.fill
    ..isAntiAlias = true;
  for (var i = 0; i < pts.length - 1; i++) {
    final a = pts[i], b = pts[i + 1];
    final pressure = ((a.pressure + b.pressure) / 2).clamp(0.0, 1.0);
    final width = math.max(0.5, s.width * (0.55 + 0.75 * pressure));
    final darkness = (0.22 + 0.73 * pressure) * base.a;
    final dx = b.x - a.x, dy = b.y - a.y;
    final len = math.sqrt(dx * dx + dy * dy);
    final nx = len == 0 ? 0.0 : -dy / len;
    final ny = len == 0 ? 0.0 : dx / len;

    // Core + two offset hairlines with uneven alpha (the "scratch").
    for (var pass = 0; pass < 3; pass++) {
      final off = (pass - 1) * width * 0.28;
      final jitter = (_grainHash(a.x, a.y, i * 3 + pass) - 0.5) * 0.35;
      paint
        ..color = base.withValues(
          alpha: (darkness * (pass == 1 ? 0.85 : 0.38 + jitter)).clamp(
            0.0,
            1.0,
          ),
        )
        ..strokeWidth = pass == 1 ? width * 0.72 : width * 0.4;
      canvas.drawLine(
        Offset(a.x + nx * off, a.y + ny * off),
        Offset(b.x + nx * off, b.y + ny * off),
        paint,
      );
    }

    // Graphite speckles around the line; denser/darker with pressure.
    if (len > 0.5) {
      final steps = math.min(14, (len / 1.7).ceil());
      for (var k = 0; k < steps; k++) {
        final t = (k + _grainHash(a.x + k, b.y, i)) / steps;
        final spread =
            (_grainHash(b.x, a.y + k, i * 7 + k) - 0.5) * width * 1.5;
        final r = 0.35 + _grainHash(a.y, b.x + k, k) * width * 0.22;
        dot.color = base.withValues(
          alpha:
              (darkness * (0.25 + 0.55 * _grainHash(a.x + k * 3, b.y, i + k)))
                  .clamp(0.0, 1.0),
        );
        canvas.drawCircle(
          Offset(a.x + dx * t + nx * spread, a.y + dy * t + ny * spread),
          r,
          dot,
        );
      }
    }
  }
}

/// Apply the user's smoothing strength to a finished stroke.
/// 0 = raw points (light thinning only), 1 = standard Chaikin,
/// 2 = strong (double Chaikin + spike removal) for shaky lines.
/// Pressure/timing of kept points is preserved.
List<InkPoint> smoothStrokePoints(List<InkPoint> pts, double strength) {
  if (pts.length < 3) return pts;
  if (strength <= 0.05) return thinPoints(pts, minDistance: 0.35);
  var out = thinPoints(pts, minDistance: strength > 1.4 ? 1.1 : 0.6);
  if (strength > 1.4) out = _removeSpikes(out);
  out = smoothPoints(out, iterations: strength > 1.4 ? 2 : 1);
  return out;
}

/// Drop single-point spikes (a point far from the midpoint of its
/// neighbours), a common stylus glitch.
List<InkPoint> _removeSpikes(List<InkPoint> pts) {
  if (pts.length < 3) return pts;
  final out = <InkPoint>[pts.first];
  for (var i = 1; i < pts.length - 1; i++) {
    final midX = (pts[i - 1].x + pts[i + 1].x) / 2;
    final midY = (pts[i - 1].y + pts[i + 1].y) / 2;
    final dev = math.sqrt(
      math.pow(pts[i].x - midX, 2) + math.pow(pts[i].y - midY, 2),
    );
    final span = pts[i - 1].distanceTo(pts[i + 1]);
    if (dev > math.max(7, span * 0.42)) continue;
    out.add(pts[i]);
  }
  out.add(pts.last);
  return out;
}
