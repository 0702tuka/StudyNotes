import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:studynote/ink/viewport_transform.dart';
import 'package:studynote/models/models.dart';

void main() {
  group('viewport transform (hover circle alignment)', () {
    test('screen->canvas->screen round-trips at any zoom/pan', () {
      for (final scale in [0.15, 0.5, 1.0, 2.7, 8.0]) {
        for (final offset in [
          Offset.zero,
          const Offset(120, -40),
          const Offset(-300, 250),
        ]) {
          const pointer = Offset(431, 287);
          final canvas = screenToCanvas(pointer, offset, scale);
          // The painted line point maps back exactly onto the pointer,
          // which is where the hover circle center is placed.
          final back = canvasToScreen(canvas, offset, scale);
          expect(back.dx, closeTo(pointer.dx, 1e-9));
          expect(back.dy, closeTo(pointer.dy, 1e-9));
        }
      }
    });

    test('pen circle diameter equals painted width times scale', () {
      // Ball pen: no pressure effect, multiplier 1.
      expect(
        penCircleDiameter(
          pen: PenType.ball,
          width: 2.5,
          pressure: 0.5,
          scale: 2,
        ),
        5.0,
      );
      // Highlighter paints 4.6x wider, so the circle must too.
      expect(
        penCircleDiameter(
          pen: PenType.highlighter,
          width: 2.5,
          pressure: 0.5,
          scale: 1,
        ),
        11.5,
      );
      // Fountain pen width follows pressure (mouse reports pressure 1).
      final light = penCircleDiameter(
        pen: PenType.fountain,
        width: 4,
        pressure: 0,
        scale: 1,
      );
      final firm = penCircleDiameter(
        pen: PenType.fountain,
        width: 4,
        pressure: 1,
        scale: 1,
      );
      expect(firm, greaterThan(light));
      expect(firm, closeTo(4 * 1.77, 1e-9));
    });

    test('eraser circle is twice the screen-pixel radius', () {
      expect(eraserCircleDiameter(18), 36);
    });
  });

  group('Recording minutes', () {
    test('minutes round-trips through JSON', () {
      final r = Recording(
        title: '数学 12/14 0:53',
        path: '/tmp/rec.m4a',
        createdAt: DateTime(2026, 12, 14, 0, 53),
        seconds: 60,
        transcript: '本文',
        minutes: '# 議事録\n## 要点\n- a',
      );
      final back = Recording.fromJson(r.toJson());
      expect(back.minutes, r.minutes);
      expect(back.transcript, '本文');
    });

    test('old JSON without minutes defaults to empty', () {
      final back = Recording.fromJson({
        'title': '録音',
        'path': '/tmp/rec.m4a',
        'createdAt': '2026-12-13T00:00:00.000',
        'seconds': 10,
        'transcript': 'x',
      });
      expect(back.minutes, '');
    });
  });
}
