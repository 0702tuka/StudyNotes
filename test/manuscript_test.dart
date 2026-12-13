@Timeout(Duration(minutes: 3))
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studynote/manuscript/manuscript.dart';
import 'package:studynote/models/models.dart';
import 'package:studynote/services/library_provider.dart';
import 'package:studynote/services/storage.dart';
import 'package:studynote/ui/editor_screen.dart';

void main() {
  manuscriptWidgetTests();
  group('ManuscriptSettings', () {
    test('standard sheet is 20x20=400', () {
      final s = ManuscriptSettings();
      expect(s.cellsPerLine, 20);
      expect(s.totalCells, 400);
      expect(s.lines, 20);
      expect(s.cellsInLine(19), 20);
    });

    test('lines derived, last line may be partial', () {
      final s = ManuscriptSettings(cellsPerLine: 20, totalCells: 450);
      expect(s.lines, 23);
      expect(s.cellsInLine(22), 10);
      expect(s.cellsInLine(23), 0);
      final s2 = ManuscriptSettings(cellsPerLine: 10, totalCells: 200);
      expect(s2.lines, 20);
    });

    test('json round trip and defaults', () {
      final s = ManuscriptSettings(
        cellsPerLine: 15,
        totalCells: 300,
        inputMode: 'hand',
      );
      final back = ManuscriptSettings.fromJson(s.toJson());
      expect(back, s);
      expect(ManuscriptSettings.fromJson({}).totalCells, 400);
    });
  });

  group('layoutManuscript', () {
    test('paragraph head indents one cell, dialogue does not', () {
      final layout = layoutManuscript('あいう\n「こんにちは」', ManuscriptSettings());
      final first = layout.pages.first;
      expect(first[0].isIndent, isTrue);
      expect(first[1].text, 'あ');
      expect(first[1].line, 0);
      expect(first[1].index, 1);
      // Second paragraph starts at column 1 with 「 at the head.
      final dialogue = first.firstWhere((p) => p.text == '「');
      expect(dialogue.line, 1);
      expect(dialogue.index, 0);
    });

    test('kinsoku: punctuation never starts a line', () {
      // 19 chars + indent = full 20-cell column; 。 must be pushed
      // into the last cell instead of heading the next column.
      final text = '${'あ' * 19}。い';
      final layout = layoutManuscript(text, ManuscriptSettings());
      final placements = layout.pages.first;
      expect(
        placements.any((p) => p.index == 0 && p.line > 0 && p.text == '。'),
        isFalse,
      );
      expect(placements.any((p) => p.text == 'あ。'), isTrue);
      final i = placements.firstWhere((p) => p.text == 'い');
      expect(i.line, 1);
      expect(i.index, 0);
    });

    test('kinsoku: small kana and closing bracket pushed in', () {
      final text = '${'あ' * 18}きゃ」う';
      final layout = layoutManuscript(text, ManuscriptSettings());
      final placements = layout.pages.first;
      // indent + 18 = 19 cells, き at index19, ゃ pushed into き's cell,
      // 」 also pushed, う heads next column.
      expect(placements.any((p) => p.text.startsWith('きゃ')), isTrue);
      final u = placements.firstWhere((p) => p.text == 'う');
      expect(u.line, 1);
      expect(u.index, 0);
    });

    test('kinsoku: opening bracket never ends a line', () {
      // indent + 18 chars = 19 cells; 「 would land on the last cell.
      final text = '${'あ' * 18}「い」';
      final layout = layoutManuscript(text, ManuscriptSettings());
      final bracket = layout.pages.first.firstWhere((p) => p.text == '「');
      expect(bracket.line, 1);
      expect(bracket.index, 0);
    });

    test('half-width alphanumerics pair into one cell (縦中横)', () {
      final layout = layoutManuscript('2026年ABC', ManuscriptSettings());
      final texts = layout.pages.first.map((p) => p.text).toList();
      expect(texts, containsAllInOrder(['', '20', '26', '年', 'AB', 'C']));
      expect(layout.charCount, 8);
    });

    test('flows across sheets and counts', () {
      final s = ManuscriptSettings(cellsPerLine: 5, totalCells: 10);
      // indent + 9 chars fills sheet 1; rest on sheet 2.
      final layout = layoutManuscript('あ' * 14, s);
      expect(layout.pageCount, 2);
      expect(layout.usedOnPage(0), 10);
      expect(layout.remainingOnPage(0), 0);
      expect(layout.usedOnPage(1), 5);
      expect(layout.remainingOnPage(1), 5);
      expect(layout.charCount, 14);
      expect(layout.pageForSourceOffset(13), 1);
      expect(layout.pageForSourceOffset(0), 0);
    });

    test('exact fill does not create an extra sheet', () {
      final s = ManuscriptSettings(cellsPerLine: 5, totalCells: 10);
      final layout = layoutManuscript('あ' * 9, s); // + indent = 10
      expect(layout.pageCount, 1);
      expect(layout.usedCells, 10);
    });

    test('newline after exact fill starts next column, not skip', () {
      final s = ManuscriptSettings(cellsPerLine: 5, totalCells: 20);
      final layout = layoutManuscript('${'あ' * 4}\nい', s);
      final i = layout.pages.first.firstWhere((p) => p.text == 'い');
      expect(i.line, 1);
      expect(i.index, 1); // indent at index 0
    });

    test('empty text is one empty sheet', () {
      final layout = layoutManuscript('', ManuscriptSettings());
      expect(layout.pageCount, 1);
      expect(layout.usedCells, 0);
      expect(layout.charCount, 0);
      expect(layout.remainingOnPage(0), 400);
    });

    test('mid-text edit reflows following characters', () {
      final s = ManuscriptSettings(cellsPerLine: 5, totalCells: 10);
      final before = layoutManuscript('あいうえおかきくけこ', s);
      expect(before.pageCount, 2); // indent + 10 chars
      final after = layoutManuscript('あいう', s);
      expect(after.pageCount, 1);
      expect(after.usedCells, 4);
    });
  });

  group('geometry', () {
    test('first column is rightmost, grid centered and square cells', () {
      final geo = ManuscriptGeometry.fit(720, 1018, ManuscriptSettings());
      final (x0, y0, cell) = geo.cellRect(0, 0);
      final (xLast, _, _) = geo.cellRect(19, 0);
      expect(x0, greaterThan(xLast));
      expect(y0, greaterThan(0));
      expect(geo.gridWidth, closeTo(cell * 20, 0.001));
      expect(geo.cellAt(x0 + cell / 2, y0 + cell / 2), (0, 0));
      expect(geo.cellAt(1, 1), isNull);
    });
  });

  group('model integration', () {
    test('NotePage manuscript JSON round trip', () {
      final page = NotePage(
        paper: PaperTemplate.manuscript,
        manuscriptSettings: ManuscriptSettings(
          cellsPerLine: 15,
          totalCells: 300,
          inputMode: 'hand',
        ),
        manuscriptText: '作文です。',
        manuscriptGroupId: 'g1',
        manuscriptPageIndex: 2,
      );
      final back = NotePage.fromJson(page.toJson());
      expect(back.isManuscript, isTrue);
      expect(back.manuscript.cellsPerLine, 15);
      expect(back.manuscript.inputMode, 'hand');
      expect(back.manuscriptText, '作文です。');
      expect(back.manuscriptGroupId, 'g1');
      expect(back.manuscriptPageIndex, 2);
    });

    test('legacy page JSON without manuscript fields still loads', () {
      final back = NotePage.fromJson({
        'id': 'old',
        'w': 720,
        'h': 1018,
        'paper': 'manuscript',
        'strokes': [],
        'texts': [],
        'images': [],
      });
      expect(back.isManuscript, isTrue);
      expect(back.manuscript.totalCells, 400);
      expect(back.manuscriptText, '');
      expect(back.manuscriptGroupId, isNull);
    });

    test('PaperSettings carries manuscript config into new pages', () {
      final settings = PaperSettings(
        paper: PaperTemplate.manuscript,
        manuscript: ManuscriptSettings(cellsPerLine: 10, totalCells: 200),
      );
      final page = settings.newPage();
      expect(page.isManuscript, isTrue);
      expect(page.manuscript.cellsPerLine, 10);
      expect(page.manuscriptGroupId, isNotNull);
      final back = PaperSettings.fromJson(settings.toJson());
      expect(back.manuscript?.totalCells, 200);
      // Applying manuscript paper to an existing page keeps its ink.
      final existing = NotePage(paper: PaperTemplate.lined);
      settings.applyTo(existing);
      expect(existing.isManuscript, isTrue);
      expect(existing.manuscript.totalCells, 200);
      expect(existing.manuscriptGroupId, isNotNull);
    });
  });
}

class _SeededNotifier extends LibraryNotifier {
  _SeededNotifier(this._note);
  final Note _note;
  @override
  Library? build() => Library(notes: [_note]);
}

void manuscriptWidgetTests() {
  late Directory tmp;
  late Storage storage;
  late Note note;
  late NotePage page;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('studynote_ms');
    storage = Storage(rootOverride: tmp);
    EditorScreen.openTabs.clear();
    page = NotePage(
      paper: PaperTemplate.manuscript,
      manuscriptSettings: ManuscriptSettings(cellsPerLine: 5, totalCells: 10),
      manuscriptGroupId: 'g-widget',
    );
    note = Note(title: '作文', pages: [page]);
    await storage.save(Library(notes: [note]));
  });

  tearDown(() async {
    await tmp.delete(recursive: true);
  });

  testWidgets('editor manuscript bar, text input auto-adds sheets', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageProvider.overrideWithValue(storage),
          libraryProvider.overrideWith(() => _SeededNotifier(note)),
        ],
        child: MaterialApp(home: EditorScreen(noteId: note.id)),
      ),
    );
    await tester.pump();
    expect(find.textContaining('原稿用紙 5×2=10マス'), findsOneWidget);
    expect(find.text('テキスト'), findsOneWidget);
    expect(find.text('手書き'), findsOneWidget);

    // Type past one sheet: a second sheet is auto-added and shown.
    await tester.enterText(find.byType(TextField).last, 'あ' * 14);
    await tester.pump();
    expect(note.pages.length, 2);
    expect(note.pages[1].isManuscript, isTrue);
    expect(note.pages[1].manuscriptText, 'あ' * 14);
    expect(note.pages[1].manuscriptPageIndex, 1);
    expect(find.textContaining('14文字'), findsOneWidget);
    expect(find.textContaining('2/2枚'), findsOneWidget);

    // Deleting back down removes the trailing empty sheet.
    await tester.enterText(find.byType(TextField).last, 'あいう');
    await tester.pump();
    expect(note.pages.length, 1);
    expect(find.textContaining('3文字'), findsOneWidget);

    // Switch to handwriting mode: panel closes, mode persists.
    await tester.tap(find.text('手書き'));
    await tester.pump();
    expect(page.manuscript.inputMode, 'hand');
    expect(find.byType(TextField), findsNothing);
    await tester.pump(const Duration(milliseconds: 800));
  });
}
