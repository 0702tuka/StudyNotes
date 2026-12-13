/// Statistics chart tool: bar / pie / line / box-plot / scatter+regression /
/// histogram from typed data, with mean/median/variance/correlation.
///
/// Note insertion (DynamicObject kind `'stats'`): [buildStatsObjectData]
/// creates the `data` map, [parseStatsObjectData] reads it, [StatsCanvas]
/// renders it anywhere (e.g. inside the editor).
///
/// Data format (all keys optional on read):
/// ```json
/// {"title": "統計グラフ", "chart": "bar|pie|line|box|scatter|histogram",
///  "labels": ["国語", "数学"], "values": [80.0, 65.0],
///  "xs": [1.0, 2.0], "ys": [3.0, 5.0], "color": 4280391411}
/// ```
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/math_calc.dart';
import 'zoomable_canvas.dart';

enum StatsChart { bar, pie, line, box, scatter, histogram }

extension StatsChartLabel on StatsChart {
  String get label => switch (this) {
    StatsChart.bar => '棒グラフ',
    StatsChart.pie => '円グラフ',
    StatsChart.line => '折れ線',
    StatsChart.box => '箱ひげ図',
    StatsChart.scatter => '散布図・回帰直線',
    StatsChart.histogram => 'ヒストグラム',
  };
}

class StatsObjectData {
  const StatsObjectData({
    required this.title,
    required this.chart,
    required this.labels,
    required this.values,
    required this.xs,
    required this.ys,
    required this.colorValue,
  });
  final String title;
  final StatsChart chart;
  final List<String> labels;
  final List<double> values;
  final List<double> xs;
  final List<double> ys;
  final int colorValue;
}

Map<String, dynamic> buildStatsObjectData({
  String title = '統計グラフ',
  required StatsChart chart,
  List<String> labels = const [],
  List<double> values = const [],
  List<double> xs = const [],
  List<double> ys = const [],
  int colorValue = 0xFF1565C0,
}) => {
  'title': title,
  'chart': chart.name,
  'labels': labels,
  'values': values,
  'xs': xs,
  'ys': ys,
  'color': colorValue,
};

StatsObjectData parseStatsObjectData(Map<String, dynamic> data) {
  List<double> nums(String key) => [
    if (data[key] is List)
      for (final e in data[key] as List)
        if (e is num) e.toDouble(),
  ];
  return StatsObjectData(
    title: data['title'] as String? ?? '統計グラフ',
    chart: StatsChart.values.firstWhere(
      (c) => c.name == data['chart'],
      orElse: () => StatsChart.bar,
    ),
    labels: [
      if (data['labels'] is List)
        for (final e in data['labels'] as List) '$e',
    ],
    values: nums('values'),
    xs: nums('xs'),
    ys: nums('ys'),
    colorValue: (data['color'] as num?)?.toInt() ?? 0xFF1565C0,
  );
}

const List<int> statsPalette = [
  0xFF1565C0,
  0xFFC62828,
  0xFF2E7D32,
  0xFFEF6C00,
  0xFF6A1B9A,
  0xFF00838F,
  0xFFAD1457,
  0xFF558B2F,
  0xFF283593,
  0xFFD84315,
  0xFF00695C,
  0xFF5D4037,
];

/// Renders a stats chart (non-interactive; suitable for note embedding).
class StatsCanvas extends StatelessWidget {
  const StatsCanvas({super.key, required this.data});
  final StatsObjectData data;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return CustomPaint(
      painter: StatsPainter(
        data: data,
        axisColor: scheme.onSurface.withValues(alpha: 0.7),
        gridColor: scheme.onSurface.withValues(alpha: 0.12),
        labelColor: scheme.onSurface.withValues(alpha: 0.75),
        backgroundColor: scheme.surface,
      ),
      size: Size.infinite,
    );
  }
}

class StatsPainter extends CustomPainter {
  StatsPainter({
    required this.data,
    required this.axisColor,
    required this.gridColor,
    required this.labelColor,
    required this.backgroundColor,
  });
  final StatsObjectData data;
  final Color axisColor;
  final Color gridColor;
  final Color labelColor;
  final Color backgroundColor;

  static const double _padL = 44, _padR = 12, _padT = 14, _padB = 30;

  Rect _plot(Size size) =>
      Rect.fromLTRB(_padL, _padT, size.width - _padR, size.height - _padB);

  void _text(Canvas canvas, String s, Offset at, {double size = 11}) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(color: labelColor, fontSize: size),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, at);
  }

  void _axes(Canvas canvas, Size size, double minV, double maxV) {
    final plot = _plot(size);
    final axis = Paint()
      ..color = axisColor
      ..strokeWidth = 1.2;
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final v = minV + (maxV - minV) * i / 4;
      final y = plot.bottom - plot.height * i / 4;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
      _text(canvas, formatNumber(v, digits: 2), Offset(2, y - 6));
    }
    canvas.drawLine(plot.bottomLeft, plot.bottomRight, axis);
    canvas.drawLine(plot.topLeft, plot.bottomLeft, axis);
  }

  double _yFor(Rect plot, double v, double minV, double maxV) =>
      plot.bottom - (v - minV) / (maxV - minV) * plot.height;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = backgroundColor);
    canvas.clipRect(Offset.zero & size);
    switch (data.chart) {
      case StatsChart.bar:
        _paintBars(
          canvas,
          size,
          data.values,
          data.labels,
          histogramMode: false,
        );
      case StatsChart.histogram:
        if (data.values.isEmpty) return;
        final bins = histogram(data.values);
        _paintBars(
          canvas,
          size,
          [for (final b in bins) b.$3.toDouble()],
          [for (final b in bins) formatNumber(b.$1, digits: 1)],
          histogramMode: true,
        );
      case StatsChart.pie:
        _paintPie(canvas, size);
      case StatsChart.line:
        _paintLine(canvas, size);
      case StatsChart.box:
        _paintBox(canvas, size);
      case StatsChart.scatter:
        _paintScatter(canvas, size);
    }
  }

  void _paintBars(
    Canvas canvas,
    Size size,
    List<double> values,
    List<String> labels, {
    required bool histogramMode,
  }) {
    if (values.isEmpty) return;
    final plot = _plot(size);
    final maxV = math.max(0.0, values.reduce(math.max));
    final minV = math.min(0.0, values.reduce(math.min));
    final span = (maxV - minV) == 0 ? 1.0 : maxV - minV;
    _axes(canvas, size, minV, minV + span);
    final slot = plot.width / values.length;
    final zeroY = _yFor(plot, 0, minV, minV + span);
    for (var i = 0; i < values.length; i++) {
      final y = _yFor(plot, values[i], minV, minV + span);
      final rect = Rect.fromLTRB(
        plot.left + slot * i + (histogramMode ? 1 : slot * 0.15),
        math.min(y, zeroY),
        plot.left + slot * (i + 1) - (histogramMode ? 1 : slot * 0.15),
        math.max(y, zeroY),
      );
      canvas.drawRect(
        rect,
        Paint()
          ..color = Color(statsPalette[i % statsPalette.length])
              .withValues(alpha: 0.85),
      );
      _text(
        canvas,
        formatNumber(values[i], digits: 2),
        Offset(rect.left, rect.top - 14),
      );
      final label = i < labels.length ? labels[i] : '${i + 1}';
      _text(canvas, label, Offset(plot.left + slot * i + 2, plot.bottom + 4));
    }
  }

  void _paintPie(Canvas canvas, Size size) {
    final values = data.values.where((v) => v > 0).toList();
    if (values.isEmpty) return;
    final total = values.reduce((a, b) => a + b);
    final center = Offset(size.width * 0.38, size.height / 2);
    final radius = math.min(size.width * 0.32, size.height * 0.42);
    var start = -math.pi / 2;
    for (var i = 0; i < values.length; i++) {
      final sweep = values[i] / total * 2 * math.pi;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        start,
        sweep,
        true,
        Paint()..color = Color(statsPalette[i % statsPalette.length]),
      );
      final label = i < data.labels.length ? data.labels[i] : '${i + 1}';
      final pct = (values[i] / total * 100).toStringAsFixed(1);
      final ly = 16.0 + i * 20;
      canvas.drawRect(
        Rect.fromLTWH(size.width * 0.72, ly, 12, 12),
        Paint()..color = Color(statsPalette[i % statsPalette.length]),
      );
      _text(
        canvas,
        '$label ${formatNumber(values[i])} ($pct%)',
        Offset(size.width * 0.72 + 16, ly),
      );
      start += sweep;
    }
  }

  void _paintLine(Canvas canvas, Size size) {
    final values = data.values;
    if (values.isEmpty) return;
    final plot = _plot(size);
    var minV = values.reduce(math.min);
    var maxV = values.reduce(math.max);
    if (minV == maxV) {
      minV -= 1;
      maxV += 1;
    }
    _axes(canvas, size, minV, maxV);
    final color = Color(data.colorValue);
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = values.length == 1
          ? plot.center.dx
          : plot.left + plot.width * i / (values.length - 1);
      final y = _yFor(plot, values[i], minV, maxV);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
      canvas.drawCircle(Offset(x, y), 3.5, Paint()..color = color);
      _text(canvas, formatNumber(values[i], digits: 2), Offset(x - 8, y - 16));
      final label = i < data.labels.length ? data.labels[i] : '${i + 1}';
      _text(canvas, label, Offset(x - 8, plot.bottom + 4));
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = 2.4
        ..style = PaintingStyle.stroke,
    );
  }

  void _paintBox(Canvas canvas, Size size) {
    if (data.values.isEmpty) return;
    final s = summarize(data.values);
    final plot = _plot(size);
    var minV = s.min, maxV = s.max;
    if (minV == maxV) {
      minV -= 1;
      maxV += 1;
    }
    _axes(canvas, size, minV, maxV);
    final color = Color(data.colorValue);
    final cx = plot.center.dx;
    final halfW = math.min(70.0, plot.width * 0.22);
    double y(double v) => _yFor(plot, v, minV, maxV);
    // Whiskers + caps.
    final line = Paint()
      ..color = color
      ..strokeWidth = 2;
    canvas.drawLine(Offset(cx, y(s.min)), Offset(cx, y(s.q1)), line);
    canvas.drawLine(Offset(cx, y(s.q3)), Offset(cx, y(s.max)), line);
    canvas.drawLine(
      Offset(cx - halfW / 2, y(s.min)),
      Offset(cx + halfW / 2, y(s.min)),
      line,
    );
    canvas.drawLine(
      Offset(cx - halfW / 2, y(s.max)),
      Offset(cx + halfW / 2, y(s.max)),
      line,
    );
    // Box Q1..Q3 and median.
    final box = Rect.fromLTRB(cx - halfW, y(s.q3), cx + halfW, y(s.q1));
    canvas.drawRect(box, Paint()..color = color.withValues(alpha: 0.25));
    canvas.drawRect(
      box,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.drawLine(
      Offset(cx - halfW, y(s.median)),
      Offset(cx + halfW, y(s.median)),
      Paint()
        ..color = Colors.red
        ..strokeWidth = 2.4,
    );
    _text(
      canvas,
      '最大 ${formatNumber(s.max)}',
      Offset(cx + halfW + 8, y(s.max) - 6),
    );
    _text(
      canvas,
      'Q3 ${formatNumber(s.q3)}',
      Offset(cx + halfW + 8, y(s.q3) - 6),
    );
    _text(
      canvas,
      '中央値 ${formatNumber(s.median)}',
      Offset(cx + halfW + 8, y(s.median) - 6),
    );
    _text(
      canvas,
      'Q1 ${formatNumber(s.q1)}',
      Offset(cx + halfW + 8, y(s.q1) - 6),
    );
    _text(
      canvas,
      '最小 ${formatNumber(s.min)}',
      Offset(cx + halfW + 8, y(s.min) - 6),
    );
    // Individual points (jittered horizontally by index).
    for (var i = 0; i < data.values.length; i++) {
      final jx = cx - halfW * 1.7 + (i % 5) * 8;
      canvas.drawCircle(
        Offset(jx, y(data.values[i])),
        3,
        Paint()..color = color.withValues(alpha: 0.7),
      );
    }
  }

  void _paintScatter(Canvas canvas, Size size) {
    if (data.xs.length < 2 || data.xs.length != data.ys.length) return;
    final plot = _plot(size);
    var minX = data.xs.reduce(math.min), maxX = data.xs.reduce(math.max);
    var minY = data.ys.reduce(math.min), maxY = data.ys.reduce(math.max);
    if (minX == maxX) {
      minX -= 1;
      maxX += 1;
    }
    if (minY == maxY) {
      minY -= 1;
      maxY += 1;
    }
    _axes(canvas, size, minY, maxY);
    double px(double x) => plot.left + (x - minX) / (maxX - minX) * plot.width;
    double py(double y) => _yFor(plot, y, minY, maxY);
    _text(
      canvas,
      formatNumber(minX, digits: 2),
      Offset(plot.left, plot.bottom + 4),
    );
    _text(
      canvas,
      formatNumber(maxX, digits: 2),
      Offset(plot.right - 30, plot.bottom + 4),
    );
    // Regression line.
    try {
      final reg = regression(data.xs, data.ys);
      canvas.drawLine(
        Offset(px(minX), py(reg.slope * minX + reg.intercept)),
        Offset(px(maxX), py(reg.slope * maxX + reg.intercept)),
        Paint()
          ..color = Colors.red.withValues(alpha: 0.8)
          ..strokeWidth = 2,
      );
      _text(
        canvas,
        '${reg.equation}  r = ${formatNumber(reg.correlation, digits: 3)}',
        Offset(plot.left + 6, plot.top + 2),
      );
    } on FormatException {
      // No regression line (constant x).
    }
    final color = Color(data.colorValue);
    for (var i = 0; i < data.xs.length; i++) {
      canvas.drawCircle(
        Offset(px(data.xs[i]), py(data.ys[i])),
        4,
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(StatsPainter old) => true;
}

// ---------------------------------------------------------------------------
// Screen
// ---------------------------------------------------------------------------

/// Statistics chart screen. [onInsert] receives the kind=`stats` data map.
class StatsToolScreen extends StatefulWidget {
  const StatsToolScreen({super.key, this.onInsert, this.initialData});
  final void Function(Map<String, dynamic> data)? onInsert;
  final Map<String, dynamic>? initialData;

  @override
  State<StatsToolScreen> createState() => _StatsToolScreenState();
}

class _StatsToolScreenState extends State<StatsToolScreen> {
  StatsChart _chart = StatsChart.bar;
  final _labelsController = TextEditingController(text: '国語, 数学, 英語, 理科, 社会');
  final _valuesController = TextEditingController(text: '80, 65, 92, 74, 58');
  final _pairsController = TextEditingController(
    text: '1,3\n2,5\n3,4\n4,7\n5,8\n6,9',
  );
  String? _error;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialData;
    if (initial != null) {
      final d = parseStatsObjectData(initial);
      _chart = d.chart;
      if (d.labels.isNotEmpty) _labelsController.text = d.labels.join(', ');
      if (d.values.isNotEmpty) {
        _valuesController.text = d.values.map(formatNumber).join(', ');
      }
      if (d.xs.isNotEmpty) {
        _pairsController.text = [
          for (var i = 0; i < d.xs.length; i++)
            '${formatNumber(d.xs[i])},${formatNumber(d.ys[i])}',
        ].join('\n');
      }
    }
  }

  @override
  void dispose() {
    _labelsController.dispose();
    _valuesController.dispose();
    _pairsController.dispose();
    super.dispose();
  }

  StatsObjectData? _currentData() {
    try {
      final labels = _labelsController.text
          .split(RegExp(r'[,、\n]'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      final values = parseDataList(_valuesController.text);
      final xs = <double>[];
      final ys = <double>[];
      for (final line in _pairsController.text.split('\n')) {
        final t = line.trim();
        if (t.isEmpty) continue;
        final pair = parseDataList(t);
        if (pair.length != 2) {
          throw FormatException('「$t」は x,y の組ではありません');
        }
        xs.add(pair[0]);
        ys.add(pair[1]);
      }
      _error = null;
      return StatsObjectData(
        title: '統計グラフ',
        chart: _chart,
        labels: labels,
        values: values,
        xs: xs,
        ys: ys,
        colorValue: 0xFF1565C0,
      );
    } on FormatException catch (e) {
      _error = e.message;
      return null;
    }
  }

  String _summaryText(StatsObjectData d) {
    final lines = <String>[];
    if (d.values.isNotEmpty) {
      lines.add(summarize(d.values).describe());
    }
    if (d.xs.length >= 2 && d.xs.length == d.ys.length) {
      try {
        final reg = regression(d.xs, d.ys);
        lines.add('相関係数 r = ${formatNumber(reg.correlation)}');
        lines.add('共分散 ${formatNumber(reg.covariance)}');
        lines.add('回帰直線 ${reg.equation}');
      } on FormatException catch (e) {
        lines.add(e.message);
      }
    }
    return lines.join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final data = _currentData();
    return Scaffold(
      appBar: AppBar(
        title: const Text('統計グラフ'),
        actions: [
          if (widget.onInsert != null)
            FilledButton.icon(
              icon: const Icon(Icons.note_add),
              label: const Text('ノートに挿入'),
              onPressed: data == null
                  ? null
                  : () => widget.onInsert!(
                      buildStatsObjectData(
                        chart: data.chart,
                        labels: data.labels,
                        values: data.values,
                        xs: data.xs,
                        ys: data.ys,
                        colorValue: data.colorValue,
                      ),
                    ),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Wrap(
            spacing: 6,
            children: [
              for (final c in StatsChart.values)
                ChoiceChip(
                  label: Text(c.label),
                  selected: _chart == c,
                  onSelected: (_) => setState(() => _chart = c),
                ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 320,
            child: data == null
                ? Center(child: Text(_error ?? 'データを入力してください'))
                : ZoomableCanvas(child: StatsCanvas(data: data)),
          ),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const SizedBox(height: 8),
          TextField(
            controller: _labelsController,
            decoration: const InputDecoration(
              labelText: 'ラベル（カンマ区切り）',
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _valuesController,
            decoration: const InputDecoration(
              labelText: 'データ（カンマ・空白・改行区切り）',
              border: OutlineInputBorder(),
            ),
            maxLines: 3,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _pairsController,
            decoration: const InputDecoration(
              labelText: '散布図用 x,y（1行に1組）',
              border: OutlineInputBorder(),
            ),
            maxLines: 4,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          Text('統計量', style: Theme.of(context).textTheme.titleSmall),
          if (data != null) SelectableText(_summaryText(data)),
        ],
      ),
    );
  }
}
