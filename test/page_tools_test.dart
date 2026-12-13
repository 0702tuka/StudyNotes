import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studynote/models/models.dart';
import 'package:studynote/models/page_ops.dart';
import 'package:studynote/ui/paper_painter.dart';

Stroke strokeAt(double x, double y, {PenType pen = PenType.ball, int color = 0xFF000000, bool shape = false, String? layerId, bool locked = false}) =>
    Stroke(
      pen: pen,
      colorValue: color,
      width: 2.5,
      shape: shape,
      layerId: layerId,
      locked: locked,
      points: [InkPoint(x, y), InkPoint(x + 40, y)],
    );

void main() {
  test('new paper templates exist and paint without error', () async {
    const expected = [
      'splitTB', 'comparisonTable', 'qaSheet', 'problemAnswerExplain',
      'logGrid', 'semiLogGrid', 'proofSheet', 'probabilityTree',
      'solidGrid', 'essaySheet', 'kanbunSheet', 'compositionStructure',
      'bookReport', 'irregularVerbs', 'englishComposition',
      'englishReading', 'dictationSheet', 'experimentReport',
      'microscopeSheet', 'circuitGrid', 'prefectureMap', 'regionMap',
      'historyPersonCompare', 'materialReading', 'rhythmSheet',
      'pianoKeyboard', 'guitarFretboard', 'dessinSheet', 'croquisSheet',
      'storyboard',
    ];
    for (final name in expected) {
      expect(
        PaperTemplate.values.any((e) => e.name == name),
        isTrue,
        reason: name,
      );
    }
    for (final paper in PaperTemplate.values) {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      paintPaper(
        canvas,
        const Rect.fromLTWH(0, 0, 720, 1018),
        paper,
        const Color(0xFFB9C8E8),
        32,
      );
      recorder.endRecording();
    }
  });

  test('layers, partials, design, attempts survive JSON round-trip', () {
    final page = NotePage(
      strokes: [strokeAt(10, 10, layerId: 'answer')],
      partialTemplates: [
        PartialTemplate(x: 10, y: 20, width: 200, height: 150, fixed: true),
      ],
      customDesign: CustomPaperDesign(
        name: '自作',
        pattern: 'grid',
        overlayPattern: 'lined',
        heading: '見出し',
        tableRows: 3,
        tableCols: 2,
        fields: [PaperField(label: '名前')],
      ),
      answerAttempts: [
        AnswerAttempt(label: '1回目の解答', strokes: [strokeAt(5, 5)]),
      ],
      expansionZones: [ExpansionZone(x: 0, y: 0, width: 300, height: 400)],
    );
    page.layers.add(PageLayer(name: 'メモ', opacity: 0.5));
    final restored = NotePage.fromJson(
      Map<String, dynamic>.from(jsonDecode(jsonEncode(page.toJson())) as Map),
    );
    expect(restored.layers.length, page.layers.length);
    expect(restored.layers.last.name, 'メモ');
    expect(restored.partialTemplates.single.fixed, isTrue);
    expect(restored.customDesign!.heading, '見出し');
    expect(restored.customDesign!.fields.single.label, '名前');
    expect(restored.answerAttempts.single.label, '1回目の解答');
    expect(restored.expansionZones.single.width, 300);
    expect(restored.strokes.single.layerId, 'answer');
  });

  test('legacy page JSON gets default layers', () {
    final page = NotePage.fromJson({'w': 720, 'h': 1018});
    expect(page.layers.map((l) => l.kind), contains('answer'));
    expect(page.partialTemplates, isEmpty);
  });

  test('smart margin insert/remove moves objects, never deletes', () {
    final page = NotePage(
      strokes: [strokeAt(100, 100), strokeAt(100, 600)],
      texts: [TextItem(x: 50, y: 700, text: 'a')],
    );
    insertSpace(page, direction: 'row', amount: 200, at: 400);
    expect(page.height, 1218);
    expect(page.strokes[0].bounds.top, 100);
    expect(page.strokes[1].bounds.top, 800);
    expect(page.texts.single.y, 900);
    removeSpace(page, axis: 'y', at: 400, amount: 200);
    expect(page.height, 1018);
    expect(page.strokes[1].bounds.top, 600);
    insertSpace(page, direction: 'left', amount: 100);
    expect(page.width, 820);
    expect(page.strokes[0].bounds.left, 200);
  });

  test('PDF smart margin grows margin only', () {
    final page = NotePage(
      pdfPath: '/tmp/x.pdf',
      pdfWidth: 595,
      pdfHeight: 842,
      marginRight: 200,
      strokes: [strokeAt(700, 100)],
    );
    insertSpace(page, direction: 'right', amount: 150);
    expect(page.marginRight, 350);
    expect(page.strokes.single.bounds.left, 700);
    insertSpace(page, direction: 'row', amount: 100, at: 50);
    expect(page.strokes.single.bounds.top, 200);
  });

  test('partial expansion shifts only the region span', () {
    final page = NotePage(
      strokes: [strokeAt(500, 100), strokeAt(500, 900), strokeAt(100, 100)],
    );
    expandZone(page, x: 0, y: 0, width: 360, height: 509, dx: 200);
    expect(page.width, 920);
    expect(page.strokes[0].bounds.left, 700);
    expect(page.strokes[1].bounds.left, 500); // below the zone: unmoved
    expect(page.strokes[2].bounds.left, 100);
    expect(page.expansionZones, hasLength(1));
  });

  test('smart eraser filter respects mode, lock and layer lock', () {
    final page = NotePage();
    final hl = strokeAt(0, 0, pen: PenType.highlighter);
    final red = strokeAt(0, 0, color: 0xFFE05252);
    final shape = strokeAt(0, 0, shape: true);
    final locked = strokeAt(0, 0, locked: true);
    expect(
      const EraserFilter(mode: 'highlighter').allowsStroke(page, hl),
      isTrue,
    );
    expect(
      const EraserFilter(mode: 'highlighter').allowsStroke(page, red),
      isFalse,
    );
    expect(
      const EraserFilter(mode: 'color', colorValue: 0xFFE05252)
          .allowsStroke(page, red),
      isTrue,
    );
    expect(const EraserFilter(mode: 'shape').allowsStroke(page, shape), isTrue);
    expect(
      const EraserFilter(mode: 'handwriting').allowsStroke(page, shape),
      isFalse,
    );
    expect(const EraserFilter().allowsStroke(page, locked), isFalse);
    page.layerByKind('answer')!.locked = true;
    final ans = strokeAt(0, 0, layerId: 'answer');
    expect(const EraserFilter().allowsStroke(page, ans), isFalse);
    expect(
      const EraserFilter(mode: 'layer', layerId: 'answer')
          .allowsStroke(page, strokeAt(0, 0)),
      isFalse,
    );
  });

  test('custom design paints and exports via JSON', () {
    final design = CustomPaperDesign(
      pattern: 'dots',
      overlayPattern: 'lined',
      heading: 'テスト',
      tableRows: 2,
      tableCols: 3,
      fields: [PaperField(label: '名前')],
    );
    final recorder = ui.PictureRecorder();
    paintCustomDesign(
      Canvas(recorder),
      const Rect.fromLTWH(0, 0, 720, 1018),
      design,
    );
    recorder.endRecording();
    final restored = CustomPaperDesign.fromJson(
      Map<String, dynamic>.from(jsonDecode(jsonEncode(design.toJson())) as Map),
    );
    expect(restored.pattern, 'dots');
    expect(restored.tableCols, 3);
  });
}
