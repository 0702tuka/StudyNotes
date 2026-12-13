import 'dart:math' as math;

import '../models/models.dart';

/// "Beautiful handwriting" correction: clusters strokes into
/// characters, then gently unifies slant, character size, spacing
/// and line pitch. Pure function — the input strokes are not modified
/// and the returned strokes keep their pen/colour/width/layer, so the
/// caller can preview, apply, or discard the result (original ink is
/// preserved until the caller swaps it in).
class BeautifyOptions {
  const BeautifyOptions({
    this.strength = 0.7,
    this.targetHeight,
    this.spacingFactor = 1.0,
    this.linePitchFactor = 1.0,
    this.vertical,
  });

  /// 0 = no change, 1 = full correction. Values in between blend.
  final double strength;

  /// Target character height in page units. Null = median height of
  /// the detected characters.
  final double? targetHeight;

  /// Multiplier for the (median) gap between characters.
  final double spacingFactor;

  /// Multiplier for the (median) line pitch. 1 keeps the original
  /// rhythm, >1 spreads lines apart.
  final double linePitchFactor;

  /// Force vertical writing; null auto-detects from the layout.
  final bool? vertical;
}

/// One detected character: the strokes that belong together.
class CharacterCluster {
  CharacterCluster(this.strokeIndexes, this.bounds);
  final List<int> strokeIndexes;
  final ({double left, double top, double right, double bottom}) bounds;
  double get width => bounds.right - bounds.left;
  double get height => bounds.bottom - bounds.top;
  double get centerX => (bounds.left + bounds.right) / 2;
  double get centerY => (bounds.top + bounds.bottom) / 2;
}

class HandwritingBeautifier {
  HandwritingBeautifier._();

  /// Group stroke indexes into characters by bounding-box proximity.
  /// Strokes whose boxes overlap or nearly touch (relative to the
  /// median stroke height) belong to the same character — this keeps
  /// multi-stroke kanji and dotted letters together.
  static List<CharacterCluster> clusterCharacters(List<Stroke> strokes) {
    final usable = [
      for (var i = 0; i < strokes.length; i++)
        if (strokes[i].points.isNotEmpty && !strokes[i].locked) i,
    ];
    if (usable.isEmpty) return const [];
    final heights = usable.map((i) => _height(strokes[i])).toList()..sort();
    final medianH = heights[heights.length ~/ 2];
    final gap = math.max(2.0, medianH * 0.28);

    // Union-find over strokes.
    final parent = {for (final i in usable) i: i};
    int find(int a) => parent[a] == a ? a : parent[a] = find(parent[a]!);
    void union(int a, int b) {
      final ra = find(a), rb = find(b);
      if (ra != rb) parent[ra] = rb;
    }

    for (var a = 0; a < usable.length; a++) {
      for (var b = a + 1; b < usable.length; b++) {
        final ba = strokes[usable[a]].bounds;
        final bb = strokes[usable[b]].bounds;
        final dx = math.max(
          0.0,
          math.max(ba.left - bb.right, bb.left - ba.right),
        );
        final dy = math.max(
          0.0,
          math.max(ba.top - bb.bottom, bb.top - ba.bottom),
        );
        if (dx <= gap && dy <= gap) union(usable[a], usable[b]);
      }
    }
    final groups = <int, List<int>>{};
    for (final i in usable) {
      groups.putIfAbsent(find(i), () => []).add(i);
    }
    return [
      for (final indexes in groups.values)
        CharacterCluster(indexes, _unionBounds(strokes, indexes)),
    ];
  }

  static double _height(Stroke s) {
    final b = s.bounds;
    return math.max(1.0, b.bottom - b.top);
  }

  static ({double left, double top, double right, double bottom}) _unionBounds(
    List<Stroke> strokes,
    List<int> indexes,
  ) {
    var l = double.infinity, t = double.infinity;
    var r = -double.infinity, b = -double.infinity;
    for (final i in indexes) {
      final bb = strokes[i].bounds;
      l = math.min(l, bb.left);
      t = math.min(t, bb.top);
      r = math.max(r, bb.right);
      b = math.max(b, bb.bottom);
    }
    return (left: l, top: t, right: r, bottom: b);
  }

  static double _median(List<double> xs) {
    if (xs.isEmpty) return 0;
    final sorted = List.of(xs)..sort();
    final mid = sorted.length ~/ 2;
    return sorted.length.isOdd
        ? sorted[mid]
        : (sorted[mid - 1] + sorted[mid]) / 2;
  }

  /// Estimate writing slant (dx per dy) from near-vertical segments.
  static double estimateSlant(List<Stroke> strokes) {
    final slopes = <double>[];
    for (final s in strokes) {
      var start = 0;
      for (var i = 1; i < s.points.length; i++) {
        final dx = s.points[i].x - s.points[start].x;
        final dy = s.points[i].y - s.points[start].y;
        if (dy.abs() >= 8) {
          if (dy.abs() > dx.abs() * 1.5) slopes.add(dx / dy);
          start = i;
        }
      }
    }
    if (slopes.isEmpty) return 0;
    return _median(slopes).clamp(-0.4, 0.4);
  }

  /// Return corrected copies of [strokes] (same order, same ids).
  /// Locked strokes and empty strokes pass through unchanged.
  static List<Stroke> beautify(
    List<Stroke> strokes, {
    BeautifyOptions options = const BeautifyOptions(),
  }) {
    final strength = options.strength.clamp(0.0, 1.0);
    if (strength == 0 || strokes.isEmpty) return List.of(strokes);

    final vertical = options.vertical ?? _looksVertical(strokes);
    if (vertical) {
      // Transpose, correct as horizontal text, transpose back.
      final transposed = [for (final s in strokes) _transpose(s)];
      final fixed = _beautifyHorizontal(
        transposed,
        options: BeautifyOptions(
          strength: strength,
          targetHeight: options.targetHeight,
          spacingFactor: options.spacingFactor,
          linePitchFactor: options.linePitchFactor,
          vertical: false,
        ),
      );
      return [for (final s in fixed) _transpose(s)];
    }
    return _beautifyHorizontal(strokes, options: options);
  }

  static bool _looksVertical(List<Stroke> strokes) {
    final clusters = clusterCharacters(strokes);
    if (clusters.length < 3) return false;
    final xs = clusters.map((c) => c.centerX).toList();
    final ys = clusters.map((c) => c.centerY).toList();
    final xSpread = xs.reduce(math.max) - xs.reduce(math.min);
    final ySpread = ys.reduce(math.max) - ys.reduce(math.min);
    final medianH = _median(clusters.map((c) => c.height).toList());
    // Characters stacked in a column: tall spread, narrow x spread.
    return ySpread > xSpread * 1.8 && xSpread < medianH * 1.2;
  }

  static Stroke _transpose(Stroke s) => _withPoints(s, [
    for (final p in s.points)
      InkPoint(p.y, p.x, pressure: p.pressure, tilt: p.tilt, t: p.t),
  ]);

  static Stroke _withPoints(Stroke s, List<InkPoint> points) => Stroke(
    id: s.id,
    pen: s.pen,
    colorValue: s.colorValue,
    width: s.width,
    points: points,
    shape: s.shape,
    recordingId: s.recordingId,
    recordingOffsetMs: s.recordingOffsetMs,
    layerId: s.layerId,
    locked: s.locked,
    groupId: s.groupId,
  );

  static List<Stroke> _beautifyHorizontal(
    List<Stroke> strokes, {
    required BeautifyOptions options,
  }) {
    final strength = options.strength.clamp(0.0, 1.0);
    final clusters = clusterCharacters(strokes);
    if (clusters.isEmpty) return List.of(strokes);

    final medianH = _median(clusters.map((c) => c.height).toList());
    final targetH = options.targetHeight ?? medianH;
    final slant = estimateSlant(strokes);

    // Group clusters into lines by vertical overlap.
    final lines = <List<CharacterCluster>>[];
    final byTop = List.of(clusters)
      ..sort((a, b) => a.centerY.compareTo(b.centerY));
    for (final c in byTop) {
      var placed = false;
      for (final line in lines) {
        final lineCenter =
            line.map((e) => e.centerY).reduce((a, b) => a + b) / line.length;
        if ((c.centerY - lineCenter).abs() < medianH * 0.6) {
          line.add(c);
          placed = true;
          break;
        }
      }
      if (!placed) lines.add([c]);
    }
    for (final line in lines) {
      line.sort((a, b) => a.bounds.left.compareTo(b.bounds.left));
    }
    lines.sort((a, b) => a.first.centerY.compareTo(b.first.centerY));

    // Median inter-character gap and line pitch, for uniform spacing.
    final gaps = <double>[];
    for (final line in lines) {
      for (var i = 0; i + 1 < line.length; i++) {
        final g = line[i + 1].bounds.left - line[i].bounds.right;
        if (g > 0 && g < medianH * 2) gaps.add(g);
      }
    }
    final targetGap =
        (gaps.isEmpty ? medianH * 0.25 : _median(gaps)) * options.spacingFactor;
    final baselines = [
      for (final line in lines)
        _median(line.map((c) => c.bounds.bottom).toList()),
    ];
    final pitches = <double>[
      for (var i = 0; i + 1 < baselines.length; i++)
        if (baselines[i + 1] - baselines[i] > 0)
          baselines[i + 1] - baselines[i],
    ];
    final targetPitch =
        (pitches.isEmpty ? medianH * 1.6 : _median(pitches)) *
        options.linePitchFactor.clamp(0.5, 3.0);

    // Per-cluster affine transform: deskew (shear), scale height
    // toward target, then translate to the unified baseline/spacing.
    final transforms = <int, List<InkPoint> Function(List<InkPoint>)>{};
    for (var li = 0; li < lines.length; li++) {
      final line = lines[li];
      final idealBaseline = baselines.first + targetPitch * li;
      final baseline =
          baselines[li] + (idealBaseline - baselines[li]) * strength;
      var cursor = line.first.bounds.left;
      for (final cluster in line) {
        final h = math.max(1.0, cluster.height);
        // Tall clusters (descenders etc.) scale less aggressively.
        final desiredScale = (targetH / h).clamp(0.6, 1.7);
        final scale = 1 + (desiredScale - 1) * strength;
        final newWidth = cluster.width * scale;
        final idealLeft = cursor;
        final left =
            cluster.bounds.left + (idealLeft - cluster.bounds.left) * strength;
        cursor = idealLeft + newWidth + targetGap;
        // Anchor: cluster bottom sits on the baseline, except very
        // tall clusters whose top aligns to baseline - targetH.
        final anchorBottom = cluster.bounds.bottom;
        final originX = cluster.bounds.left;
        final originY = anchorBottom;
        final destX = left;
        final destY = baseline;
        for (final index in cluster.strokeIndexes) {
          transforms[index] = (points) => [
            for (final p in points)
              InkPoint(
                destX +
                    ((p.x - originX) - slant * strength * (p.y - originY)) *
                        scale,
                destY + (p.y - originY) * scale,
                pressure: p.pressure,
                tilt: p.tilt,
                t: p.t,
              ),
          ];
        }
      }
    }

    return [
      for (var i = 0; i < strokes.length; i++)
        if (transforms.containsKey(i))
          _withPoints(strokes[i], transforms[i]!(strokes[i].points))
        else
          strokes[i],
    ];
  }
}
