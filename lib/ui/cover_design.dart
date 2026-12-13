import 'package:flutter/material.dart';

/// Cover design presets for notebooks (Goodnotes/CollaNote style).
const coverStyles = <(String, String)>[
  ('pop', 'ポップ'),
  ('solid', 'ソリッド'),
  ('gradient', 'グラデーション'),
  ('dots', 'ドット'),
  ('stripes', 'ストライプ'),
  ('check', 'チェック'),
];

/// Draws a notebook cover for [style] in [colorValue].
/// Fills its parent; caller provides size/clipping.
class CoverDesign extends StatelessWidget {
  const CoverDesign({super.key, required this.style, required this.colorValue});

  final String style;
  final int colorValue;

  @override
  Widget build(BuildContext context) {
    final base = Color(colorValue);
    return CustomPaint(
      painter: _CoverPainter(style, base),
      size: Size.infinite,
    );
  }
}

class _CoverPainter extends CustomPainter {
  _CoverPainter(this.style, this.base);
  final String style;
  final Color base;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final light = Color.lerp(base, Colors.white, 0.35)!;
    final dark = Color.lerp(base, Colors.black, 0.22)!;
    switch (style) {
      case 'solid':
        canvas.drawRect(rect, Paint()..color = base);
        // Spine line near the right edge, like a bound notebook.
        canvas.drawRect(
          Rect.fromLTWH(size.width * 0.88, 0, size.width * 0.035, size.height),
          Paint()..color = dark,
        );
      case 'gradient':
        canvas.drawRect(
          rect,
          Paint()
            ..shader = LinearGradient(
              colors: [light, base, dark],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ).createShader(rect),
        );
      case 'dots':
        canvas.drawRect(rect, Paint()..color = light);
        final dot = Paint()..color = Colors.white.withValues(alpha: 0.75);
        const step = 22.0;
        var row = 0;
        for (var y = step / 2; y < size.height; y += step, row++) {
          for (
            var x = step / 2 + (row.isOdd ? step / 2 : 0);
            x < size.width;
            x += step
          ) {
            canvas.drawCircle(Offset(x, y), 3.2, dot);
          }
        }
        canvas.drawRect(
          Rect.fromLTWH(0, 0, size.width * 0.07, size.height),
          Paint()..color = base,
        );
      case 'stripes':
        canvas.drawRect(rect, Paint()..color = base);
        final stripe = Paint()..color = Colors.white.withValues(alpha: 0.35);
        const w = 14.0;
        for (var x = -size.height; x < size.width; x += w * 2) {
          final path = Path()
            ..moveTo(x, size.height)
            ..lineTo(x + size.height, 0)
            ..lineTo(x + size.height + w, 0)
            ..lineTo(x + w, size.height)
            ..close();
          canvas.drawPath(path, stripe);
        }
      case 'check':
        canvas.drawRect(rect, Paint()..color = light);
        final line = Paint()
          ..color = base.withValues(alpha: 0.45)
          ..strokeWidth = 7;
        const step = 30.0;
        for (var x = step; x < size.width; x += step) {
          canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
        }
        for (var y = step; y < size.height; y += step) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
        }
      default: // pop: solid + darker band
        canvas.drawRect(rect, Paint()..color = base);
        canvas.drawRect(
          Rect.fromLTWH(size.width * 0.86, 0, size.width * 0.06, size.height),
          Paint()..color = dark,
        );
        canvas.drawRect(
          Rect.fromLTWH(0, size.height * 0.78, size.width, size.height * 0.06),
          Paint()..color = Colors.white.withValues(alpha: 0.35),
        );
    }
  }

  @override
  bool shouldRepaint(_CoverPainter old) =>
      old.style != style || old.base != base;
}
