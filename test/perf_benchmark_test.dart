import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studynote/models/models.dart';
import 'package:studynote/ui/paper_painter.dart';

/// Performance benchmark for the note editor surface. Prints timings;
/// assertions only guard against pathological regressions.
NotePage bigPage(int strokeCount) {
  final rnd = math.Random(42);
  final strokes = <Stroke>[];
  for (var i = 0; i < strokeCount; i++) {
    final x = rnd.nextDouble() * 650;
    final y = rnd.nextDouble() * 950;
    strokes.add(
      Stroke(
        pen: i % 7 == 0
            ? PenType.highlighter
            : i % 3 == 0
            ? PenType.fountain
            : PenType.ball,
        colorValue: 0xFF223344,
        width: 2.5,
        points: [
          for (var j = 0; j < 40; j++)
            InkPoint(
              x + j * 1.5,
              y + math.sin(j / 4) * 6,
              pressure: 0.3 + rnd.nextDouble() * 0.7,
              t: j * 8,
            ),
        ],
      ),
    );
  }
  return NotePage(
    width: 720,
    height: 1018,
    paper: PaperTemplate.grid,
    strokes: strokes,
    texts: [
      for (var i = 0; i < 50; i++)
        TextItem(text: 'テキスト$i テスト文章です', x: 40, y: 20.0 + i * 18),
    ],
  );
}

double benchMs(String label, int runs, void Function() body) {
  body(); // warm up
  final sw = Stopwatch()..start();
  for (var i = 0; i < runs; i++) {
    body();
  }
  sw.stop();
  final per = sw.elapsedMicroseconds / runs / 1000;
  // ignore: avoid_print
  print('[bench] $label: ${per.toStringAsFixed(2)} ms/run ($runs runs)');
  return per;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('editor surface benchmark (5000 strokes)', () {
    final page = bigPage(5000);
    const size = Size(720, 1018);

    final paintMs = benchMs('PagePainter.paint 5000 strokes', 10, () {
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec);
      PagePainter(page: page).paint(canvas, size);
      rec.endRecording().dispose();
    });

    final culledMs = benchMs('PagePainter.paint culled viewport', 10, () {
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec);
      PagePainter(
        page: page,
        visibleRect: const Rect.fromLTWH(0, 0, 360, 500),
      ).paint(canvas, size);
      rec.endRecording().dispose();
    });

    final boundsMs = benchMs('bounds x5000', 20, () {
      var sum = 0.0;
      for (final s in page.strokes) {
        sum += s.bounds.left;
      }
      if (sum == 12345) throw StateError('unreachable');
    });

    final lib = Library(
      notes: [
        Note(title: 'big', pages: [for (var i = 0; i < 20; i++) bigPage(1000)]),
      ],
    );
    final jsonMs = benchMs('library jsonEncode 20 pages x1000', 5, () {
      jsonEncode(lib.toJson());
    });

    expect(paintMs, lessThan(500));
    expect(culledMs, lessThan(paintMs * 1.2));
    expect(boundsMs, lessThan(50));
    expect(jsonMs, lessThan(5000));
  }, timeout: const Timeout(Duration(minutes: 3)));
}
