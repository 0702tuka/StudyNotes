import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../ink/ink_engine.dart';
import '../models/models.dart';
import 'text_fonts.dart';

/// Renders paper templates (ruled/grid/dots/cornell/manuscript/english/
/// staff/coordinate/flashcard/planner) inside [rect].
void paintPaper(
  Canvas canvas,
  Rect rect,
  PaperTemplate paper,
  Color lineColor,
  double spacing,
) {
  if (paper == PaperTemplate.blank) return;
  final paint = Paint()
    ..color = lineColor
    ..strokeWidth = 1
    ..isAntiAlias = true;
  final s = spacing <= 0 ? 32.0 : spacing;

  void hLine(double y, [double x0 = 0, double? x1]) => canvas.drawLine(
    Offset(rect.left + x0, y),
    Offset(x1 == null ? rect.right : rect.left + x1, y),
    paint,
  );
  void vLine(double x, [double y0 = 0, double? y1]) => canvas.drawLine(
    Offset(x, rect.top + y0),
    Offset(x, y1 == null ? rect.bottom : rect.top + y1),
    paint,
  );

  switch (paper) {
    case PaperTemplate.lined:
      for (var y = rect.top + s; y < rect.bottom; y += s) {
        hLine(y);
      }
      // Margin rule.
      paint.color = const Color(0xFFF0A8A8);
      vLine(rect.left + 48);
    case PaperTemplate.grid:
      for (var y = rect.top + s; y < rect.bottom; y += s) {
        hLine(y);
      }
      for (var x = rect.left + s; x < rect.right; x += s) {
        vLine(x);
      }
    case PaperTemplate.dots:
      paint.style = PaintingStyle.fill;
      for (var y = rect.top + s; y < rect.bottom; y += s) {
        for (var x = rect.left + s; x < rect.right; x += s) {
          canvas.drawCircle(Offset(x, y), 1.4, paint);
        }
      }
    case PaperTemplate.cornell:
      final cueX = rect.left + rect.width * 0.28;
      final summaryY = rect.bottom - rect.height * 0.18;
      paint.strokeWidth = 1.6;
      vLine(cueX, 0, summaryY - rect.top);
      hLine(summaryY);
      paint.strokeWidth = 1;
      for (var y = rect.top + s; y < summaryY; y += s) {
        hLine(y, rect.width * 0.28);
      }
    case PaperTemplate.manuscript:
      // 原稿用紙: character cells with a center guide cross per cell.
      final cell = s;
      for (var y = rect.top + cell; y <= rect.bottom; y += cell) {
        hLine(y);
      }
      for (var x = rect.left + cell; x <= rect.right; x += cell) {
        vLine(x);
      }
      paint.color = lineColor.withValues(alpha: 0.35);
      for (var y = rect.top + cell / 2; y < rect.bottom; y += cell) {
        hLine(y);
      }
      for (var x = rect.left + cell / 2; x < rect.right; x += cell) {
        vLine(x);
      }
    case PaperTemplate.english:
      // Four-line staffs for English handwriting.
      final unit = s / 2;
      var y = rect.top + s;
      while (y + unit * 3 < rect.bottom) {
        for (var i = 0; i < 4; i++) {
          paint.color = i == 1 || i == 2
              ? lineColor
              : lineColor.withValues(alpha: 0.5);
          hLine(y + unit * i);
        }
        y += unit * 5;
      }
    case PaperTemplate.staff:
      var y = rect.top + s;
      while (y + s * 0.9 < rect.bottom) {
        for (var i = 0; i < 5; i++) {
          hLine(y + i * s * 0.22);
        }
        y += s * 1.9;
      }
    case PaperTemplate.coordinate:
      final cx = rect.center.dx, cy = rect.center.dy;
      paint.color = lineColor.withValues(alpha: 0.45);
      for (var x = cx % s; x < rect.width; x += s) {
        vLine(rect.left + x);
      }
      for (var y = cy % s; y < rect.height; y += s) {
        hLine(rect.top + y);
      }
      paint
        ..color = const Color(0xFF5A6B8A)
        ..strokeWidth = 1.8;
      vLine(cx);
      hLine(cy);
    case PaperTemplate.flashcard:
      hLine(rect.center.dy);
      paint.color = lineColor.withValues(alpha: 0.5);
      for (var y = rect.top + s; y < rect.bottom; y += s) {
        if ((y - rect.center.dy).abs() > 2) hLine(y);
      }
    case PaperTemplate.planner:
      final rowH = s * 1.4;
      for (var y = rect.top + rowH; y < rect.bottom; y += rowH) {
        hLine(y);
      }
      vLine(rect.left + 90);
      vLine(rect.right - 70);
    case PaperTemplate.blank:
      break;
  }
}

/// Full page surface: paper/margins, PDF page image, images, ink, texts.
/// [pdfImage] is the rendered PDF page (null for plain paper pages).
class PagePainter extends CustomPainter {
  PagePainter({
    required this.page,
    this.pdfImage,
    this.liveStroke,
    this.lassoPolygon,
    this.selectedStrokeIds = const {},
    this.redSheet = false,
    this.revealedIds = const {},
    this.hideColorValue = 0xFFE05252,
    this.templateImage,
    this.highlightedStrokeIds = const {},
  });

  final NotePage page;
  final ui.Image? pdfImage;
  final Stroke? liveStroke;
  final List<InkPoint>? lassoPolygon;
  final Set<String> selectedStrokeIds;

  /// 赤シート: red ink is hidden under a red overlay until revealed.
  final bool redSheet;
  final Set<String> revealedIds;

  /// Color hidden by the sheet (user-selectable; default red).
  final int hideColorValue;

  /// Custom template background image (already decoded/rendered).
  final ui.Image? templateImage;

  /// Strokes highlighted during recording-synced playback.
  final Set<String> highlightedStrokeIds;

  static bool isReddish(int colorValue) =>
      isHiddenColor(colorValue, 0xFFE05252);

  /// True when [colorValue] is close in hue to [hideValue] (the color the
  /// sheet hides). Pale/gray colors only match a pale/gray hide color.
  static bool isHiddenColor(int colorValue, int hideValue) {
    final c = HSVColor.fromColor(Color(colorValue));
    final h = HSVColor.fromColor(Color(hideValue));
    if (h.saturation < 0.2) {
      return c.saturation < 0.2 && (c.value - h.value).abs() < 0.35;
    }
    if (c.saturation < 0.25 || c.value < 0.25) return false;
    var diff = (c.hue - h.hue).abs() % 360;
    if (diff > 180) diff = 360 - diff;
    return diff < 28;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final full = Offset.zero & size;
    canvas.drawRect(full, Paint()..color = Color(page.paperColorValue));

    if (page.isPdf) {
      // Margin areas get their own paper ruling.
      final pdfRect = Rect.fromLTWH(
        page.marginLeft,
        page.marginTop,
        page.pdfWidth ?? page.width,
        page.pdfHeight ?? page.height,
      );
      if (page.marginRight > 0) {
        paintPaper(
          canvas,
          Rect.fromLTWH(pdfRect.right, 0, page.marginRight, size.height),
          page.marginPaper,
          Color(page.lineColorValue),
          page.spacing,
        );
      }
      if (page.marginLeft > 0) {
        paintPaper(
          canvas,
          Rect.fromLTWH(0, 0, page.marginLeft, size.height),
          page.marginPaper,
          Color(page.lineColorValue),
          page.spacing,
        );
      }
      if (page.marginTop > 0) {
        paintPaper(
          canvas,
          Rect.fromLTWH(pdfRect.left, 0, pdfRect.width, page.marginTop),
          page.marginPaper,
          Color(page.lineColorValue),
          page.spacing,
        );
      }
      if (page.marginBottom > 0) {
        paintPaper(
          canvas,
          Rect.fromLTWH(
            pdfRect.left,
            pdfRect.bottom,
            pdfRect.width,
            page.marginBottom,
          ),
          page.marginPaper,
          Color(page.lineColorValue),
          page.spacing,
        );
      }
      if (pdfImage != null) {
        canvas.drawImageRect(
          pdfImage!,
          Rect.fromLTWH(
            0,
            0,
            pdfImage!.width.toDouble(),
            pdfImage!.height.toDouble(),
          ),
          pdfRect,
          Paint()..filterQuality = FilterQuality.medium,
        );
      } else {
        canvas.drawRect(pdfRect, Paint()..color = const Color(0xFFF2F2F5));
      }
      // Divider between material and margin.
      final divider = Paint()
        ..color = const Color(0xFFD5DCEA)
        ..strokeWidth = 1.5;
      if (page.marginRight > 0) {
        canvas.drawLine(
          Offset(pdfRect.right, 0),
          Offset(pdfRect.right, size.height),
          divider,
        );
      }
      if (page.marginLeft > 0) {
        canvas.drawLine(
          Offset(pdfRect.left, 0),
          Offset(pdfRect.left, size.height),
          divider,
        );
      }
    } else {
      if (templateImage != null) {
        canvas.drawImageRect(
          templateImage!,
          Rect.fromLTWH(
            0,
            0,
            templateImage!.width.toDouble(),
            templateImage!.height.toDouble(),
          ),
          full,
          Paint()..filterQuality = FilterQuality.medium,
        );
      } else {
        paintPaper(
          canvas,
          full,
          page.paper,
          Color(page.lineColorValue),
          page.spacing,
        );
      }
    }

    // Highlighters under other ink.
    for (final s in page.strokes) {
      if (s.pen == PenType.highlighter) paintStroke(canvas, s);
    }
    for (final s in page.strokes) {
      if (s.pen == PenType.highlighter) continue;
      if (redSheet &&
          isHiddenColor(s.colorValue, hideColorValue) &&
          !revealedIds.contains(s.id)) {
        continue; // hidden by the red sheet
      }
      paintStroke(canvas, s);
      if (highlightedStrokeIds.contains(s.id)) {
        final b = s.bounds;
        canvas.drawRect(
          Rect.fromLTRB(b.left - 8, b.top - 8, b.right + 8, b.bottom + 8),
          Paint()
            ..color = const Color(0xFFFFB300).withValues(alpha: 0.35)
            ..style = PaintingStyle.fill,
        );
        paintStroke(canvas, s);
      }
      if (selectedStrokeIds.contains(s.id)) {
        final b = s.bounds;
        canvas.drawRect(
          Rect.fromLTRB(b.left - 6, b.top - 6, b.right + 6, b.bottom + 6),
          Paint()
            ..color = const Color(0xFF4C7DD9)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      }
    }
    if (liveStroke != null) paintStroke(canvas, liveStroke!);

    for (final t in page.texts) {
      if (redSheet &&
          isHiddenColor(t.colorValue, hideColorValue) &&
          !revealedIds.contains(t.id)) {
        continue;
      }
      final available = (size.width - t.x).clamp(40, double.infinity);
      final tp = TextPainter(
        text: TextSpan(text: displayText(t), style: textItemStyle(t)),
        textDirection: TextDirection.ltr,
        textAlign: textItemAlign(t),
      )..layout(maxWidth: textBoxWidth(t, available.toDouble()));
      tp.paint(canvas, Offset(t.x, t.y));
    }

    // Marker masks: covered in sheet mode until tapped, translucent
    // otherwise so they can be found and edited.
    for (final m in page.masks) {
      final rect = Rect.fromLTWH(m.x, m.y, m.width, m.height);
      if (redSheet && !revealedIds.contains(m.id)) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(6)),
          Paint()..color = Color(m.colorValue),
        );
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(6)),
          Paint()..color = Color(m.colorValue).withValues(alpha: 0.35),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(6)),
          Paint()
            ..color = Color(m.colorValue)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      }
    }

    if (lassoPolygon != null && lassoPolygon!.length > 1) {
      final path = Path()..moveTo(lassoPolygon!.first.x, lassoPolygon!.first.y);
      for (final p in lassoPolygon!.skip(1)) {
        path.lineTo(p.x, p.y);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0xFF4C7DD9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(PagePainter old) => true;
}

/// Live layer painted above the (cached) page surface while drawing:
/// only the in-progress stroke / lasso, in fast mode. Keeping this
/// separate means pointer moves never repaint the paper, PDF image,
/// committed strokes or texts — that full repaint was the pen lag.
class LiveInkPainter extends CustomPainter {
  LiveInkPainter({this.liveStroke, this.lassoPolygon});
  final Stroke? liveStroke;
  final List<InkPoint>? lassoPolygon;

  @override
  void paint(Canvas canvas, Size size) {
    if (liveStroke != null) paintStroke(canvas, liveStroke!, fast: true);
    if (lassoPolygon != null && lassoPolygon!.length > 1) {
      final path = Path()..moveTo(lassoPolygon!.first.x, lassoPolygon!.first.y);
      for (final p in lassoPolygon!.skip(1)) {
        path.lineTo(p.x, p.y);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0xFF4C7DD9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(LiveInkPainter old) => true;
}
