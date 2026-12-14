import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

/// Extracts candidate base colors for a custom theme from a photo:
/// samples pixels, buckets them by hue, and returns the most common
/// vivid colors (most frequent first). Pure and offline.
List<int> extractThemeColors(Uint8List bytes, {int count = 6}) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return const [];
  // Downscale for speed; exact pixels do not matter for a palette.
  final small = img.copyResize(
    decoded,
    width: math.min(decoded.width, 96),
    height: math.min(decoded.height, 96),
  );
  // Bucket key: hue in 15-degree steps + lightness band, so similar
  // colors merge. Track count and the average color per bucket.
  final buckets = <int, (int, double, double, double)>{};
  for (final pixel in small) {
    final r = pixel.r.toDouble();
    final g = pixel.g.toDouble();
    final b = pixel.b.toDouble();
    final hsl = HSLColor.fromColor(
      Color.fromARGB(255, r.round(), g.round(), b.round()),
    );
    // Skip near-white / near-black / gray: they make dull themes.
    if (hsl.lightness > 0.94 || hsl.lightness < 0.06) continue;
    if (hsl.saturation < 0.18) continue;
    final key = (hsl.hue ~/ 15) * 4 + (hsl.lightness * 3).floor();
    final prev = buckets[key];
    buckets[key] = prev == null
        ? (1, r, g, b)
        : (prev.$1 + 1, prev.$2 + r, prev.$3 + g, prev.$4 + b);
  }
  final sorted = buckets.values.toList()..sort((a, b) => b.$1.compareTo(a.$1));
  final colors = <int>[];
  for (final (n, r, g, b) in sorted) {
    final color = Color.fromARGB(
      255,
      (r / n).round(),
      (g / n).round(),
      (b / n).round(),
    );
    // Avoid near-duplicates in the result.
    final hsl = HSLColor.fromColor(color);
    final dup = colors.any((c) {
      final other = HSLColor.fromColor(Color(c));
      var dh = (hsl.hue - other.hue).abs();
      if (dh > 180) dh = 360 - dh;
      return dh < 24 && (hsl.lightness - other.lightness).abs() < 0.18;
    });
    if (!dup) colors.add(color.toARGB32());
    if (colors.length >= count) break;
  }
  return colors;
}

/// Parses '#RRGGBB' / 'RRGGBB' / '#AARRGGBB' into an ARGB int, or null.
int? parseThemeHex(String text) {
  var t = text.trim().replaceFirst('#', '');
  if (t.length == 6) t = 'FF$t';
  if (t.length != 8) return null;
  return int.tryParse(t, radix: 16);
}

String hexOfColor(int argb) =>
    '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
