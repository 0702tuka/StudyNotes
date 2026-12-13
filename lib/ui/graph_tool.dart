/// Function-graph tool: expression plotting with parameters, implicit
/// curves, inequality regions, analysis (intersections / vertex / tangent /
/// extrema / domain & range / coordinate table), zoom & pan, tap readout.
///
/// Note insertion (DynamicObject kind `'graph'`): use [buildGraphObjectData]
/// to create the `data` map and [parseGraphObjectData] to read it back;
/// render a stored graph anywhere with [GraphCanvas]. The editor only needs
/// to store `{'kind': 'graph', 'data': <map>}` — see [graphObjectDataDoc].
library;

import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../services/math_calc.dart';

/// Documentation of the DynamicObject `data` format for kind `'graph'`
/// (all keys optional on read; unknown keys are ignored, so older/newer
/// versions stay compatible):
///
/// ```json
/// {
///   "title": "関数グラフ",
///   "functions": [
///     {"id": "…", "expr": "a*x^2+b*x+c", "kind": "function",
///      "relation": "<", "color": 4280391411, "width": 2.5, "visible": true},
///     {"expr": "x^2+y^2=r^2", "kind": "implicit", …},
///     {"expr": "2*x+1", "kind": "inequality", "relation": "<", …}
///   ],
///   "params": {"a": 1.0, "b": 0.0, "c": 0.0, "r": 3.0},
///   "viewport": {"cx": 0.0, "cy": 0.0, "scale": 40.0},
///   "showGrid": true
/// }
/// ```
/// `kind`: `function` = y = expr(x); `implicit` = expr may contain `=` and y;
/// `inequality` = y `relation` expr(x).
const String graphObjectDataDoc = 'kind=graph; see buildGraphObjectData';

enum GraphKind { function, implicit, inequality }

class GraphFunction {
  GraphFunction({
    String? id,
    required this.expr,
    this.kind = GraphKind.function,
    this.relation = '<',
    this.colorValue = 0xFF1565C0,
    this.width = 2.5,
    this.visible = true,
  }) : id = id ?? 'g${DateTime.now().microsecondsSinceEpoch}';

  final String id;
  String expr;
  GraphKind kind;

  /// For [GraphKind.inequality]: one of `<`, `<=`, `>`, `>=` (y relation expr).
  String relation;
  int colorValue;
  double width;
  bool visible;

  Color get color => Color(colorValue);
  String get label => switch (kind) {
    GraphKind.function => 'y = $expr',
    GraphKind.implicit => expr.contains('=') ? expr : '$expr = 0',
    GraphKind.inequality => 'y $relation $expr',
  };

  GraphFunction copy() => GraphFunction(
    id: id,
    expr: expr,
    kind: kind,
    relation: relation,
    colorValue: colorValue,
    width: width,
    visible: visible,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'expr': expr,
    'kind': kind.name,
    if (kind == GraphKind.inequality) 'relation': relation,
    'color': colorValue,
    'width': width,
    'visible': visible,
  };

  factory GraphFunction.fromJson(Map<String, dynamic> j) => GraphFunction(
    id: j['id'] as String?,
    expr: j['expr'] as String? ?? 'x',
    kind: GraphKind.values.firstWhere(
      (k) => k.name == j['kind'],
      orElse: () => GraphKind.function,
    ),
    relation: j['relation'] as String? ?? '<',
    colorValue: (j['color'] as num?)?.toInt() ?? 0xFF1565C0,
    width: (j['width'] as num?)?.toDouble() ?? 2.5,
    visible: j['visible'] as bool? ?? true,
  );
}

class GraphViewport {
  const GraphViewport({this.centerX = 0, this.centerY = 0, this.scale = 40});
  final double centerX;
  final double centerY;

  /// Pixels per mathematical unit.
  final double scale;

  GraphViewport copyWith({double? centerX, double? centerY, double? scale}) =>
      GraphViewport(
        centerX: centerX ?? this.centerX,
        centerY: centerY ?? this.centerY,
        scale: scale ?? this.scale,
      );

  Map<String, dynamic> toJson() => {
    'cx': centerX,
    'cy': centerY,
    'scale': scale,
  };

  factory GraphViewport.fromJson(Map<String, dynamic>? j) => GraphViewport(
    centerX: (j?['cx'] as num?)?.toDouble() ?? 0,
    centerY: (j?['cy'] as num?)?.toDouble() ?? 0,
    scale: (j?['scale'] as num?)?.toDouble() ?? 40,
  );
}

/// Parsed form of a kind=`graph` DynamicObject data map.
class GraphObjectData {
  const GraphObjectData({
    required this.title,
    required this.functions,
    required this.params,
    required this.viewport,
    required this.showGrid,
  });
  final String title;
  final List<GraphFunction> functions;
  final Map<String, double> params;
  final GraphViewport viewport;
  final bool showGrid;
}

/// Builds the `data` map for a DynamicObject of kind `'graph'`.
Map<String, dynamic> buildGraphObjectData({
  String title = '関数グラフ',
  required List<GraphFunction> functions,
  Map<String, double> params = const {'a': 1, 'b': 0, 'c': 0, 'r': 3},
  GraphViewport viewport = const GraphViewport(),
  bool showGrid = true,
}) => {
  'title': title,
  'functions': [for (final f in functions) f.toJson()],
  'params': params,
  'viewport': viewport.toJson(),
  'showGrid': showGrid,
};

/// Reads a kind=`graph` data map (tolerant of missing/extra keys).
GraphObjectData parseGraphObjectData(Map<String, dynamic> data) {
  final rawFns = data['functions'];
  final functions = <GraphFunction>[
    if (rawFns is List)
      for (final e in rawFns)
        if (e is Map) GraphFunction.fromJson(Map<String, dynamic>.from(e)),
  ];
  if (functions.isEmpty) {
    functions.add(GraphFunction(expr: 'x^2'));
  }
  final rawParams = data['params'];
  final params = <String, double>{'a': 1, 'b': 0, 'c': 0, 'r': 3};
  if (rawParams is Map) {
    rawParams.forEach((k, v) {
      if (v is num) params['$k'] = v.toDouble();
    });
  }
  return GraphObjectData(
    title: data['title'] as String? ?? '関数グラフ',
    functions: functions,
    params: params,
    viewport: GraphViewport.fromJson(
      data['viewport'] is Map
          ? Map<String, dynamic>.from(data['viewport'] as Map)
          : null,
    ),
    showGrid: data['showGrid'] as bool? ?? true,
  );
}

/// Detects the kind from raw user input:
/// `y=2x+1` / `2x+1` → function, `y<2x+1` → inequality,
/// `x^2+y^2=25` → implicit. Returns (kind, expr, relation).
(GraphKind, String, String) parseGraphInput(String raw) {
  var s = normalizeExpr(raw);
  for (final rel in ['<=', '>=', '<', '>']) {
    final i = s.indexOf(rel);
    if (i >= 0) {
      final lhs = s.substring(0, i);
      final rhs = s.substring(i + rel.length);
      if (lhs == 'y') return (GraphKind.inequality, rhs, rel);
      // e.g. 2x+1>y  →  y<2x+1
      if (rhs == 'y') {
        final flipped = switch (rel) {
          '<' => '>',
          '>' => '<',
          '<=' => '>=',
          _ => '<=',
        };
        return (GraphKind.inequality, lhs, flipped);
      }
      return (GraphKind.inequality, rhs, rel);
    }
  }
  if (s.startsWith('y=')) return (GraphKind.function, s.substring(2), '<');
  if (s.contains('=') || RegExp(r'(?<![a-z])y(?![a-z])').hasMatch(s)) {
    return (GraphKind.implicit, s, '<');
  }
  return (GraphKind.function, s, '<');
}

/// Built-in presets: (label, input understood by [parseGraphInput]).
const List<(String, String)> graphPresets = [
  ('一次関数', 'a*x+b'),
  ('二次関数', 'a*x^2+b*x+c'),
  ('多項式', 'x^3-3*x'),
  ('反比例', 'a/x'),
  ('三角関数 sin', 'a*sin(b*x+c)'),
  ('三角関数 cos', 'a*cos(b*x+c)'),
  ('指数関数', 'a*exp(b*x)'),
  ('対数関数', 'a*log(x)+b'),
  ('平方根', 'a*sqrt(x)+b'),
  ('絶対値', 'a*abs(x-b)+c'),
  ('円（陰関数）', 'x^2+y^2=r^2'),
  ('楕円（陰関数）', 'x^2/9+y^2/4=1'),
  ('不等式 y<…', 'y<a*x+b'),
  ('不等式 y>…', 'y>a*x^2+b'),
];

const List<int> graphPalette = [
  0xFF1565C0,
  0xFFC62828,
  0xFF2E7D32,
  0xFF6A1B9A,
  0xFFEF6C00,
  0xFF00838F,
  0xFFAD1457,
  0xFF4E342E,
];

// ---------------------------------------------------------------------------
// Analysis helpers (pure; also used by tests)
// ---------------------------------------------------------------------------

/// Intersections of two y=f(x) functions in [xMin, xMax] via sign-change
/// bisection. Returns (x, y) points sorted by x.
List<(double, double)> findIntersections(
  GraphFunction f,
  GraphFunction g,
  Map<String, double> params, {
  double xMin = -10,
  double xMax = 10,
  int samples = 800,
}) {
  final fe = parseExpr(f.expr);
  final ge = parseExpr(g.expr);
  double diff(double x) =>
      fe.eval({'x': x, ...params}) - ge.eval({'x': x, ...params});
  final points = <(double, double)>[];
  var prevX = xMin;
  var prevD = diff(xMin);
  for (var i = 1; i <= samples; i++) {
    final x = xMin + (xMax - xMin) * i / samples;
    final d = diff(x);
    if (prevD.isFinite && d.isFinite) {
      if (d == 0) {
        points.add((x, fe.eval({'x': x, ...params})));
      } else if (prevD.sign != d.sign && prevD.abs() < 1e6 && d.abs() < 1e6) {
        var lo = prevX, hi = x, dLo = prevD;
        for (var k = 0; k < 60; k++) {
          final mid = (lo + hi) / 2;
          final dm = diff(mid);
          if (dLo.sign == dm.sign) {
            lo = mid;
            dLo = dm;
          } else {
            hi = mid;
          }
        }
        final rx = (lo + hi) / 2;
        // Reject poles (e.g. 1/x crossing zero through infinity).
        if (diff(rx).abs() < 1e-4) {
          points.add((rx, fe.eval({'x': rx, ...params})));
        }
      }
    }
    prevX = x;
    prevD = d;
  }
  // De-duplicate close points.
  final result = <(double, double)>[];
  for (final p in points) {
    if (result.isEmpty || (p.$1 - result.last.$1).abs() > 1e-6) result.add(p);
  }
  return result;
}

/// Tangent line at x0: (slope, intercept, y0). Numeric derivative.
(double, double, double) tangentAt(
  String expr,
  double x0,
  Map<String, double> params,
) {
  final e = parseExpr(expr);
  double f(double x) => e.eval({'x': x, ...params});
  final h = 1e-6;
  final slope = (f(x0 + h) - f(x0 - h)) / (2 * h);
  final y0 = f(x0);
  return (slope, y0 - slope * x0, y0);
}

/// Vertex & axis of a quadratic: (vertexX, vertexY, axisX), or null.
(double, double, double)? quadraticVertex(
  String expr,
  Map<String, double> params,
) {
  final rationalParams = {
    for (final e in params.entries) e.key: Rational.parse(e.value.toString()),
  };
  final poly = exprToPolynomial(parseExpr(expr), params: rationalParams);
  if (poly == null || poly.degree != 2) return null;
  final a = poly.coeff(2).toDouble();
  final b = poly.coeff(1).toDouble();
  final vx = -b / (2 * a);
  return (vx, poly.evalDouble(vx), vx);
}

/// Local extrema in [xMin, xMax]: list of (x, y, isMax).
List<(double, double, bool)> findExtrema(
  String expr,
  Map<String, double> params, {
  double xMin = -10,
  double xMax = 10,
  int samples = 800,
}) {
  final e = parseExpr(expr);
  double f(double x) => e.eval({'x': x, ...params});
  final result = <(double, double, bool)>[];
  var prevSlope = 0.0;
  var prevX = xMin;
  var prevY = f(xMin);
  for (var i = 1; i <= samples; i++) {
    final x = xMin + (xMax - xMin) * i / samples;
    final y = f(x);
    if (y.isFinite && prevY.isFinite) {
      final slope = y - prevY;
      if (prevSlope != 0 && slope != 0 && prevSlope.sign != slope.sign) {
        // Golden-section refinement around prevX.
        var lo = prevX - (xMax - xMin) / samples;
        var hi = x;
        final isMax = prevSlope > 0;
        for (var k = 0; k < 50; k++) {
          final m1 = lo + (hi - lo) * 0.382;
          final m2 = lo + (hi - lo) * 0.618;
          if ((f(m1) < f(m2)) == isMax) {
            lo = m1;
          } else {
            hi = m2;
          }
        }
        final ex = (lo + hi) / 2;
        result.add((ex, f(ex), isMax));
      }
      if (slope != 0) prevSlope = slope;
    }
    prevX = x;
    prevY = y;
  }
  return result;
}

/// Human-readable domain / range notes for an expression.
(String, String) domainRangeText(String expr, Map<String, double> params) {
  final s = normalizeExpr(expr);
  final domainNotes = <String>[];
  if (s.contains('sqrt(')) domainNotes.add('√の中身 ≧ 0');
  if (s.contains('log(') || s.contains('ln(')) {
    domainNotes.add('真数 > 0');
  }
  if (s.contains('/')) domainNotes.add('分母 ≠ 0');
  if (s.contains('tan(')) domainNotes.add('x ≠ π/2 + kπ');
  final domain = domainNotes.isEmpty ? 'すべての実数' : domainNotes.join('、');

  String range;
  final vertex = quadraticVertex(expr, params);
  final rationalParams = {
    for (final e in params.entries) e.key: Rational.parse(e.value.toString()),
  };
  final poly = exprToPolynomial(parseExpr(expr), params: rationalParams);
  if (vertex != null && poly != null) {
    final a = poly.coeff(2).toDouble();
    range = a > 0
        ? 'y ≧ ${formatNumber(vertex.$2)}'
        : 'y ≦ ${formatNumber(vertex.$2)}';
  } else if (s.contains('abs(') || s.contains('sqrt(')) {
    // Sampled minimum as a guide.
    var minY = double.infinity;
    for (var i = 0; i <= 400; i++) {
      final x = -20 + 40 * i / 400;
      final y = _safeEval(expr, x, params);
      if (y != null && y < minY) minY = y;
    }
    range = minY.isFinite ? 'y ≧ 約${formatNumber(minY)}（表示範囲の目安）' : '—';
  } else {
    range = 'すべての実数（表示範囲では下記）';
  }
  return (domain, range);
}

double? _safeEval(String expr, double x, Map<String, double> params) {
  try {
    final y = parseExpr(expr).eval({'x': x, ...params});
    return y.isFinite ? y : null;
  } on FormatException {
    return null;
  }
}

/// Coordinate table rows (x, y) for the given x values; y null = undefined.
List<(double, double?)> coordinateTable(
  String expr,
  Map<String, double> params,
  List<double> xs,
) => [for (final x in xs) (x, _safeEval(expr, x, params))];

// ---------------------------------------------------------------------------
// Canvas (reusable preview for the editor) + painter
// ---------------------------------------------------------------------------

/// Non-interactive graph rendering; wrap in gestures for interaction.
/// [tangentX] draws the tangent of the first visible function there;
/// [marker] is a math-coordinate point to highlight.
class GraphCanvas extends StatelessWidget {
  const GraphCanvas({
    super.key,
    required this.functions,
    this.params = const {'a': 1, 'b': 0, 'c': 0, 'r': 3},
    this.viewport = const GraphViewport(),
    this.showGrid = true,
    this.tangentX,
    this.marker,
    this.backgroundColor,
  });

  final List<GraphFunction> functions;
  final Map<String, double> params;
  final GraphViewport viewport;
  final bool showGrid;
  final double? tangentX;
  final (double, double)? marker;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return CustomPaint(
      painter: GraphPainter(
        functions: functions,
        params: params,
        viewport: viewport,
        showGrid: showGrid,
        tangentX: tangentX,
        marker: marker,
        axisColor: scheme.onSurface.withValues(alpha: 0.7),
        gridColor: scheme.onSurface.withValues(alpha: 0.12),
        labelColor: scheme.onSurface.withValues(alpha: 0.6),
        backgroundColor: backgroundColor ?? scheme.surface,
      ),
      size: Size.infinite,
    );
  }
}

class GraphPainter extends CustomPainter {
  GraphPainter({
    required this.functions,
    required this.params,
    required this.viewport,
    required this.showGrid,
    required this.axisColor,
    required this.gridColor,
    required this.labelColor,
    required this.backgroundColor,
    this.tangentX,
    this.marker,
  });

  final List<GraphFunction> functions;
  final Map<String, double> params;
  final GraphViewport viewport;
  final bool showGrid;
  final Color axisColor;
  final Color gridColor;
  final Color labelColor;
  final Color backgroundColor;
  final double? tangentX;
  final (double, double)? marker;

  Offset _toPx(Size size, double x, double y) => Offset(
    size.width / 2 + (x - viewport.centerX) * viewport.scale,
    size.height / 2 - (y - viewport.centerY) * viewport.scale,
  );

  double _gridStep() {
    // Aim for a grid line every ~50px with 1/2/5 steps.
    final raw = 50 / viewport.scale;
    final pow10 = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
    for (final m in [1, 2, 5, 10]) {
      if (pow10 * m >= raw) return pow10 * m;
    }
    return pow10 * 10;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = backgroundColor);
    canvas.clipRect(Offset.zero & size);
    final xMin = viewport.centerX - size.width / 2 / viewport.scale;
    final xMax = viewport.centerX + size.width / 2 / viewport.scale;
    final yMin = viewport.centerY - size.height / 2 / viewport.scale;
    final yMax = viewport.centerY + size.height / 2 / viewport.scale;

    if (showGrid) {
      final step = _gridStep();
      final gridPaint = Paint()
        ..color = gridColor
        ..strokeWidth = 1;
      for (var x = (xMin / step).ceil() * step; x <= xMax; x += step) {
        final p = _toPx(size, x, 0);
        canvas.drawLine(Offset(p.dx, 0), Offset(p.dx, size.height), gridPaint);
        _label(
          canvas,
          formatNumber(x, digits: 4),
          Offset(p.dx + 2, _toPx(size, 0, 0).dy + 2),
        );
      }
      for (var y = (yMin / step).ceil() * step; y <= yMax; y += step) {
        final p = _toPx(size, 0, y);
        canvas.drawLine(Offset(0, p.dy), Offset(size.width, p.dy), gridPaint);
        if (y != 0) {
          _label(
            canvas,
            formatNumber(y, digits: 4),
            Offset(_toPx(size, 0, 0).dx + 3, p.dy - 12),
          );
        }
      }
    }
    final axisPaint = Paint()
      ..color = axisColor
      ..strokeWidth = 1.4;
    final origin = _toPx(size, 0, 0);
    canvas.drawLine(
      Offset(0, origin.dy),
      Offset(size.width, origin.dy),
      axisPaint,
    );
    canvas.drawLine(
      Offset(origin.dx, 0),
      Offset(origin.dx, size.height),
      axisPaint,
    );
    _label(canvas, 'x', Offset(size.width - 14, origin.dy + 3));
    _label(canvas, 'y', Offset(origin.dx + 4, 2));

    for (final f in functions) {
      if (!f.visible || f.expr.trim().isEmpty) continue;
      try {
        switch (f.kind) {
          case GraphKind.function:
            _paintFunction(canvas, size, f, xMin, xMax, yMin, yMax);
          case GraphKind.inequality:
            _paintInequality(canvas, size, f, xMin, xMax, yMin, yMax);
            _paintFunction(
              canvas,
              size,
              f,
              xMin,
              xMax,
              yMin,
              yMax,
              dashed: f.relation == '<' || f.relation == '>',
            );
          case GraphKind.implicit:
            _paintImplicit(canvas, size, f, xMin, xMax, yMin, yMax);
        }
      } on FormatException {
        // Invalid expression: skip drawing (UI shows the error text).
      }
    }

    if (tangentX != null) {
      final f = functions
          .where((e) => e.visible && e.kind == GraphKind.function)
          .firstOrNull;
      if (f != null) {
        try {
          final (slope, intercept, y0) = tangentAt(f.expr, tangentX!, params);
          if (slope.isFinite && y0.isFinite) {
            final paint = Paint()
              ..color = f.color.withValues(alpha: 0.65)
              ..strokeWidth = 1.6;
            canvas.drawLine(
              _toPx(size, xMin, slope * xMin + intercept),
              _toPx(size, xMax, slope * xMax + intercept),
              paint,
            );
            canvas.drawCircle(
              _toPx(size, tangentX!, y0),
              4,
              Paint()..color = f.color,
            );
          }
        } on FormatException {
          // ignore
        }
      }
    }
    if (marker != null) {
      final p = _toPx(size, marker!.$1, marker!.$2);
      canvas.drawCircle(p, 5, Paint()..color = Colors.red);
      canvas.drawCircle(
        p,
        5,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }
  }

  void _label(Canvas canvas, String text, Offset at) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: labelColor, fontSize: 10),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, at);
  }

  void _paintFunction(
    Canvas canvas,
    Size size,
    GraphFunction f,
    double xMin,
    double xMax,
    double yMin,
    double yMax, {
    bool dashed = false,
  }) {
    final expr = parseExpr(f.expr);
    final paint = Paint()
      ..color = f.color
      ..strokeWidth = f.width
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final path = Path();
    var penDown = false;
    Offset? prev;
    final steps = math.max(200, size.width.toInt());
    for (var i = 0; i <= steps; i++) {
      final x = xMin + (xMax - xMin) * i / steps;
      double y;
      try {
        y = expr.eval({'x': x, ...params});
      } on FormatException {
        y = double.nan;
      }
      final ok =
          y.isFinite && y > yMin - (yMax - yMin) && y < yMax + (yMax - yMin);
      if (!ok) {
        penDown = false;
        prev = null;
        continue;
      }
      final p = _toPx(size, x, y);
      // Break the line across vertical asymptotes / huge jumps.
      if (penDown &&
          prev != null &&
          (p.dy - prev.dy).abs() > size.height * 0.9) {
        penDown = false;
      }
      if (dashed && (i ~/ 6).isOdd) {
        penDown = false;
        prev = p;
        continue;
      }
      if (!penDown) {
        path.moveTo(p.dx, p.dy);
        penDown = true;
      } else {
        path.lineTo(p.dx, p.dy);
      }
      prev = p;
    }
    canvas.drawPath(path, paint);
  }

  void _paintInequality(
    Canvas canvas,
    Size size,
    GraphFunction f,
    double xMin,
    double xMax,
    double yMin,
    double yMax,
  ) {
    final expr = parseExpr(f.expr);
    final paint = Paint()..color = f.color.withValues(alpha: 0.16);
    const cell = 5.0;
    for (var px = 0.0; px < size.width; px += cell) {
      final x =
          viewport.centerX + (px + cell / 2 - size.width / 2) / viewport.scale;
      double fx;
      try {
        fx = expr.eval({'x': x, ...params});
      } on FormatException {
        continue;
      }
      if (!fx.isFinite) continue;
      final boundaryY = _toPx(size, x, fx).dy;
      final rect = switch (f.relation) {
        '<' ||
        '<=' => Rect.fromLTWH(px, boundaryY, cell, size.height - boundaryY),
        _ => Rect.fromLTWH(px, 0, cell, boundaryY),
      };
      canvas.drawRect(rect, paint);
    }
  }

  void _paintImplicit(
    Canvas canvas,
    Size size,
    GraphFunction f,
    double xMin,
    double xMax,
    double yMin,
    double yMax,
  ) {
    // F(x, y) = lhs - rhs; marching squares on a grid.
    final parts = normalizeExpr(f.expr).split('=');
    final lhs = parseExpr(parts[0]);
    final rhs = parts.length > 1 ? parseExpr(parts[1]) : NumNode(0);
    double field(double x, double y) {
      try {
        return lhs.eval({'x': x, 'y': y, ...params}) -
            rhs.eval({'x': x, 'y': y, ...params});
      } on FormatException {
        return double.nan;
      }
    }

    const cols = 160;
    final rows = math.max(40, (cols * size.height / size.width).round());
    final dx = (xMax - xMin) / cols;
    final dy = (yMax - yMin) / rows;
    final values = List.generate(
      rows + 1,
      (j) =>
          List.generate(cols + 1, (i) => field(xMin + dx * i, yMin + dy * j)),
    );
    final paint = Paint()
      ..color = f.color
      ..strokeWidth = f.width
      ..strokeCap = StrokeCap.round;
    Offset interp(
      double x1,
      double y1,
      double v1,
      double x2,
      double y2,
      double v2,
    ) {
      final t = (v1 - v2) == 0 ? 0.5 : v1 / (v1 - v2);
      return _toPx(size, x1 + (x2 - x1) * t, y1 + (y2 - y1) * t);
    }

    for (var j = 0; j < rows; j++) {
      for (var i = 0; i < cols; i++) {
        final x0 = xMin + dx * i, x1 = x0 + dx;
        final y0 = yMin + dy * j, y1 = y0 + dy;
        final v00 = values[j][i], v10 = values[j][i + 1];
        final v01 = values[j + 1][i], v11 = values[j + 1][i + 1];
        if (!v00.isFinite || !v10.isFinite || !v01.isFinite || !v11.isFinite) {
          continue;
        }
        final pts = <Offset>[];
        if (v00.sign != v10.sign) pts.add(interp(x0, y0, v00, x1, y0, v10));
        if (v10.sign != v11.sign) pts.add(interp(x1, y0, v10, x1, y1, v11));
        if (v01.sign != v11.sign) pts.add(interp(x0, y1, v01, x1, y1, v11));
        if (v00.sign != v01.sign) pts.add(interp(x0, y0, v00, x0, y1, v01));
        if (pts.length >= 2) canvas.drawLine(pts[0], pts[1], paint);
        if (pts.length >= 4) canvas.drawLine(pts[2], pts[3], paint);
      }
    }
  }

  @override
  bool shouldRepaint(GraphPainter old) => true;
}

// ---------------------------------------------------------------------------
// Screen
// ---------------------------------------------------------------------------

/// Full-screen graph tool. When [onInsert] is given, an 「ノートに挿入」
/// button returns the kind=`graph` data map (see [buildGraphObjectData]).
class GraphToolScreen extends StatefulWidget {
  const GraphToolScreen({super.key, this.onInsert, this.initialData});

  final void Function(Map<String, dynamic> data)? onInsert;
  final Map<String, dynamic>? initialData;

  @override
  State<GraphToolScreen> createState() => _GraphToolScreenState();
}

class _GraphToolScreenState extends State<GraphToolScreen> {
  late List<GraphFunction> _functions;
  late Map<String, double> _params;
  late GraphViewport _viewport;
  bool _showGrid = true;
  bool _showTangent = false;
  (double, double)? _marker;
  String? _readout;
  final Map<String, TextEditingController> _controllers = {};

  // Gesture bookkeeping.
  GraphViewport? _gestureStartViewport;
  Offset? _gestureStartFocal;

  @override
  void initState() {
    super.initState();
    if (widget.initialData != null) {
      final d = parseGraphObjectData(widget.initialData!);
      _functions = d.functions;
      _params = d.params;
      _viewport = d.viewport;
      _showGrid = d.showGrid;
    } else {
      _functions = [
        GraphFunction(expr: 'a*x^2+b*x+c', colorValue: graphPalette[0]),
      ];
      _params = {'a': 1, 'b': 0, 'c': 0, 'r': 3};
      _viewport = const GraphViewport();
    }
    for (final f in _functions) {
      _controllers[f.id] = TextEditingController(text: _inputText(f));
    }
  }

  String _inputText(GraphFunction f) => switch (f.kind) {
    GraphKind.function => f.expr,
    GraphKind.implicit => f.expr,
    GraphKind.inequality => 'y${f.relation}${f.expr}',
  };

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _addFunction(String input) {
    final (kind, expr, relation) = parseGraphInput(input);
    final f = GraphFunction(
      expr: expr,
      kind: kind,
      relation: relation,
      colorValue: graphPalette[_functions.length % graphPalette.length],
    );
    setState(() {
      _functions.add(f);
      _controllers[f.id] = TextEditingController(text: input);
    });
  }

  void _applyInput(GraphFunction f, String input) {
    final (kind, expr, relation) = parseGraphInput(input);
    setState(() {
      f
        ..kind = kind
        ..expr = expr
        ..relation = relation;
    });
  }

  String? _errorOf(GraphFunction f) {
    try {
      final parts = normalizeExpr(f.expr).split('=');
      for (final p in parts) {
        parseExpr(p);
      }
      return null;
    } on FormatException catch (e) {
      return e.message;
    }
  }

  (double, double) _toMath(Offset px, Size size) => (
    _viewport.centerX + (px.dx - size.width / 2) / _viewport.scale,
    _viewport.centerY - (px.dy - size.height / 2) / _viewport.scale,
  );

  String _analysisText() {
    final lines = <String>[];
    final visible = _functions.where((f) => f.visible).toList();
    for (final f in visible) {
      if (_errorOf(f) != null) continue;
      lines.add('■ ${f.label}');
      if (f.kind == GraphKind.function) {
        final vertex = quadraticVertex(f.expr, _params);
        if (vertex != null) {
          lines.add(
            '頂点 (${formatNumber(vertex.$1)}, ${formatNumber(vertex.$2)}) / 軸 x = ${formatNumber(vertex.$3)}',
          );
        }
        final extrema = findExtrema(
          f.expr,
          _params,
          xMin: _viewport.centerX - 10,
          xMax: _viewport.centerX + 10,
        );
        for (final e in extrema.take(4)) {
          lines.add(
            '${e.$3 ? '極大' : '極小'} x = ${formatNumber(e.$1)} で y = ${formatNumber(e.$2)}',
          );
        }
        final (domain, range) = domainRangeText(f.expr, _params);
        lines.add('定義域: $domain / 値域: $range');
        if (_marker != null) {
          final y = _safeEval(f.expr, _marker!.$1, _params);
          if (y != null) {
            final (slope, intercept, _) = tangentAt(
              f.expr,
              _marker!.$1,
              _params,
            );
            lines.add(
              'x = ${formatNumber(_marker!.$1)} で y = ${formatNumber(y)}、接線の傾き ${formatNumber(slope)}（y = ${formatNumber(slope)}x ${intercept < 0 ? '-' : '+'} ${formatNumber(intercept.abs())}）',
            );
          }
        }
      }
    }
    final fns = visible.where((f) => f.kind == GraphKind.function).toList();
    for (var i = 0; i < fns.length; i++) {
      for (var j = i + 1; j < fns.length; j++) {
        if (_errorOf(fns[i]) != null || _errorOf(fns[j]) != null) continue;
        final pts = findIntersections(
          fns[i],
          fns[j],
          _params,
          xMin: _viewport.centerX - 10,
          xMax: _viewport.centerX + 10,
        );
        if (pts.isNotEmpty) {
          lines.add(
            '交点 ${fns[i].label} と ${fns[j].label}: ${pts.map((p) => '(${formatNumber(p.$1)}, ${formatNumber(p.$2)})').join(', ')}',
          );
        }
      }
    }
    return lines.isEmpty ? '関数を入力すると解析結果が表示されます' : lines.join('\n');
  }

  void _showTable() {
    final f = _functions
        .where((e) => e.visible && e.kind == GraphKind.function)
        .firstOrNull;
    if (f == null) return;
    final xs = [for (var i = -5; i <= 5; i++) i.toDouble()];
    final rows = coordinateTable(f.expr, _params, xs);
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('座標表 ${f.label}'),
        content: SingleChildScrollView(
          child: DataTable(
            columns: const [
              DataColumn(label: Text('x')),
              DataColumn(label: Text('y')),
            ],
            rows: [
              for (final r in rows)
                DataRow(
                  cells: [
                    DataCell(Text(formatNumber(r.$1))),
                    DataCell(Text(r.$2 == null ? '—' : formatNumber(r.$2!))),
                  ],
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('閉じる'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('関数グラフ'),
        actions: [
          IconButton(
            icon: const Icon(Icons.grid_on),
            tooltip: 'グリッド',
            onPressed: () => setState(() => _showGrid = !_showGrid),
          ),
          IconButton(
            icon: const Icon(Icons.zoom_out),
            tooltip: '縮小',
            onPressed: () => setState(
              () => _viewport = GraphViewport(
                centerX: _viewport.centerX,
                centerY: _viewport.centerY,
                scale: (_viewport.scale / 1.4).clamp(2.0, 2000.0),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.zoom_in),
            tooltip: '拡大',
            onPressed: () => setState(
              () => _viewport = GraphViewport(
                centerX: _viewport.centerX,
                centerY: _viewport.centerY,
                scale: (_viewport.scale * 1.4).clamp(2.0, 2000.0),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.center_focus_strong),
            tooltip: '原点に戻る',
            onPressed: () => setState(() => _viewport = const GraphViewport()),
          ),
          if (widget.onInsert != null)
            FilledButton.icon(
              icon: const Icon(Icons.note_add),
              label: const Text('ノートに挿入'),
              onPressed: () => widget.onInsert!(
                buildGraphObjectData(
                  functions: _functions,
                  params: _params,
                  viewport: _viewport,
                  showGrid: _showGrid,
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            flex: 3,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = constraints.biggest;
                return Listener(
                  onPointerSignal: (event) {
                    if (event is! PointerScrollEvent) return;
                    final factor = event.scrollDelta.dy < 0 ? 1.15 : 1 / 1.15;
                    final (mx, my) = _toMath(event.localPosition, size);
                    final newScale = (_viewport.scale * factor).clamp(
                      2.0,
                      2000.0,
                    );
                    setState(() {
                      _viewport = GraphViewport(
                        centerX:
                            mx -
                            (event.localPosition.dx - size.width / 2) /
                                newScale,
                        centerY:
                            my +
                            (event.localPosition.dy - size.height / 2) /
                                newScale,
                        scale: newScale,
                      );
                    });
                  },
                  child: GestureDetector(
                    onTapDown: (details) {
                      final (x, y) = _toMath(details.localPosition, size);
                      setState(() {
                        _marker = (x, y);
                        final values = <String>[];
                        for (final f in _functions.where(
                          (e) => e.visible && e.kind == GraphKind.function,
                        )) {
                          final fy = _safeEval(f.expr, x, _params);
                          if (fy != null) {
                            values.add('${f.label} → y = ${formatNumber(fy)}');
                          }
                        }
                        _readout =
                            '(${formatNumber(x)}, ${formatNumber(y)}) ${values.join(' / ')}';
                      });
                    },
                    onScaleStart: (details) {
                      _gestureStartViewport = _viewport;
                      _gestureStartFocal = details.localFocalPoint;
                    },
                    onScaleUpdate: (details) {
                      final start = _gestureStartViewport;
                      final startFocal = _gestureStartFocal;
                      if (start == null || startFocal == null) return;
                      final newScale = (start.scale * details.scale).clamp(
                        2.0,
                        2000.0,
                      );
                      final dx = details.localFocalPoint.dx - startFocal.dx;
                      final dy = details.localFocalPoint.dy - startFocal.dy;
                      setState(() {
                        _viewport = GraphViewport(
                          centerX: start.centerX - dx / newScale,
                          centerY: start.centerY + dy / newScale,
                          scale: newScale,
                        );
                      });
                    },
                    child: GraphCanvas(
                      functions: _functions,
                      params: _params,
                      viewport: _viewport,
                      showGrid: _showGrid,
                      tangentX: _showTangent ? _marker?.$1 : null,
                      marker: _marker,
                    ),
                  ),
                );
              },
            ),
          ),
          if (_readout != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _readout!,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
          Expanded(
            flex: 2,
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final preset in graphPresets)
                      ActionChip(
                        label: Text(preset.$1),
                        onPressed: () => _addFunction(preset.$2),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                for (final f in _functions) _functionRow(f),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    icon: const Icon(Icons.add),
                    label: const Text('関数を追加'),
                    onPressed: () => _addFunction('x'),
                  ),
                ),
                const Divider(),
                for (final name in ['a', 'b', 'c', 'r'])
                  Row(
                    children: [
                      SizedBox(width: 24, child: Text(name)),
                      Expanded(
                        child: Slider(
                          value: (_params[name] ?? 0).clamp(-5, 5),
                          min: -5,
                          max: 5,
                          divisions: 100,
                          label: formatNumber(_params[name] ?? 0),
                          onChanged: (v) => setState(() => _params[name] = v),
                        ),
                      ),
                      SizedBox(
                        width: 56,
                        child: Text(formatNumber(_params[name] ?? 0)),
                      ),
                    ],
                  ),
                Wrap(
                  spacing: 12,
                  children: [
                    FilterChip(
                      label: const Text('接線を表示（タップ位置）'),
                      selected: _showTangent,
                      onSelected: (v) => setState(() => _showTangent = v),
                    ),
                    ActionChip(
                      label: const Text('座標表'),
                      avatar: const Icon(Icons.table_chart, size: 18),
                      onPressed: _showTable,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text('解析', style: Theme.of(context).textTheme.titleSmall),
                SelectableText(_analysisText()),
                const SizedBox(height: 8),
                const Text(
                  '入力例: a*x^2+b*x+c / 2sin(x) / 1/x / x^2+y^2=r^2 / y<2x+1\n'
                  'ドラッグで移動、ピンチ／ホイール相当の拡縮、タップで座標取得。',
                  style: TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _functionRow(GraphFunction f) {
    final error = _errorOf(f);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              InkWell(
                onTap: () => setState(() {
                  final i = graphPalette.indexOf(f.colorValue);
                  f.colorValue = graphPalette[(i + 1) % graphPalette.length];
                }),
                child: CircleAvatar(backgroundColor: f.color, radius: 10),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _controllers[f.id],
                  decoration: InputDecoration(
                    isDense: true,
                    labelText: switch (f.kind) {
                      GraphKind.function => 'y =',
                      GraphKind.implicit => '陰関数',
                      GraphKind.inequality => '不等式',
                    },
                    errorText: error,
                  ),
                  onChanged: (v) => _applyInput(f, v),
                ),
              ),
              IconButton(
                icon: Icon(f.visible ? Icons.visibility : Icons.visibility_off),
                onPressed: () => setState(() => f.visible = !f.visible),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: _functions.length <= 1
                    ? null
                    : () => setState(() {
                        _functions.remove(f);
                        _controllers.remove(f.id)?.dispose();
                      }),
              ),
            ],
          ),
          Row(
            children: [
              const Text('太さ', style: TextStyle(fontSize: 12)),
              Expanded(
                child: Slider(
                  value: f.width,
                  min: 0.5,
                  max: 6,
                  onChanged: (v) => setState(() => f.width = v),
                ),
              ),
              Text(
                formatNumber(f.width, digits: 1),
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
