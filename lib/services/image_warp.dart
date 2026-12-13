import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'mlkit_service.dart';

/// Print-photo cleanup: perspective (trapezoid) correction plus
/// best-effort detection helpers. Pure Dart on the `image` package,
/// works on every platform.
///
/// Accuracy limits, stated plainly: corner auto-detection assumes a
/// light sheet on a darker background (or vice versa); answer-box
/// detection finds axis-aligned ruled rectangles and will miss
/// hand-drawn or heavily skewed boxes. Both are starting points the
/// user adjusts — never silently trusted.
class ImageWarp {
  ImageWarp._();

  /// Warp the quadrilateral [corners] (top-left, top-right,
  /// bottom-right, bottom-left, in source pixels) to a rectangle.
  /// Output size comes from the longer edges unless overridden.
  /// Returns JPEG bytes, or null when the image cannot be decoded or
  /// the quadrilateral is degenerate.
  static Uint8List? perspectiveCorrect(
    Uint8List bytes,
    List<({double x, double y})> corners, {
    int? outWidth,
    int? outHeight,
    int quality = 90,
  }) {
    final src = img.decodeImage(bytes);
    if (src == null || corners.length != 4) return null;
    final warped = warpImage(
      src,
      corners,
      outWidth: outWidth,
      outHeight: outHeight,
    );
    if (warped == null) return null;
    return Uint8List.fromList(img.encodeJpg(warped, quality: quality));
  }

  static img.Image? warpImage(
    img.Image src,
    List<({double x, double y})> corners, {
    int? outWidth,
    int? outHeight,
  }) {
    if (corners.length != 4) return null;
    double dist(({double x, double y}) a, ({double x, double y}) b) =>
        math.sqrt(math.pow(a.x - b.x, 2) + math.pow(a.y - b.y, 2));
    final w =
        outWidth ??
        math
            .max(dist(corners[0], corners[1]), dist(corners[3], corners[2]))
            .round();
    final h =
        outHeight ??
        math
            .max(dist(corners[0], corners[3]), dist(corners[1], corners[2]))
            .round();
    if (w < 8 || h < 8) return null;
    // Homography mapping destination rectangle -> source quad, solved
    // from the four correspondences, then inverse-mapped per pixel
    // with bilinear sampling.
    final dst = <({double x, double y})>[
      (x: 0, y: 0),
      (x: w - 1.0, y: 0),
      (x: w - 1.0, y: h - 1.0),
      (x: 0, y: h - 1.0),
    ];
    final homography = _solveHomography(dst, corners);
    if (homography == null) return null;
    final out = img.Image(width: w, height: h);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final denom = homography[6] * x + homography[7] * y + homography[8];
        if (denom == 0) continue;
        final sx =
            (homography[0] * x + homography[1] * y + homography[2]) / denom;
        final sy =
            (homography[3] * x + homography[4] * y + homography[5]) / denom;
        out.setPixel(x, y, _sampleBilinear(src, sx, sy));
      }
    }
    return out;
  }

  static img.Color _sampleBilinear(img.Image src, double x, double y) {
    final x0 = x.floor().clamp(0, src.width - 1);
    final y0 = y.floor().clamp(0, src.height - 1);
    final x1 = (x0 + 1).clamp(0, src.width - 1);
    final y1 = (y0 + 1).clamp(0, src.height - 1);
    final fx = (x - x0).clamp(0.0, 1.0);
    final fy = (y - y0).clamp(0.0, 1.0);
    num channel(num a, num b, num c, num d) =>
        (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy;
    final p00 = src.getPixel(x0, y0);
    final p10 = src.getPixel(x1, y0);
    final p01 = src.getPixel(x0, y1);
    final p11 = src.getPixel(x1, y1);
    return img.ColorRgb8(
      channel(p00.r, p10.r, p01.r, p11.r).round().clamp(0, 255),
      channel(p00.g, p10.g, p01.g, p11.g).round().clamp(0, 255),
      channel(p00.b, p10.b, p01.b, p11.b).round().clamp(0, 255),
    );
  }

  /// Solve the 3x3 homography (h33 = 1) mapping [from] points to [to].
  static List<double>? _solveHomography(
    List<({double x, double y})> from,
    List<({double x, double y})> to,
  ) {
    // 8 equations, 8 unknowns; Gaussian elimination with pivoting.
    final a = List.generate(8, (_) => List<double>.filled(9, 0));
    for (var i = 0; i < 4; i++) {
      final x = from[i].x, y = from[i].y;
      final u = to[i].x, v = to[i].y;
      a[2 * i] = [x, y, 1, 0, 0, 0, -u * x, -u * y, u];
      a[2 * i + 1] = [0, 0, 0, x, y, 1, -v * x, -v * y, v];
    }
    for (var col = 0; col < 8; col++) {
      var pivot = col;
      for (var row = col + 1; row < 8; row++) {
        if (a[row][col].abs() > a[pivot][col].abs()) pivot = row;
      }
      if (a[pivot][col].abs() < 1e-12) return null;
      if (pivot != col) {
        final tmp = a[col];
        a[col] = a[pivot];
        a[pivot] = tmp;
      }
      for (var row = 0; row < 8; row++) {
        if (row == col) continue;
        final factor = a[row][col] / a[col][col];
        for (var k = col; k < 9; k++) {
          a[row][k] -= factor * a[col][k];
        }
      }
    }
    return [for (var i = 0; i < 8; i++) a[i][8] / a[i][i], 1.0];
  }

  /// Best-effort document corner detection: threshold against the
  /// border colour, then take the extreme sheet pixels. Returns
  /// TL/TR/BR/BL in pixels, or null when no clear sheet is found
  /// (caller falls back to manual corners).
  static List<({double x, double y})>? detectCorners(Uint8List bytes) {
    final src = img.decodeImage(bytes);
    if (src == null) return null;
    return detectCornersInImage(src);
  }

  static List<({double x, double y})>? detectCornersInImage(img.Image src) {
    // Work on a downscaled copy for speed; scale corners back up.
    const maxSide = 480;
    final scale = math.max(src.width, src.height) / maxSide;
    final small = scale > 1
        ? img.copyResize(
            src,
            width: (src.width / scale).round(),
            height: (src.height / scale).round(),
          )
        : src;
    double luminance(img.Pixel p) =>
        0.299 * p.r.toDouble() + 0.587 * p.g.toDouble() + 0.114 * p.b;
    // Background estimate from the four image corners.
    final bgSamples = [
      luminance(small.getPixel(2, 2)),
      luminance(small.getPixel(small.width - 3, 2)),
      luminance(small.getPixel(2, small.height - 3)),
      luminance(small.getPixel(small.width - 3, small.height - 3)),
    ]..sort();
    final bg = bgSamples[1];
    // Sheet pixels differ from the background by a clear margin.
    bool isSheet(int x, int y) =>
        (luminance(small.getPixel(x, y)) - bg).abs() > 45;
    var sheetCount = 0;
    ({double x, double y})? tl, tr, br, bl;
    var bestTl = double.infinity, bestBr = -double.infinity;
    var bestTr = -double.infinity, bestBl = double.infinity;
    for (var y = 0; y < small.height; y++) {
      for (var x = 0; x < small.width; x++) {
        if (!isSheet(x, y)) continue;
        sheetCount++;
        final sum = (x + y).toDouble();
        final diff = (x - y).toDouble();
        if (sum < bestTl) {
          bestTl = sum;
          tl = (x: x.toDouble(), y: y.toDouble());
        }
        if (sum > bestBr) {
          bestBr = sum;
          br = (x: x.toDouble(), y: y.toDouble());
        }
        if (diff > bestTr) {
          bestTr = diff;
          tr = (x: x.toDouble(), y: y.toDouble());
        }
        if (diff < bestBl) {
          bestBl = diff;
          bl = (x: x.toDouble(), y: y.toDouble());
        }
      }
    }
    final ratio = sheetCount / (small.width * small.height);
    if (tl == null || ratio < 0.15 || ratio > 0.98) return null;
    final factor = scale > 1 ? scale : 1.0;
    return [
      for (final c in [tl, tr!, br!, bl!]) (x: c.x * factor, y: c.y * factor),
    ];
  }

  /// Detect axis-aligned ruled rectangles (answer boxes) from long
  /// horizontal/vertical dark runs. Simple and honest about limits:
  /// needs fairly straight, dark borders; returns boxes sorted
  /// top-to-bottom, left-to-right, in source pixels.
  static List<({double left, double top, double right, double bottom})>
  detectAnswerBoxes(Uint8List bytes, {int minSize = 40}) {
    final src = img.decodeImage(bytes);
    if (src == null) return const [];
    return detectAnswerBoxesInImage(src, minSize: minSize);
  }

  static List<({double left, double top, double right, double bottom})>
  detectAnswerBoxesInImage(img.Image src, {int minSize = 40}) {
    bool dark(int x, int y) {
      final p = src.getPixel(x, y);
      return p.r < 130 && p.g < 130 && p.b < 130;
    }

    // Horizontal runs: (y, xStart, xEnd) with length >= minSize.
    final hRuns = <({int y, int x0, int x1})>[];
    for (var y = 0; y < src.height; y++) {
      var start = -1;
      for (var x = 0; x <= src.width; x++) {
        final isDark = x < src.width && dark(x, y);
        if (isDark && start < 0) start = x;
        if (!isDark && start >= 0) {
          if (x - start >= minSize) hRuns.add((y: y, x0: start, x1: x - 1));
          start = -1;
        }
      }
    }
    // Pair a top edge with a bottom edge of similar span, then verify
    // both vertical sides are mostly dark.
    final boxes = <({double left, double top, double right, double bottom})>[];
    for (var i = 0; i < hRuns.length; i++) {
      for (var j = i + 1; j < hRuns.length; j++) {
        final top = hRuns[i], bottom = hRuns[j];
        final height = bottom.y - top.y;
        if (height < minSize || height > src.height * 0.8) continue;
        if ((top.x0 - bottom.x0).abs() > 6 || (top.x1 - bottom.x1).abs() > 6) {
          continue;
        }
        bool sideDark(int x) {
          var hits = 0, total = 0;
          for (var y = top.y; y <= bottom.y; y += 2) {
            total++;
            if (dark(x, y) ||
                (x > 0 && dark(x - 1, y)) ||
                (x + 1 < src.width && dark(x + 1, y))) {
              hits++;
            }
          }
          return total > 0 && hits / total > 0.8;
        }

        if (!sideDark(top.x0) || !sideDark(top.x1)) continue;
        final box = (
          left: top.x0.toDouble(),
          top: top.y.toDouble(),
          right: top.x1.toDouble(),
          bottom: bottom.y.toDouble(),
        );
        final duplicate = boxes.any(
          (b) =>
              (b.left - box.left).abs() < 8 &&
              (b.top - box.top).abs() < 8 &&
              (b.right - box.right).abs() < 8 &&
              (b.bottom - box.bottom).abs() < 8,
        );
        if (!duplicate) boxes.add(box);
      }
    }
    // Drop boxes fully contained in another (inner ruling lines).
    final outer = boxes.where((b) {
      return !boxes.any(
        (o) =>
            o != b &&
            o.left <= b.left + 4 &&
            o.top <= b.top + 4 &&
            o.right >= b.right - 4 &&
            o.bottom >= b.bottom - 4 &&
            (o.right - o.left) * (o.bottom - o.top) >
                (b.right - b.left) * (b.bottom - b.top) * 1.2,
      );
    }).toList();
    outer.sort((a, b) {
      final dy = a.top.compareTo(b.top);
      return dy != 0 ? dy : a.left.compareTo(b.left);
    });
    return outer;
  }

  /// Question numbers at the start of OCR lines: `1.` `(2)` `問3`
  /// `No.4` `Q5` etc., with the line box for highlighting.
  static List<({int number, OcrBoxLine line})> detectQuestionNumbers(
    List<OcrBoxLine> lines,
  ) {
    final pattern = RegExp(
      r'^\s*(?:問|問題|No\.?|Q)?\s*[（(]?(\d{1,3})(?:[)）.．:：、]|\s)',
      caseSensitive: false,
    );
    final out = <({int number, OcrBoxLine line})>[];
    for (final line in lines) {
      final m = pattern.firstMatch(line.text.trim());
      if (m != null) {
        final n = int.tryParse(m.group(1)!);
        if (n != null) out.add((number: n, line: line));
      }
    }
    return out;
  }
}
