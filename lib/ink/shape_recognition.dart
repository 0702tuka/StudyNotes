import 'dart:math' as math;

import '../models/models.dart';

/// Geometric hand-drawn shape recognition (Phase 2).
///
/// Pure geometry: Ramer–Douglas–Peucker vertex detection, algebraic
/// circle fitting, quadratic (parabola) fitting and polygon
/// classification. Returns cleaned vector points the editor stores as an
/// editable shape stroke. Thresholds stay strict so handwriting is not
/// converted by mistake; the hold-to-snap gesture uses the same code.
enum RecognizedShape {
  line('直線'),
  circle('円'),
  ellipse('楕円'),
  triangle('三角形'),
  equilateral('正三角形'),
  isosceles('二等辺三角形'),
  rightTriangle('直角三角形'),
  quadrilateral('四角形'),
  square('正方形'),
  rectangle('長方形'),
  parallelogram('平行四辺形'),
  rhombus('ひし形'),
  trapezoid('台形'),
  polygon('多角形'),
  arrow('矢印'),
  star('星形'),
  arc('円弧'),
  parabola('放物線');

  const RecognizedShape(this.label);
  final String label;
}

class ShapeResult {
  const ShapeResult(this.kind, this.points);
  final RecognizedShape kind;
  final List<InkPoint> points;
}

typedef _P = ({double x, double y});

_P _p(InkPoint p) => (x: p.x, y: p.y);
double _dist(_P a, _P b) =>
    math.sqrt(math.pow(a.x - b.x, 2) + math.pow(a.y - b.y, 2));
_P _sub(_P a, _P b) => (x: a.x - b.x, y: a.y - b.y);
double _dot(_P a, _P b) => a.x * b.x + a.y * b.y;
double _cross(_P a, _P b) => a.x * b.y - a.y * b.x;
double _len(_P a) => math.sqrt(_dot(a, a));

/// Ramer–Douglas–Peucker simplification.
List<_P> _rdp(List<_P> pts, double eps) {
  if (pts.length < 3) return List.of(pts);
  final keep = List<bool>.filled(pts.length, false);
  keep[0] = keep[pts.length - 1] = true;
  void rec(int lo, int hi) {
    if (hi <= lo + 1) return;
    final a = pts[lo], b = pts[hi];
    final ab = _sub(b, a);
    final len = _len(ab);
    var worst = -1.0;
    var worstI = -1;
    for (var i = lo + 1; i < hi; i++) {
      final d = len == 0
          ? _dist(pts[i], a)
          : _cross(ab, _sub(pts[i], a)).abs() / len;
      if (d > worst) {
        worst = d;
        worstI = i;
      }
    }
    if (worst > eps && worstI > 0) {
      keep[worstI] = true;
      rec(lo, worstI);
      rec(worstI, hi);
    }
  }

  rec(0, pts.length - 1);
  return [
    for (var i = 0; i < pts.length; i++)
      if (keep[i]) pts[i],
  ];
}

/// Vertices of a closed stroke: rotate so the farthest point from the
/// centroid is first, then RDP and drop near-duplicate corners.
List<_P> _closedVertices(List<_P> pts, double eps) {
  final c = _centroid(pts);
  var start = 0;
  var best = -1.0;
  for (var i = 0; i < pts.length; i++) {
    final d = _dist(pts[i], c);
    if (d > best) {
      best = d;
      start = i;
    }
  }
  final rotated = [...pts.sublist(start), ...pts.sublist(0, start)];
  rotated.add(rotated.first);
  var verts = _rdp(rotated, eps);
  if (verts.length > 1 && _dist(verts.first, verts.last) < eps * 1.5) {
    verts = verts.sublist(0, verts.length - 1);
  }
  // Merge vertices that ended up very close together.
  final merged = <_P>[];
  for (final v in verts) {
    if (merged.isEmpty || _dist(v, merged.last) >= eps * 0.9) merged.add(v);
  }
  if (merged.length > 1 && _dist(merged.first, merged.last) < eps * 0.9) {
    merged.removeLast();
  }
  return merged;
}

_P _centroid(List<_P> pts) {
  var x = 0.0, y = 0.0;
  for (final p in pts) {
    x += p.x;
    y += p.y;
  }
  return (x: x / pts.length, y: y / pts.length);
}

/// Algebraic (Kåsa) circle fit. Returns (center, radius, rms radial error).
(_P, double, double)? _fitCircle(List<_P> pts) {
  final n = pts.length;
  var sx = 0.0, sy = 0.0, sxx = 0.0, syy = 0.0, sxy = 0.0;
  var sxz = 0.0, syz = 0.0, sz = 0.0;
  for (final p in pts) {
    final z = p.x * p.x + p.y * p.y;
    sx += p.x;
    sy += p.y;
    sxx += p.x * p.x;
    syy += p.y * p.y;
    sxy += p.x * p.y;
    sxz += p.x * z;
    syz += p.y * z;
    sz += z;
  }
  // Solve [[sxx,sxy,sx],[sxy,syy,sy],[sx,sy,n]] * [A,B,C] = [sxz,syz,sz]
  final a = [
    [sxx, sxy, sx, sxz],
    [sxy, syy, sy, syz],
    [sx, sy, n.toDouble(), sz],
  ];
  for (var col = 0; col < 3; col++) {
    var piv = col;
    for (var r = col + 1; r < 3; r++) {
      if (a[r][col].abs() > a[piv][col].abs()) piv = r;
    }
    if (a[piv][col].abs() < 1e-9) return null;
    final tmp = a[col];
    a[col] = a[piv];
    a[piv] = tmp;
    for (var r = 0; r < 3; r++) {
      if (r == col) continue;
      final f = a[r][col] / a[col][col];
      for (var c = col; c < 4; c++) {
        a[r][c] -= f * a[col][c];
      }
    }
  }
  final A = a[0][3] / a[0][0], B = a[1][3] / a[1][1], C = a[2][3] / a[2][2];
  final center = (x: A / 2, y: B / 2);
  final r2 = C + center.x * center.x + center.y * center.y;
  if (r2 <= 0) return null;
  final r = math.sqrt(r2);
  var err = 0.0;
  for (final p in pts) {
    final d = _dist(p, center) - r;
    err += d * d;
  }
  return (center, r, math.sqrt(err / n));
}

List<InkPoint> _toInk(List<_P> pts, double pressure, {bool close = false}) {
  final out = [for (final p in pts) InkPoint(p.x, p.y, pressure: pressure)];
  if (close && out.isNotEmpty) out.add(out.first);
  return out;
}

_P _snapGrid(_P p, double grid) => grid <= 0
    ? p
    : (x: (p.x / grid).round() * grid, y: (p.y / grid).round() * grid);

/// Snap a direction to horizontal/vertical/45° when within ~4°.
_P _snapAngleEnd(_P a, _P b) {
  final d = _sub(b, a);
  final len = _len(d);
  if (len == 0) return b;
  final ang = math.atan2(d.y, d.x);
  const step = math.pi / 4;
  final snapped = (ang / step).round() * step;
  if ((ang - snapped).abs() < 0.07) {
    return (x: a.x + len * math.cos(snapped), y: a.y + len * math.sin(snapped));
  }
  return b;
}

double _angleAt(_P v, _P a, _P b) {
  final u = _sub(a, v), w = _sub(b, v);
  final lu = _len(u), lw = _len(w);
  if (lu == 0 || lw == 0) return 0;
  return math.acos((_dot(u, w) / (lu * lw)).clamp(-1.0, 1.0));
}

/// Recognize a finished freehand stroke. [grid] > 0 snaps result
/// vertices to that spacing (canvas units).
ShapeResult? recognizeShapeV2(List<InkPoint> raw, {double grid = 0}) {
  if (raw.length < 8) return null;
  final pts = [for (final p in raw) _p(p)];
  final pressure = raw.fold(0.0, (a, p) => a + p.pressure) / raw.length;
  var pathLen = 0.0;
  var l = double.infinity, t = double.infinity;
  var r = -double.infinity, b = -double.infinity;
  for (var i = 0; i < pts.length; i++) {
    l = math.min(l, pts[i].x);
    t = math.min(t, pts[i].y);
    r = math.max(r, pts[i].x);
    b = math.max(b, pts[i].y);
    if (i > 0) pathLen += _dist(pts[i], pts[i - 1]);
  }
  final w = r - l, h = b - t;
  final diag = math.sqrt(w * w + h * h);
  if (diag < 36) return null;
  final first = pts.first, last = pts.last;
  final chord = _dist(first, last);
  final closed = chord < math.max(w, h) * 0.22 && pathLen > diag * 1.6;

  ShapeResult result(RecognizedShape kind, List<_P> out, {bool close = false}) {
    final snapped = [for (final p in out) _snapGrid(p, grid)];
    return ShapeResult(kind, _toInk(snapped, pressure, close: close));
  }

  // ---- Arrow: A -> tip -> barb -> tip -> barb (single stroke) ----
  final simple = _rdp(pts, math.max(4, diag * 0.028));
  if (!closed && simple.length >= 4 && simple.length <= 9) {
    // Tip = vertex farthest from the start.
    var tipI = 1;
    for (var i = 2; i < simple.length; i++) {
      if (_dist(simple[i], simple.first) > _dist(simple[tipI], simple.first)) {
        tipI = i;
      }
    }
    final shaft = _dist(simple.first, simple[tipI]);
    if (tipI >= 1 && tipI < simple.length - 1 && shaft > 60) {
      final barbs = simple.sublist(tipI + 1);
      final realBarbs =
          barbs.where((p) => _dist(p, simple[tipI]) > 12).length;
      final barbOk = barbs.every(
        (p) => _dist(p, simple[tipI]) < shaft * 0.45,
      );
      if (barbOk && realBarbs >= 2) {
        final tip = _snapAngleEnd(simple.first, simple[tipI]);
        final dir = _sub(tip, simple.first);
        final u = (x: dir.x / _len(dir), y: dir.y / _len(dir));
        final n = (x: -u.y, y: u.x);
        final head = math.min(30.0, shaft * 0.28);
        _P barb(double s) => (
          x: tip.x - u.x * head + n.x * head * 0.45 * s,
          y: tip.y - u.y * head + n.y * head * 0.45 * s,
        );
        return result(RecognizedShape.arrow, [
          simple.first,
          tip,
          barb(1),
          tip,
          barb(-1),
        ]);
      }
    }
  }

  // ---- Straight line ----
  if (pathLen >= 60 && chord / pathLen > 0.96) {
    final tol = math.max(3.5, pathLen * 0.035);
    var straight = true;
    for (final p in pts) {
      final ab = _sub(last, first);
      final d = _cross(ab, _sub(p, first)).abs() / math.max(1, _len(ab));
      if (d > tol) {
        straight = false;
        break;
      }
    }
    if (straight) {
      return result(RecognizedShape.line, [first, _snapAngleEnd(first, last)]);
    }
  }

  if (!closed) {
    // ---- Arc: fits a circle, partial angular span ----
    final fit = _fitCircle(pts);
    if (fit != null) {
      final (center, radius, err) = fit;
      if (radius > 24 && err < math.max(4, radius * 0.05)) {
        var span = 0.0;
        var prev = math.atan2(pts.first.y - center.y, pts.first.x - center.x);
        for (final p in pts.skip(1)) {
          final a = math.atan2(p.y - center.y, p.x - center.x);
          var d = a - prev;
          while (d > math.pi) {
            d -= 2 * math.pi;
          }
          while (d < -math.pi) {
            d += 2 * math.pi;
          }
          span += d;
          prev = a;
        }
        final deg = span.abs() * 180 / math.pi;
        if (deg > 35 && deg < 330) {
          final startA = math.atan2(
            pts.first.y - center.y,
            pts.first.x - center.x,
          );
          final steps = math.max(12, (deg / 6).round());
          return result(RecognizedShape.arc, [
            for (var i = 0; i <= steps; i++)
              (
                x: center.x + radius * math.cos(startA + span * i / steps),
                y: center.y + radius * math.sin(startA + span * i / steps),
              ),
          ]);
        }
      }
    }
    // ---- Parabola: quadratic fit (vertical or horizontal axis) ----
    final par = _fitParabola(pts);
    if (par != null) return result(RecognizedShape.parabola, par);
    return null;
  }

  // ---- Closed shapes ----
  if (w < 40 || h < 40) return null;
  var verts = _closedVertices(pts, math.max(6, diag * 0.055));
  // Jitter can split one corner into two vertices; retry coarser when
  // that would turn a triangle/quadrilateral into a "polygon".
  if (verts.length == 5 || verts.length == 6) {
    final coarser = _closedVertices(pts, math.max(9, diag * 0.085));
    if (coarser.length == 3 || coarser.length == 4) verts = coarser;
  }

  // Drop near-collinear vertices (jitter splitting a straight edge).
  var pruned = true;
  while (pruned && verts.length > 3) {
    pruned = false;
    for (var i = 0; i < verts.length; i++) {
      final prev = verts[(i - 1 + verts.length) % verts.length];
      final cur = verts[i];
      final next = verts[(i + 1) % verts.length];
      if (_angleAt(cur, prev, next) > 2.85) {
        verts = [...verts]..removeAt(i);
        pruned = true;
        break;
      }
    }
  }

  // Star: >=8 vertices alternating outer/inner radius, 5 outer peaks.
  if (verts.length >= 8) {
    final c = _centroid(verts);
    final radii = [for (final v in verts) _dist(v, c)];
    final maxR = radii.reduce(math.max), minR = radii.reduce(math.min);
    var peaks = 0;
    for (var i = 0; i < radii.length; i++) {
      final prev = radii[(i - 1 + radii.length) % radii.length];
      final next = radii[(i + 1) % radii.length];
      if (radii[i] > prev && radii[i] > next && radii[i] > maxR * 0.8) {
        peaks++;
      }
    }
    if (peaks >= 4 && peaks <= 6 && minR < maxR * 0.72) {
      // Regularize to a 5-point star keeping orientation/scale.
      final outer = [
        for (var i = 0; i < verts.length; i++)
          if (radii[i] > maxR * 0.8) verts[i],
      ];
      final startA = math.atan2(outer.first.y - c.y, outer.first.x - c.x);
      final innerR = maxR * 0.42;
      return result(RecognizedShape.star, [
        for (var i = 0; i < 10; i++)
          (
            x:
                c.x +
                (i.isEven ? maxR : innerR) * math.cos(startA + i * math.pi / 5),
            y:
                c.y +
                (i.isEven ? maxR : innerR) * math.sin(startA + i * math.pi / 5),
          ),
      ], close: true);
    }
  }

  // Circle / ellipse when many vertices or a very good radial fit and
  // the polygon reading is not clearly triangular/quadrilateral.
  final fit = _fitCircle(pts);
  final aspect = w / h;
  if (verts.length >= 7) {
    if (aspect > 0.82 && aspect < 1.22 && fit != null) {
      final (center, radius, err) = fit;
      if (err < math.max(5, radius * 0.07)) {
        return result(RecognizedShape.circle, [
          for (var i = 0; i <= 56; i++)
            (
              x: center.x + radius * math.cos(i / 56 * 2 * math.pi),
              y: center.y + radius * math.sin(i / 56 * 2 * math.pi),
            ),
        ]);
      }
    }
    // Ellipse via bounding box (axis-aligned), points must hug it.
    final cx = (l + r) / 2, cy = (t + b) / 2, rx = w / 2, ry = h / 2;
    var on = 0;
    for (final p in pts) {
      final nx = (p.x - cx) / rx, ny = (p.y - cy) / ry;
      if ((nx * nx + ny * ny - 1).abs() < 0.32) on++;
    }
    if (on / pts.length > 0.85) {
      final isCircle = aspect > 0.85 && aspect < 1.18;
      return result(
        isCircle ? RecognizedShape.circle : RecognizedShape.ellipse,
        [
          for (var i = 0; i <= 56; i++)
            (
              x: cx + rx * math.cos(i / 56 * 2 * math.pi),
              y: cy + ry * math.sin(i / 56 * 2 * math.pi),
            ),
        ],
      );
    }
  }

  if (verts.length == 3) {
    return _triangle(verts, result);
  }
  if (verts.length == 4) {
    return _quadrilateral(verts, result);
  }
  if (verts.length >= 5) {
    // Regular-ish polygon: if radii are even, regularize; else keep
    // detected vertices (closed, grid-snapped by result()).
    final c = _centroid(verts);
    final radii = [for (final v in verts) _dist(v, c)];
    final mean = radii.reduce((a, b) => a + b) / radii.length;
    final even = radii.every((x) => (x - mean).abs() < mean * 0.16);
    if (even && verts.length <= 12) {
      final startA = math.atan2(verts.first.y - c.y, verts.first.x - c.x);
      // Preserve winding direction.
      var area2 = 0.0;
      for (var i = 0; i < verts.length; i++) {
        final a = verts[i], bb = verts[(i + 1) % verts.length];
        area2 += a.x * bb.y - bb.x * a.y;
      }
      final dir = area2 >= 0 ? 1.0 : -1.0;
      return result(RecognizedShape.polygon, [
        for (var i = 0; i < verts.length; i++)
          (
            x:
                c.x +
                mean * math.cos(startA + dir * i * 2 * math.pi / verts.length),
            y:
                c.y +
                mean * math.sin(startA + dir * i * 2 * math.pi / verts.length),
          ),
      ], close: true);
    }
    return result(RecognizedShape.polygon, verts, close: true);
  }
  return null;
}

typedef _ResultFn = ShapeResult Function(
  RecognizedShape,
  List<_P>, {
  bool close,
});

ShapeResult _triangle(List<_P> v, _ResultFn result) {
  final sides = [_dist(v[0], v[1]), _dist(v[1], v[2]), _dist(v[2], v[0])];
  final angles = [
    _angleAt(v[0], v[1], v[2]),
    _angleAt(v[1], v[2], v[0]),
    _angleAt(v[2], v[0], v[1]),
  ];
  final mean = sides.reduce((a, b) => a + b) / 3;
  // Equilateral: all sides within 14%.
  if (sides.every((s) => (s - mean).abs() < mean * 0.14)) {
    final c = _centroid(v);
    final radius = mean / math.sqrt(3);
    final startA = math.atan2(v.first.y - c.y, v.first.x - c.x);
    var area2 = 0.0;
    for (var i = 0; i < 3; i++) {
      final a = v[i], bb = v[(i + 1) % 3];
      area2 += a.x * bb.y - bb.x * a.y;
    }
    final dir = area2 >= 0 ? 1.0 : -1.0;
    return result(RecognizedShape.equilateral, [
      for (var i = 0; i < 3; i++)
        (
          x: c.x + radius * math.cos(startA + dir * i * 2 * math.pi / 3),
          y: c.y + radius * math.sin(startA + dir * i * 2 * math.pi / 3),
        ),
    ], close: true);
  }
  // Right triangle: one angle near 90° -> snap it exactly.
  for (var i = 0; i < 3; i++) {
    if ((angles[i] - math.pi / 2).abs() < 0.16) {
      final corner = v[i];
      final a = v[(i + 1) % 3], bb = v[(i + 2) % 3];
      // Project both neighbours so the legs are exactly perpendicular,
      // keeping the leg directions' average orientation.
      final u = _sub(a, corner);
      final lu = _len(u);
      final unit = (x: u.x / lu, y: u.y / lu);
      final wvec = _sub(bb, corner);
      var perp = (x: -unit.y, y: unit.x);
      if (_dot(perp, wvec) < 0) perp = (x: -perp.x, y: -perp.y);
      final legB = _dot(wvec, perp).abs();
      final out = List<_P>.of(v);
      out[(i + 2) % 3] = (
        x: corner.x + perp.x * legB,
        y: corner.y + perp.y * legB,
      );
      return result(RecognizedShape.rightTriangle, out, close: true);
    }
  }
  // Isosceles: two sides close -> symmetrize apex over base midpoint.
  for (var i = 0; i < 3; i++) {
    final s1 = sides[i], s2 = sides[(i + 1) % 3];
    if ((s1 - s2).abs() < math.max(s1, s2) * 0.12) {
      final apex = v[(i + 1) % 3];
      final b1 = v[i], b2 = v[(i + 2) % 3];
      final mid = (x: (b1.x + b2.x) / 2, y: (b1.y + b2.y) / 2);
      final base = _sub(b2, b1);
      final bl = _len(base);
      var n = (x: -base.y / bl, y: base.x / bl);
      final height = _dot(_sub(apex, mid), n);
      if (height < 0) n = (x: -n.x, y: -n.y);
      final out = List<_P>.of(v);
      out[(i + 1) % 3] = (
        x: mid.x + n.x * height.abs(),
        y: mid.y + n.y * height.abs(),
      );
      return result(RecognizedShape.isosceles, out, close: true);
    }
  }
  return result(RecognizedShape.triangle, v, close: true);
}

ShapeResult _quadrilateral(List<_P> v, _ResultFn result) {
  final sides = [for (var i = 0; i < 4; i++) _dist(v[i], v[(i + 1) % 4])];
  final angles = [
    for (var i = 0; i < 4; i++) _angleAt(v[i], v[(i + 3) % 4], v[(i + 1) % 4]),
  ];
  bool near(double a, double b, double tol) =>
      (a - b).abs() < math.max(a, b) * tol;
  final rightAngles = angles
      .where((a) => (a - math.pi / 2).abs() < 0.18)
      .length;
  final c = _centroid(v);
  // Orientation from the average of the two "horizontal-ish" edges.
  _P edgeDir(int i) {
    final d = _sub(v[(i + 1) % 4], v[i]);
    final len = _len(d);
    return (x: d.x / len, y: d.y / len);
  }

  var u = edgeDir(0);
  final u2 = edgeDir(2);
  if (_dot(u, u2) < 0) {
    u = (x: (u.x - u2.x) / 2, y: (u.y - u2.y) / 2);
  } else {
    u = (x: (u.x + u2.x) / 2, y: (u.y + u2.y) / 2);
  }
  final ul = _len(u);
  u = (x: u.x / ul, y: u.y / ul);
  var n = (x: -u.y, y: u.x);
  // Width/height as projections of vertices onto u/n.
  var minU = double.infinity, maxU = -double.infinity;
  var minN = double.infinity, maxN = -double.infinity;
  for (final p in v) {
    final rel = _sub(p, c);
    minU = math.min(minU, _dot(rel, u));
    maxU = math.max(maxU, _dot(rel, u));
    minN = math.min(minN, _dot(rel, n));
    maxN = math.max(maxN, _dot(rel, n));
  }
  var width = maxU - minU, height = maxN - minN;
  List<_P> box(double wdt, double hgt) => [
    for (final (su, sn) in [(-1, -1), (1, -1), (1, 1), (-1, 1)])
      (
        x: c.x + u.x * wdt / 2 * su + n.x * hgt / 2 * sn,
        y: c.y + u.y * wdt / 2 * su + n.y * hgt / 2 * sn,
      ),
  ];

  if (rightAngles >= 3) {
    if (near(width, height, 0.14)) {
      final s = (width + height) / 2;
      return result(RecognizedShape.square, box(s, s), close: true);
    }
    return result(RecognizedShape.rectangle, box(width, height), close: true);
  }
  final oppParallel1 = _cross(edgeDir(0), edgeDir(2)).abs() < 0.22;
  final oppParallel2 = _cross(edgeDir(1), edgeDir(3)).abs() < 0.22;
  if (oppParallel1 && oppParallel2) {
    // Parallelogram (rhombus when all sides equal): rebuild from centre
    // with averaged half-diagonals so opposite sides are parallel/equal.
    final d1 = (x: (v[2].x - v[0].x) / 2, y: (v[2].y - v[0].y) / 2);
    final d2 = (x: (v[3].x - v[1].x) / 2, y: (v[3].y - v[1].y) / 2);
    final out = [
      (x: c.x - d1.x, y: c.y - d1.y),
      (x: c.x - d2.x, y: c.y - d2.y),
      (x: c.x + d1.x, y: c.y + d1.y),
      (x: c.x + d2.x, y: c.y + d2.y),
    ];
    final allEqual = sides.every((s) => near(s, sides.first, 0.13));
    return result(
      allEqual ? RecognizedShape.rhombus : RecognizedShape.parallelogram,
      out,
      close: true,
    );
  }
  if (oppParallel1 || oppParallel2) {
    // Trapezoid: force the near-parallel pair exactly parallel by
    // averaging their direction and re-projecting endpoints.
    final i = oppParallel1 ? 0 : 1;
    var dir = edgeDir(i);
    final dir2 = edgeDir(i + 2);
    dir = _dot(dir, dir2) < 0
        ? (x: dir.x - dir2.x, y: dir.y - dir2.y)
        : (x: dir.x + dir2.x, y: dir.y + dir2.y);
    final dl = _len(dir);
    dir = (x: dir.x / dl, y: dir.y / dl);
    final out = List<_P>.of(v);
    for (final e in [i, i + 2]) {
      final a = v[e], bb = v[(e + 1) % 4];
      final mid = (x: (a.x + bb.x) / 2, y: (a.y + bb.y) / 2);
      final half = _dist(a, bb) / 2;
      final sign = _dot(_sub(bb, a), dir) >= 0 ? 1.0 : -1.0;
      out[e] = (x: mid.x - dir.x * half * sign, y: mid.y - dir.y * half * sign);
      out[(e + 1) % 4] = (
        x: mid.x + dir.x * half * sign,
        y: mid.y + dir.y * half * sign,
      );
    }
    return result(RecognizedShape.trapezoid, out, close: true);
  }
  width = width; // silence: width/height used above
  return result(RecognizedShape.quadrilateral, v, close: true);
}

/// Quadratic fit y = ax²+bx+c (or x = ay²+by+c). Returns sampled curve
/// when the fit is tight and curvature is real.
List<_P>? _fitParabola(List<_P> pts) {
  List<_P>? tryFit(bool swap) {
    // Normal equations for [a,b,c].
    var s = List<double>.filled(5, 0); // x^0..x^4 sums (x = independent)
    var ty = List<double>.filled(3, 0);
    var minX = double.infinity, maxX = -double.infinity;
    for (final p in pts) {
      final x = swap ? p.y : p.x;
      final y = swap ? p.x : p.y;
      minX = math.min(minX, x);
      maxX = math.max(maxX, x);
      var pow = 1.0;
      for (var k = 0; k < 5; k++) {
        s[k] += pow;
        if (k < 3) ty[k] += pow * y;
        pow *= x;
      }
    }
    if (maxX - minX < 50) return null;
    final a = [
      [s[4], s[3], s[2], ty[2]],
      [s[3], s[2], s[1], ty[1]],
      [s[2], s[1], s[0], ty[0]],
    ];
    for (var col = 0; col < 3; col++) {
      var piv = col;
      for (var r = col + 1; r < 3; r++) {
        if (a[r][col].abs() > a[piv][col].abs()) piv = r;
      }
      if (a[piv][col].abs() < 1e-9) return null;
      final tmp = a[col];
      a[col] = a[piv];
      a[piv] = tmp;
      for (var r = 0; r < 3; r++) {
        if (r == col) continue;
        final f = a[r][col] / a[col][col];
        for (var c = col; c < 4; c++) {
          a[r][c] -= f * a[col][c];
        }
      }
    }
    final qa = a[0][3] / a[0][0],
        qb = a[1][3] / a[1][1],
        qc = a[2][3] / a[2][2];
    // Curvature must bend the curve noticeably across the span.
    final bend = qa.abs() * math.pow((maxX - minX) / 2, 2);
    if (bend < 14) return null;
    var err = 0.0;
    for (final p in pts) {
      final x = swap ? p.y : p.x;
      final y = swap ? p.x : p.y;
      final d = y - (qa * x * x + qb * x + qc);
      err += d * d;
    }
    if (math.sqrt(err / pts.length) > 5) return null;
    return [
      for (var i = 0; i <= 40; i++)
        () {
          final x = minX + (maxX - minX) * i / 40;
          final y = qa * x * x + qb * x + qc;
          return swap ? (x: y, y: x) : (x: x, y: y);
        }(),
    ];
  }

  return tryFit(false) ?? tryFit(true);
}
