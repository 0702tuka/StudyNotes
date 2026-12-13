import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../ink/ink_engine.dart';
import '../models/models.dart';
import 'text_fonts.dart';

import 'dart:math' as math;

/// Renders every paper template inside [rect]. [lineWidth] is the ruling
/// thickness; [inset] keeps a blank margin around the ruling area.
/// Drawing is plain vector lines/text so it stays cheap on the cached
/// static layer and never affects live ink.
void paintPaper(
  Canvas canvas,
  Rect rect,
  PaperTemplate paper,
  Color lineColor,
  double spacing, {
  double lineWidth = 1,
  double inset = 0,
  ManuscriptSettings? manuscript,
}) {
  if (paper == PaperTemplate.blank) return;
  final r = inset > 0 ? rect.deflate(inset) : rect;
  if (r.width <= 4 || r.height <= 4) return;
  final paint = Paint()
    ..color = lineColor
    ..strokeWidth = lineWidth <= 0 ? 1 : lineWidth
    ..isAntiAlias = true;
  final s = spacing <= 0 ? 32.0 : spacing;
  final faint = lineColor.withValues(alpha: 0.45);
  final strong = Paint()
    ..color = lineColor
    ..strokeWidth = (lineWidth <= 0 ? 1 : lineWidth) * 1.7
    ..isAntiAlias = true;

  void hLine(double y, [double? x0, double? x1, Paint? p]) => canvas.drawLine(
    Offset(x0 ?? r.left, y),
    Offset(x1 ?? r.right, y),
    p ?? paint,
  );
  void vLine(double x, [double? y0, double? y1, Paint? p]) => canvas.drawLine(
    Offset(x, y0 ?? r.top),
    Offset(x, y1 ?? r.bottom),
    p ?? paint,
  );
  void label(String text, Offset at, {double size = 11, Color? color}) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: size,
          color: color ?? lineColor.withValues(alpha: 0.85),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, at);
  }

  void ruled({double from = 0}) {
    for (var y = r.top + s; y < r.bottom; y += s) {
      hLine(y, r.left + from);
    }
  }

  void gridLines(double step, {bool faintMinor = false}) {
    for (var y = r.top + step; y < r.bottom; y += step) {
      hLine(y);
    }
    for (var x = r.left + step; x < r.right; x += step) {
      vLine(x);
    }
  }

  /// Table with column fractions and row height; optional header labels.
  void table(
    List<double> colFractions,
    double rowH, {
    List<String>? headers,
    double top = 0,
  }) {
    final y0 = r.top + top;
    for (var y = y0; y <= r.bottom; y += rowH) {
      hLine(y, null, null, y == y0 ? strong : paint);
    }
    var x = r.left;
    vLine(x, y0, null, strong);
    for (final f in colFractions) {
      x += r.width * f;
      if (x < r.right - 1) vLine(x, y0);
    }
    vLine(r.right, y0, null, strong);
    if (headers != null) {
      var hx = r.left;
      for (var i = 0; i < headers.length && i < colFractions.length; i++) {
        label(headers[i], Offset(hx + 6, y0 + 4), size: 12);
        hx += r.width * colFractions[i];
      }
    }
  }

  void headerBand(String title, {double height = 44}) {
    hLine(r.top + height, null, null, strong);
    label(title, Offset(r.left + 8, r.top + 6), size: 13);
  }

  switch (paper) {
    case PaperTemplate.blank:
      break;
    case PaperTemplate.lined:
      ruled();
      paint.color = const Color(0xFFF0A8A8);
      vLine(r.left + 48);
    case PaperTemplate.verticalLines:
      for (var x = r.right - s; x > r.left; x -= s) {
        vLine(x);
      }
      paint.color = const Color(0xFFF0A8A8);
      hLine(r.top + 48);
    case PaperTemplate.grid:
      gridLines(s);
    case PaperTemplate.dots:
      paint.style = PaintingStyle.fill;
      for (var y = r.top + s; y < r.bottom; y += s) {
        for (var x = r.left + s; x < r.right; x += s) {
          canvas.drawCircle(Offset(x, y), 1.4, paint);
        }
      }
    case PaperTemplate.cornell:
      final cueX = r.left + r.width * 0.28;
      final summaryY = r.bottom - r.height * 0.18;
      vLine(cueX, null, summaryY, strong);
      hLine(summaryY, null, null, strong);
      for (var y = r.top + s; y < summaryY; y += s) {
        hLine(y, cueX);
      }
      label('キーワード', Offset(r.left + 6, r.top + 4), size: 11);
      label('まとめ', Offset(r.left + 6, summaryY + 4), size: 11);
    case PaperTemplate.splitLR:
      vLine(r.center.dx, null, null, strong);
      for (var y = r.top + s; y < r.bottom; y += s) {
        hLine(y);
      }
    case PaperTemplate.coordinate:
      final cx = r.center.dx, cy = r.center.dy;
      paint.color = faint;
      for (var x = cx; x < r.right; x += s) {
        vLine(x);
      }
      for (var x = cx - s; x > r.left; x -= s) {
        vLine(x);
      }
      for (var y = cy; y < r.bottom; y += s) {
        hLine(y);
      }
      for (var y = cy - s; y > r.top; y -= s) {
        hLine(y);
      }
      final axis = Paint()
        ..color = const Color(0xFF5A6B8A)
        ..strokeWidth = 1.8;
      vLine(cx, null, null, axis);
      hLine(cy, null, null, axis);
      label('x', Offset(r.right - 16, cy + 4));
      label('y', Offset(cx + 5, r.top + 4));
      label('O', Offset(cx - 14, cy + 4));
    case PaperTemplate.numberLine:
      // Several number lines with ticks, for 正負の数 practice.
      var y = r.top + s * 2;
      while (y < r.bottom - s) {
        hLine(y, r.left + 24, r.right - 24, strong);
        final step = (r.width - 48) / 20;
        for (var i = 0; i <= 20; i++) {
          final x = r.left + 24 + step * i;
          final major = i % 5 == 0;
          vLine(
            x,
            y - (major ? 9 : 5),
            y + (major ? 9 : 5),
            major ? strong : paint,
          );
          if (major) label('${i - 10}', Offset(x - 7, y + 12), size: 11);
        }
        y += s * 3.2;
      }
    case PaperTemplate.arithmetic:
      // 筆算: vertical digit columns with a carry row.
      final colW = s * 0.9;
      for (var y = r.top + s * 3.4; y < r.bottom; y += s * 3.4) {
        hLine(y, null, null, strong);
        paint.color = faint;
        hLine(y - s * 2.4);
        paint.color = lineColor;
      }
      paint.color = faint;
      for (var x = r.left + colW; x < r.right; x += colW) {
        vLine(x);
      }
    case PaperTemplate.calculation:
      // 計算用紙: faint grid + numbered problem blocks.
      paint.color = faint;
      gridLines(s * 0.8);
      paint.color = lineColor;
      final blockH = r.height / 4;
      for (var i = 1; i < 4; i++) {
        hLine(r.top + blockH * i, null, null, strong);
      }
      for (var i = 0; i < 4; i++) {
        label('(${i + 1})', Offset(r.left + 6, r.top + blockH * i + 5));
      }
    case PaperTemplate.geometryGrid:
      paint.color = faint;
      gridLines(s / 2);
      paint.color = lineColor;
      gridLines(s * 2.5);
    case PaperTemplate.triangleGrid:
      final h = s * 0.866;
      for (var y = r.top; y < r.bottom; y += h) {
        hLine(y);
      }
      // Diagonal families at ±60°.
      void diagonals(double slope) {
        for (var k = -r.height; k < r.width + r.height; k += s) {
          final x0 = r.left + k;
          canvas.drawLine(
            Offset(x0, r.top),
            Offset(x0 + slope * r.height / 1.732, r.bottom),
            paint,
          );
        }
      }

      canvas.save();
      canvas.clipRect(r);
      diagonals(1);
      diagonals(-1);
      canvas.restore();
    case PaperTemplate.polar:
      final c = r.center;
      final maxR = math.min(r.width, r.height) / 2 - 8;
      for (var rad = s; rad <= maxR; rad += s) {
        canvas.drawCircle(
          c,
          rad,
          Paint()
            ..color = lineColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = paint.strokeWidth,
        );
      }
      for (var deg = 0; deg < 360; deg += 15) {
        final a = deg * math.pi / 180;
        canvas.drawLine(
          c,
          c + Offset(math.cos(a) * maxR, math.sin(a) * maxR),
          paint,
        );
        if (deg % 45 == 0) {
          label(
            '$deg°',
            c +
                Offset(
                  math.cos(a) * (maxR + 2) - 10,
                  math.sin(a) * (maxR + 2) - 6,
                ),
            size: 10,
          );
        }
      }
    case PaperTemplate.manuscript:
      // 原稿用紙: exact cell grid (default 20x20=400), centered.
      final ms = manuscript ?? ManuscriptSettings();
      final geo = ManuscriptGeometry.fit(
        rect.width,
        rect.height,
        ms,
        inset: inset,
      );
      final ox = rect.left + geo.originX;
      final oy = rect.top + geo.originY;
      final cell = geo.cell;
      // Cell borders; the last column may be partial.
      for (var line = 0; line < geo.lines; line++) {
        final cells = ms.cellsInLine(line);
        if (cells == 0) continue;
        final x = ox + (geo.lines - 1 - line) * cell;
        vLine(x, oy, oy + cell * cells);
        vLine(x + cell, oy, oy + cell * cells);
        for (var i = 0; i <= cells; i++) {
          hLine(oy + cell * i, x, x + cell);
        }
      }
      // Strong outer border around the full grid.
      final border = Rect.fromLTWH(ox, oy, geo.gridWidth, geo.gridHeight);
      canvas.drawRect(border, strong..style = PaintingStyle.stroke);
      strong.style = PaintingStyle.fill;
    case PaperTemplate.kanjiPractice:
      // Big practice cells with cross guides + reading column.
      final cell = s * 2.2;
      table([0.22, 0.78], cell, headers: ['読み・意味', '練習']);
      paint.color = faint;
      for (var y = r.top + cell; y < r.bottom; y += cell) {
        for (var x = r.left + r.width * 0.22 + cell; x < r.right; x += cell) {
          vLine(x, y, math.min(y + cell, r.bottom));
        }
        hLine(y + cell / 2, r.left + r.width * 0.22);
      }
    case PaperTemplate.verticalWriting:
      // 縦書き: columns from the right.
      for (var x = r.right - s * 1.4; x > r.left; x -= s * 1.4) {
        vLine(x);
      }
      hLine(r.top + 56, null, null, strong);
      label('題名', Offset(r.right - 52, r.top + 8), size: 12);
    case PaperTemplate.composition:
      // 作文用紙: manuscript cells with title/name header.
      headerBand('題名　　　　　　　　　名前', height: 52);
      final cell = s * 0.95;
      for (var y = r.top + 52 + cell; y <= r.bottom; y += cell) {
        hLine(y);
      }
      for (var x = r.left + cell; x <= r.right; x += cell) {
        vLine(x, r.top + 52);
      }
    case PaperTemplate.classicalTranslation:
      table([0.5, 0.5], s * 2.2, headers: ['原文', '現代語訳']);
    case PaperTemplate.english:
      final unit = s / 2;
      var y = r.top + s;
      while (y + unit * 3 < r.bottom) {
        for (var i = 0; i < 4; i++) {
          paint.color = i == 1 || i == 2 ? lineColor : faint;
          hLine(y + unit * i);
        }
        y += unit * 5;
      }
    case PaperTemplate.flashcard:
      hLine(r.center.dy, null, null, strong);
      paint.color = faint;
      for (var y = r.top + s; y < r.bottom; y += s) {
        if ((y - r.center.dy).abs() > 2) hLine(y);
      }
      label('単語', Offset(r.left + 6, r.top + 4), size: 11);
      label('意味', Offset(r.left + 6, r.center.dy + 4), size: 11);
    case PaperTemplate.englishTranslation:
      table([0.55, 0.45], s * 2.0, headers: ['英文', '和訳']);
    case PaperTemplate.englishGrammar:
      headerBand('文法ポイント', height: 64);
      ruled(from: 0);
      vLine(r.left + r.width * 0.62, r.top + 64);
      label('例文', Offset(r.left + 8, r.top + 70), size: 11);
      label('メモ', Offset(r.left + r.width * 0.62 + 8, r.top + 70), size: 11);
    case PaperTemplate.experiment:
      headerBand('目的', height: 72);
      final mid = r.top + r.height * 0.42;
      hLine(mid, null, null, strong);
      label('方法・結果', Offset(r.left + 8, r.top + 78), size: 12);
      label('考察', Offset(r.left + 8, mid + 6), size: 12);
      paint.color = faint;
      for (var y = r.top + 72 + s; y < mid; y += s) {
        hLine(y);
      }
      for (var y = mid + s * 1.6; y < r.bottom; y += s) {
        hLine(y);
      }
    case PaperTemplate.observation:
      headerBand('観察対象　　　　　日付　　　　天気', height: 48);
      final splitY = r.top + r.height * 0.55;
      hLine(splitY, null, null, strong);
      label('スケッチ', Offset(r.left + 8, r.top + 54), size: 12);
      label('気づいたこと', Offset(r.left + 8, splitY + 6), size: 12);
      paint.color = faint;
      for (var y = splitY + s * 1.7; y < r.bottom; y += s) {
        hLine(y);
      }
    case PaperTemplate.graphPaper:
      paint.color = faint;
      gridLines(s / 2);
      paint.color = lineColor;
      gridLines(s * 2.5);
      final axis = Paint()
        ..color = const Color(0xFF5A6B8A)
        ..strokeWidth = 1.6;
      vLine(r.left + 44, null, null, axis);
      hLine(r.bottom - 44, null, null, axis);
      label('x', Offset(r.right - 16, r.bottom - 38));
      label('y', Offset(r.left + 50, r.top + 4));
    case PaperTemplate.chemistry:
      headerBand('化学反応式', height: 76);
      table([0.34, 0.33, 0.33], s * 1.8, headers: ['物質', '係数', 'メモ'], top: 76);
    case PaperTemplate.worldMap:
      _paintWorldMap(canvas, r, paint, label);
    case PaperTemplate.japanMap:
      _paintJapanMap(canvas, r, paint, label);
    case PaperTemplate.climograph:
      // 雨温図: 12 months, temperature line area + precipitation bars area.
      final left = r.left + 52, right = r.right - 52;
      final top = r.top + 56, bottom = r.bottom - 64;
      final axis = Paint()
        ..color = const Color(0xFF5A6B8A)
        ..strokeWidth = 1.6;
      vLine(left, top, bottom, axis);
      vLine(right, top, bottom, axis);
      hLine(bottom, left, right, axis);
      paint.color = faint;
      for (var i = 1; i < 6; i++) {
        hLine(top + (bottom - top) * i / 6, left, right);
      }
      paint.color = lineColor;
      final mw = (right - left) / 12;
      for (var m = 0; m < 12; m++) {
        final x = left + mw * m;
        vLine(x, top, bottom);
        label('${m + 1}月', Offset(x + mw / 2 - 11, bottom + 8), size: 11);
      }
      label('気温℃', Offset(r.left + 2, top - 22), size: 12);
      label('降水量mm', Offset(right - 6, top - 22), size: 12);
      label('地点：', Offset(left, r.top + 8), size: 13);
    case PaperTemplate.statistics:
      table([0.4, 0.2, 0.2, 0.2], s * 1.5, headers: ['項目', '数値', '割合', 'メモ']);
    case PaperTemplate.timeline:
      final x = r.left + 110;
      vLine(x, null, null, strong);
      for (var y = r.top + s * 1.6; y < r.bottom; y += s * 1.6) {
        hLine(y, x);
        canvas.drawCircle(
          Offset(x, y),
          4,
          Paint()
            ..color = lineColor
            ..style = PaintingStyle.fill,
        );
        label('年', Offset(x - 30, y - 8), size: 11);
      }
      label('年代', Offset(r.left + 8, r.top + 4), size: 12);
      label('出来事', Offset(x + 10, r.top + 4), size: 12);
    case PaperTemplate.compareTimeline:
      final mid = r.center.dx;
      vLine(mid, null, null, strong);
      for (var y = r.top + s * 1.6; y < r.bottom; y += s * 1.6) {
        hLine(y);
        canvas.drawCircle(
          Offset(mid, y),
          4,
          Paint()
            ..color = lineColor
            ..style = PaintingStyle.fill,
        );
      }
      label('日本', Offset(r.left + 8, r.top + 4), size: 12);
      label('年代', Offset(mid - 16, r.top + 4), size: 12);
      label('世界', Offset(mid + 24, r.top + 4), size: 12);
    case PaperTemplate.historyOrganize:
      table([0.22, 0.39, 0.39], s * 2.0, headers: ['年代', '出来事', '影響・ポイント']);
    case PaperTemplate.staff:
      var y = r.top + s;
      while (y + s * 0.9 < r.bottom) {
        for (var i = 0; i < 5; i++) {
          hLine(y + i * s * 0.22);
        }
        y += s * 1.9;
      }
    case PaperTemplate.grandStaff:
      var y = r.top + s;
      while (y + s * 2.2 < r.bottom) {
        for (var i = 0; i < 5; i++) {
          hLine(y + i * s * 0.22);
          hLine(y + s * 1.35 + i * s * 0.22);
        }
        vLine(r.left + 2, y, y + s * 1.35 + s * 0.88, strong);
        label('𝄞', Offset(r.left + 6, y - 4), size: s * 0.8);
        label('𝄢', Offset(r.left + 6, y + s * 1.3), size: s * 0.8);
        y += s * 3.4;
      }
    case PaperTemplate.tabStaff:
      var y = r.top + s;
      while (y + s * 1.6 < r.bottom) {
        for (var i = 0; i < 6; i++) {
          hLine(y + i * s * 0.3);
        }
        label('TAB', Offset(r.left + 4, y + s * 0.45), size: 12);
        y += s * 2.6;
      }
    case PaperTemplate.chordSheet:
      headerBand('曲名　　　　　　　　　キー', height: 52);
      var y = r.top + 52 + s * 1.8;
      while (y < r.bottom) {
        hLine(y);
        paint.color = faint;
        for (var x = r.left + r.width / 4; x < r.right; x += r.width / 4) {
          vLine(x, y - s * 1.8, y);
        }
        paint.color = lineColor;
        y += s * 1.8;
      }
    case PaperTemplate.sketch:
      paint.color = faint;
      // Light border + thirds guides only.
      canvas.drawRect(r.deflate(10), paint);
      vLine(r.left + r.width / 3, r.top + 10, r.bottom - 10);
      vLine(r.left + r.width * 2 / 3, r.top + 10, r.bottom - 10);
      hLine(r.top + r.height / 3, r.left + 10, r.right - 10);
      hLine(r.top + r.height * 2 / 3, r.left + 10, r.right - 10);
    case PaperTemplate.drafting:
      paint.color = faint;
      gridLines(s / 2);
      paint.color = lineColor;
      canvas.drawRect(r.deflate(14), strong);
      // Title block bottom-right.
      final tb = Rect.fromLTWH(
        r.right - r.width * 0.42,
        r.bottom - 64,
        r.width * 0.42 - 14,
        50,
      );
      canvas.drawRect(tb, paint);
      hLine(tb.center.dy, tb.left, tb.right);
      vLine(tb.left + tb.width * 0.55, tb.top, tb.bottom);
      label('図面名', Offset(tb.left + 6, tb.top + 4), size: 11);
      label('尺度', Offset(tb.left + 6, tb.center.dy + 4), size: 11);
      label('名前', Offset(tb.left + tb.width * 0.55 + 6, tb.top + 4), size: 11);
    case PaperTemplate.perspective:
      final horizon = r.top + r.height * 0.42;
      hLine(horizon, null, null, strong);
      final vp = Offset(r.center.dx, horizon);
      canvas.drawCircle(
        vp,
        4,
        Paint()
          ..color = lineColor
          ..style = PaintingStyle.fill,
      );
      label('消失点', Offset(vp.dx + 8, horizon - 18), size: 11);
      paint.color = faint;
      for (var i = -6; i <= 6; i++) {
        canvas.drawLine(
          vp,
          Offset(r.center.dx + i * r.width / 5, r.bottom),
          paint,
        );
        canvas.drawLine(
          vp,
          Offset(r.center.dx + i * r.width / 5, r.top),
          paint,
        );
      }
      for (var i = 1; i < 7; i++) {
        final t = i / 7;
        hLine(horizon + (r.bottom - horizon) * t * t);
      }
    case PaperTemplate.isometric:
      canvas.save();
      canvas.clipRect(r);
      final step = s * 0.9;
      for (var x = r.left; x < r.right; x += step) {
        vLine(x);
      }
      void diag(double slope) {
        for (var k = -r.height * 2; k < r.width + r.height * 2; k += step) {
          canvas.drawLine(
            Offset(r.left + k, r.top),
            Offset(r.left + k + slope * r.height * 0.577, r.bottom),
            paint,
          );
        }
      }

      diag(1);
      diag(-1);
      canvas.restore();
    case PaperTemplate.timetable:
      table(
        [0.16, 0.14, 0.14, 0.14, 0.14, 0.14, 0.14],
        s * 1.7,
        headers: ['時限', '月', '火', '水', '木', '金', '土'],
      );
    case PaperTemplate.planner:
      final rowH = s * 1.4;
      for (var y = r.top + rowH; y < r.bottom; y += rowH) {
        hLine(y);
      }
      vLine(r.left + 90);
      vLine(r.right - 70);
      label('日付', Offset(r.left + 8, r.top + 5), size: 12);
      label('やること', Offset(r.left + 100, r.top + 5), size: 12);
      label('✓', Offset(r.right - 52, r.top + 5), size: 13);
    case PaperTemplate.testRange:
      headerBand('テスト名　　　　　　日付', height: 52);
      table([0.24, 0.5, 0.26], s * 1.7, headers: ['教科', '範囲', '対策'], top: 52);
    case PaperTemplate.mistakeNote:
      table([0.34, 0.33, 0.33], s * 2.4, headers: ['間違えた問題', '正しい解き方', 'ポイント']);
    case PaperTemplate.checklist:
      var y = r.top + s * 1.5;
      while (y < r.bottom) {
        canvas.drawRect(
          Rect.fromLTWH(r.left + 14, y - s * 0.55, s * 0.7, s * 0.7),
          paint,
        );
        hLine(y, r.left + 14 + s);
        y += s * 1.5;
      }
  }
}

/// Simplified practice world outline (not survey data): rough continent
/// blobs students can trace/label.
void _paintWorldMap(
  Canvas canvas,
  Rect r,
  Paint paint,
  void Function(String, Offset, {double size, Color? color}) label,
) {
  final outline = Paint()
    ..color = paint.color
    ..style = PaintingStyle.stroke
    ..strokeWidth = paint.strokeWidth * 1.6
    ..isAntiAlias = true;
  Offset pt(double fx, double fy) =>
      Offset(r.left + r.width * fx, r.top + r.height * fy);
  void poly(List<(double, double)> pts) {
    final path = Path()
      ..moveTo(
        pt(pts.first.$1, pts.first.$2).dx,
        pt(pts.first.$1, pts.first.$2).dy,
      );
    for (final p in pts.skip(1)) {
      path.lineTo(pt(p.$1, p.$2).dx, pt(p.$1, p.$2).dy);
    }
    path.close();
    canvas.drawPath(path, outline);
  }

  // Equator + prime meridian guides.
  paint.color = paint.color.withValues(alpha: 0.4);
  canvas.drawLine(pt(0, 0.52), pt(1, 0.52), paint);
  canvas.drawLine(pt(0.5, 0), pt(0.5, 1), paint);
  label('赤道', pt(0.02, 0.53), size: 11);
  // North America
  poly([
    (0.04, 0.30),
    (0.10, 0.16),
    (0.20, 0.10),
    (0.30, 0.14),
    (0.33, 0.24),
    (0.28, 0.34),
    (0.22, 0.40),
    (0.16, 0.44),
    (0.12, 0.38),
    (0.06, 0.36),
  ]);
  // South America
  poly([
    (0.20, 0.50),
    (0.28, 0.48),
    (0.32, 0.56),
    (0.29, 0.70),
    (0.25, 0.84),
    (0.22, 0.72),
    (0.19, 0.58),
  ]);
  // Africa
  poly([
    (0.46, 0.36),
    (0.56, 0.34),
    (0.60, 0.44),
    (0.57, 0.62),
    (0.52, 0.74),
    (0.48, 0.60),
    (0.45, 0.46),
  ]);
  // Europe
  poly([
    (0.45, 0.28),
    (0.50, 0.16),
    (0.57, 0.14),
    (0.58, 0.24),
    (0.52, 0.30),
    (0.47, 0.32),
  ]);
  // Asia
  poly([
    (0.57, 0.14),
    (0.72, 0.08),
    (0.86, 0.12),
    (0.90, 0.24),
    (0.82, 0.34),
    (0.76, 0.30),
    (0.74, 0.44),
    (0.69, 0.36),
    (0.64, 0.46),
    (0.60, 0.34),
    (0.57, 0.24),
  ]);
  // Southeast Asia islands
  poly([(0.74, 0.52), (0.82, 0.50), (0.84, 0.56), (0.76, 0.58)]);
  // Australia
  poly([(0.80, 0.66), (0.90, 0.64), (0.92, 0.74), (0.84, 0.78), (0.79, 0.72)]);
  label('世界白地図（練習用・簡略図）', pt(0.02, 0.02), size: 12);
}

/// Simplified practice Japan outline: island chain polygons.
void _paintJapanMap(
  Canvas canvas,
  Rect r,
  Paint paint,
  void Function(String, Offset, {double size, Color? color}) label,
) {
  final outline = Paint()
    ..color = paint.color
    ..style = PaintingStyle.stroke
    ..strokeWidth = paint.strokeWidth * 1.6
    ..isAntiAlias = true;
  Offset pt(double fx, double fy) =>
      Offset(r.left + r.width * fx, r.top + r.height * fy);
  void poly(List<(double, double)> pts) {
    final path = Path()
      ..moveTo(
        pt(pts.first.$1, pts.first.$2).dx,
        pt(pts.first.$1, pts.first.$2).dy,
      );
    for (final p in pts.skip(1)) {
      path.lineTo(pt(p.$1, p.$2).dx, pt(p.$1, p.$2).dy);
    }
    path.close();
    canvas.drawPath(path, outline);
  }

  // Hokkaido
  poly([
    (0.62, 0.06),
    (0.78, 0.04),
    (0.86, 0.12),
    (0.80, 0.22),
    (0.68, 0.22),
    (0.60, 0.14),
  ]);
  // Honshu (arc)
  poly([
    (0.66, 0.24),
    (0.72, 0.30),
    (0.70, 0.40),
    (0.62, 0.48),
    (0.54, 0.54),
    (0.46, 0.56),
    (0.40, 0.52),
    (0.44, 0.46),
    (0.52, 0.44),
    (0.58, 0.36),
    (0.60, 0.28),
  ]);
  // Shikoku
  poly([(0.38, 0.58), (0.46, 0.57), (0.47, 0.62), (0.39, 0.63)]);
  // Kyushu
  poly([(0.30, 0.60), (0.37, 0.60), (0.36, 0.72), (0.29, 0.70)]);
  // Okinawa dots
  for (var i = 0; i < 4; i++) {
    canvas.drawCircle(pt(0.24 - i * 0.035, 0.78 + i * 0.035), 4, outline);
  }
  label('北海道', pt(0.68, 0.12), size: 12);
  label('本州', pt(0.55, 0.42), size: 12);
  label('四国', pt(0.39, 0.64), size: 11);
  label('九州', pt(0.28, 0.72), size: 11);
  label('日本白地図（練習用・簡略図）', pt(0.02, 0.02), size: 12);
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
    this.visibleRect,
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

  /// When set (infinite canvas), only objects intersecting this rect
  /// (in page coordinates, inflated) are painted — spatial culling so
  /// a huge canvas stays fast. Null paints everything.
  final Rect? visibleRect;

  bool _visible(Rect r) =>
      visibleRect == null || r.overlaps(visibleRect!.inflate(80));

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
          lineWidth: page.lineWidth,
        );
      }
      if (page.marginLeft > 0) {
        paintPaper(
          canvas,
          Rect.fromLTWH(0, 0, page.marginLeft, size.height),
          page.marginPaper,
          Color(page.lineColorValue),
          page.spacing,
          lineWidth: page.lineWidth,
        );
      }
      if (page.marginTop > 0) {
        paintPaper(
          canvas,
          Rect.fromLTWH(pdfRect.left, 0, pdfRect.width, page.marginTop),
          page.marginPaper,
          Color(page.lineColorValue),
          page.spacing,
          lineWidth: page.lineWidth,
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
          lineWidth: page.lineWidth,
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
          lineWidth: page.lineWidth,
          inset: page.paperInset,
          manuscript: page.isManuscript ? page.manuscript : null,
        );
      }
    }

    if (page.isManuscript && page.manuscriptText.isNotEmpty) {
      paintManuscriptText(canvas, size, page);
    }

    // Highlighters under other ink.
    for (final s in page.strokes) {
      if (s.pen == PenType.highlighter &&
          _visible(
            Rect.fromLTRB(
              s.bounds.left,
              s.bounds.top,
              s.bounds.right,
              s.bounds.bottom,
            ),
          )) {
        paintStroke(canvas, s);
      }
    }
    for (final s in page.strokes) {
      if (s.pen == PenType.highlighter) continue;
      if (!_visible(
        Rect.fromLTRB(
          s.bounds.left,
          s.bounds.top,
          s.bounds.right,
          s.bounds.bottom,
        ),
      ))
        continue;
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
      if (!_visible(Rect.fromLTWH(t.x, t.y, 400, 200))) continue;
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
      if (!_visible(rect)) continue;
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

/// Draw the manuscript composition text for [page]'s sheet: vertical
/// writing, one character per cell, punctuation in the cell corner,
/// long-vowel/dash glyphs rotated, half-width pairs side by side
/// (縦中横). Handwriting ink is painted above this by PagePainter.
void paintManuscriptText(Canvas canvas, Size size, NotePage page) {
  final settings = page.manuscript;
  final layout = layoutManuscript(page.manuscriptText, settings);
  final sheet = page.manuscriptPageIndex;
  if (sheet < 0 || sheet >= layout.pages.length) return;
  final geo = ManuscriptGeometry.fit(
    size.width,
    size.height,
    settings,
    inset: page.paperInset,
  );
  final cell = geo.cell;
  final baseSize = cell * 0.82;
  for (final p in layout.pages[sheet]) {
    if (p.text.isEmpty) continue;
    final (x, y, _) = geo.cellRect(p.line, p.index);
    final runes = p.text.runes.toList();
    // Kinsoku-pushed cell: main char + trailing punctuation.
    if (runes.length > 1 &&
        manuscriptCornerGlyphs.contains(String.fromCharCode(runes.last)) &&
        !(runes.length == 2 && runes.every((r) => r < 0x80))) {
      _paintGlyph(
        canvas,
        String.fromCharCode(runes.first),
        x,
        y,
        cell,
        baseSize,
      );
      _paintGlyph(
        canvas,
        String.fromCharCode(runes.last),
        x,
        y,
        cell,
        baseSize * 0.9,
        corner: true,
      );
      continue;
    }
    _paintGlyph(canvas, p.text, x, y, cell, baseSize);
  }
}

void _paintGlyph(
  Canvas canvas,
  String text,
  double x,
  double y,
  double cell,
  double fontSize, {
  bool corner = false,
}) {
  final isPair = text.runes.length == 2 && text.runes.every((r) => r < 0x80);
  final tp = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontSize: isPair ? fontSize * 0.72 : fontSize,
        color: const Color(0xFF1A1A2E),
        height: 1,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  if (corner || manuscriptCornerGlyphs.contains(text)) {
    // 句読点はマスの右上に置く (vertical-writing convention).
    tp.paint(
      canvas,
      Offset(x + cell - tp.width - cell * 0.04, y + cell * 0.02),
    );
    return;
  }
  if (manuscriptRotatedGlyphs.contains(text)) {
    canvas.save();
    canvas.translate(x + cell / 2, y + cell / 2);
    canvas.rotate(1.5707963267948966);
    tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
    canvas.restore();
    return;
  }
  tp.paint(
    canvas,
    Offset(x + (cell - tp.width) / 2, y + (cell - tp.height) / 2),
  );
}
