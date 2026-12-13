import 'package:flutter/material.dart';

import '../models/models.dart';
import 'math_text.dart';

/// Text-box font choices. Keys are stored in [TextItem.fontFamily]; each
/// maps to platform font names with fallbacks so iOS / Android / Windows
/// all render something sensible (missing fonts fall through the list
/// instead of breaking).
class TextFontOption {
  const TextFontOption(this.key, this.label, this.family, this.fallback);
  final String? key;
  final String label;
  final String? family;
  final List<String> fallback;
}

const textFontOptions = <TextFontOption>[
  TextFontOption(null, '標準', null, []),
  TextFontOption('gothic', 'ゴシック', 'Hiragino Sans', [
    'Hiragino Kaku Gothic ProN',
    'Yu Gothic UI',
    'Yu Gothic',
    'Meiryo UI',
    'Meiryo',
    'Noto Sans CJK JP',
    'sans-serif',
  ]),
  TextFontOption('mincho', '明朝', 'Hiragino Mincho ProN', [
    'Yu Mincho',
    'MS PMincho',
    'Noto Serif CJK JP',
    'serif',
  ]),
  TextFontOption('maru', '丸ゴシック', 'Hiragino Maru Gothic ProN', [
    'Yu Gothic UI',
    'Meiryo UI',
    'Noto Sans CJK JP',
    'sans-serif',
  ]),
  TextFontOption('kyokasho', '教科書体', 'UD Digi Kyokasho NK-R', [
    'UD Digi Kyokasho N-R',
    'Hiragino Mincho ProN',
    'Yu Mincho',
    'serif',
  ]),
  TextFontOption('mono', '等幅', 'Menlo', [
    'Consolas',
    'MS Gothic',
    'Noto Sans Mono CJK JP',
    'monospace',
  ]),
];

TextFontOption textFontOption(String? key) => textFontOptions.firstWhere(
  (o) => o.key == key,
  orElse: () => textFontOptions.first,
);

/// Style for rendering a text box (canvas, hit-test, edit preview).
TextStyle textItemStyle(TextItem t, {Color? color}) {
  final opt = textFontOption(t.fontFamily);
  return TextStyle(
    color: color ?? Color(t.colorValue),
    fontSize: t.size,
    fontWeight: t.bold ? FontWeight.bold : FontWeight.normal,
    fontStyle: t.italic ? FontStyle.italic : FontStyle.normal,
    decoration: t.underline ? TextDecoration.underline : TextDecoration.none,
    letterSpacing: t.letterSpacing == 0 ? null : t.letterSpacing,
    height: t.lineHeight,
    fontFamily: opt.family,
    fontFamilyFallback: opt.fallback.isEmpty ? null : opt.fallback,
  );
}

/// The text actually drawn for a text box: bullet prefixes per line and
/// TeX-like math formatting when enabled.
String displayText(TextItem t) {
  var body = t.math ? formatMath(t.text) : t.text;
  if (t.bullet == 'none') return body;
  final lines = body.split('\n');
  return [
    for (var i = 0; i < lines.length; i++)
      if (lines[i].trim().isEmpty)
        lines[i]
      else
        switch (t.bullet) {
          'dot' => '・${lines[i]}',
          'number' => '${i + 1}. ${lines[i]}',
          'check' => '☐ ${lines[i]}',
          _ => lines[i],
        },
  ].join('\n');
}

TextAlign textItemAlign(TextItem t) => switch (t.align) {
  'center' => TextAlign.center,
  'right' => TextAlign.right,
  _ => TextAlign.left,
};

/// Layout width of a text box: content width for left-aligned, a fixed
/// box for center/right so alignment is visible.
double textBoxWidth(TextItem t, double available) {
  if (t.align == 'left') return available;
  return available < 420 ? available : 420;
}
