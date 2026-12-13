import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studynote/models/models.dart';
import 'package:studynote/ui/paper_painter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:studynote/services/library_provider.dart';
import 'package:studynote/ui/paper_picker.dart';
import 'package:studynote/ui/tools_screen.dart';

void main() {
  group('paper templates', () {
    test('every template has a subject category', () {
      for (final t in PaperTemplate.values) {
        expect(PaperTemplate.categories, contains(t.category), reason: t.name);
        expect(t.label, isNotEmpty);
      }
      // All subject categories are populated.
      for (final c in PaperTemplate.categories) {
        expect(PaperTemplate.inCategory(c), isNotEmpty, reason: c);
      }
      expect(PaperTemplate.values.length, greaterThanOrEqualTo(44));
    });

    test('paintPaper renders every template without throwing', () {
      for (final t in PaperTemplate.values) {
        for (final size in const [
          Size(720, 1018),
          Size(1018, 720),
          Size(84, 112),
          Size(30, 40),
        ]) {
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder);
          paintPaper(
            canvas,
            Offset.zero & size,
            t,
            const Color(0xFFB9C8E8),
            32,
            lineWidth: 1.4,
            inset: 12,
          );
          recorder.endRecording().dispose();
        }
      }
    });

    test('old page JSON loads with defaults for new fields', () {
      final page = NotePage.fromJson({
        'id': 'p1',
        'w': 595,
        'h': 842,
        'paper': 'staff',
        'strokes': [],
        'texts': [],
        'images': [],
      });
      expect(page.paper, PaperTemplate.staff);
      expect(page.lineWidth, 1);
      expect(page.paperInset, 0);
      final note = Note.fromJson({
        'id': 'n1',
        'title': '旧ノート',
        'pages': [page.toJson()],
      });
      expect(note.defaultPaperSettings, isNull);
      final settings = AppSettings.fromJson({});
      expect(settings.favoritePapers, isEmpty);
      expect(settings.recentPapers, isEmpty);
      expect(settings.savedPapers, isEmpty);
      expect(settings.favoriteTools, isEmpty);
      expect(settings.recentTools, isEmpty);
    });

    test('paper settings JSON round-trip and note default', () {
      final s = PaperSettings(
        paper: PaperTemplate.worldMap,
        paperColorValue: 0xFFFFF8E7,
        lineColorValue: 0xFF9DB8DD,
        spacing: 24,
        lineWidth: 1.8,
        inset: 30,
        width: 842,
        height: 595,
      );
      final back = PaperSettings.fromJson(s.toJson());
      expect(back.paper, PaperTemplate.worldMap);
      expect(back.lineWidth, 1.8);
      expect(back.inset, 30);
      expect(back.width, 842);

      final note = Note(title: '地理', defaultPaperSettings: s);
      final restored = Note.fromJson(note.toJson());
      expect(restored.defaultPaperSettings?.paper, PaperTemplate.worldMap);

      final saved = SavedPaper(name: '地図用', settings: s);
      final app = AppSettings(
        favoritePapers: ['staff'],
        savedPapers: [saved],
        favoriteTools: ['calculator'],
      );
      final appBack = AppSettings.fromJson(app.toJson());
      expect(appBack.favoritePapers, ['staff']);
      expect(appBack.savedPapers.single.name, '地図用');
      expect(appBack.favoriteTools, ['calculator']);
    });

    test('applyTo keeps ink; fit scales, keep-position grows', () {
      NotePage makePage() => NotePage(
        width: 720,
        height: 1018,
        strokes: [
          Stroke(
            pen: PenType.ball,
            colorValue: 0xFF000000,
            width: 2,
            points: const [InkPoint(700, 1000), InkPoint(710, 1005)],
          ),
        ],
        texts: [TextItem(x: 100, y: 100, text: 'メモ', size: 20)],
      );

      final keep = makePage();
      PaperSettings(
        paper: PaperTemplate.timeline,
        width: 420,
        height: 595,
      ).applyTo(keep);
      expect(keep.paper, PaperTemplate.timeline);
      expect(keep.strokes.single.points.first.x, 700);
      expect(keep.width, greaterThanOrEqualTo(730));
      expect(keep.texts.single.text, 'メモ');

      final fit = makePage();
      PaperSettings(
        paper: PaperTemplate.timeline,
        width: 360,
        height: 509,
      ).applyTo(fit, fitContent: true);
      expect(fit.width, 360);
      expect(fit.strokes.single.points.first.x, closeTo(350, 0.01));
      expect(fit.texts.single.x, closeTo(50, 0.01));
      expect(fit.texts.single.size, closeTo(10, 0.01));
    });

    test('applyTo PDF page only changes margin paper', () {
      final page = NotePage(
        pdfPath: '/tmp/x.pdf',
        pdfPageIndex: 0,
        pdfWidth: 595,
        pdfHeight: 842,
        marginRight: 300,
      );
      PaperSettings(
        paper: PaperTemplate.grid,
        width: 100,
        height: 100,
      ).applyTo(page);
      expect(page.marginPaper, PaperTemplate.grid);
      expect(page.pdfWidth, 595);
      expect(page.marginRight, 300);
    });

    test('recent papers/tools are most-recent-first and capped', () {
      final s = AppSettings();
      s.touchRecentPaper(PaperTemplate.staff);
      s.touchRecentPaper(PaperTemplate.grid);
      s.touchRecentPaper(PaperTemplate.staff);
      expect(s.recentPapers, ['staff', 'grid']);
      s.touchRecentTool('calculator');
      s.touchRecentTool('flashcards');
      expect(s.recentTools, ['flashcards', 'calculator']);
    });
  });

  group('tools catalog', () {
    test('integrated categories exist; planned tools are not tappable', () {
      for (final c in [
        '数式',
        'グラフ',
        '作図',
        '図形',
        '化学',
        '物理',
        '辞書',
        '文字補正',
        '読み上げ',
        '暗記',
        '問題演習',
        '図表',
      ]) {
        expect(toolCatalog[c], isNotEmpty, reason: c);
      }
      final planned = toolCatalog.values
          .expand((l) => l)
          .where((e) => !e.implemented);
      expect(planned, isEmpty);
      final implemented = toolCatalog.values
          .expand((l) => l)
          .where((e) => e.implemented);
      expect(implemented.length, greaterThanOrEqualTo(10));
      // Ids are unique (favorites/recents rely on them).
      final ids = toolCatalog.values.expand((l) => l).map((e) => e.id);
      expect(ids.toSet().length, ids.length);
    });
  });

  group('widgets', () {
    Widget app(Widget home) => ProviderScope(
      overrides: [libraryProvider.overrideWith(_SeededNotifier.new)],
      child: MaterialApp(home: Scaffold(body: home)),
    );

    testWidgets('paper picker searches and picks by subject', (tester) async {
      PaperPick? picked;
      await tester.pumpWidget(
        app(
          SingleChildScrollView(
            child: PaperPicker(
              selected: PaperTemplate.lined,
              onPick: (p) => picked = p,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('共通'), findsOneWidget);
      expect(find.text('数学'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '五線譜');
      await tester.pumpAndSettle();
      expect(find.text('五線譜'), findsWidgets);
      await tester.tap(find.text('五線譜').last);
      await tester.pump();
      expect(picked?.template, PaperTemplate.staff);
    });

    testWidgets('tools tab shows categories and 準備中', (tester) async {
      var openedTab = -1;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [libraryProvider.overrideWith(_SeededNotifier.new)],
          child: MaterialApp(
            home: ToolsScreen(onOpenTab: (i) => openedTab = i),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('ツール'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '周期表');
      await tester.pumpAndSettle();
      expect(find.text('周期表'), findsWidgets);
      // Phase 3: periodic table is implemented, no longer 準備中.
      expect(find.text('準備中'), findsNothing);
      await tester.enterText(find.byType(TextField), '手書き文字認識');
      await tester.pumpAndSettle();
      // Phase 4: handwriting recognition is implemented (ML Kit).
      expect(find.text('準備中'), findsNothing);
      await tester.enterText(find.byType(TextField), '暗記カード');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('教科・単元フォルダと間隔反復'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('暗記カード').last);
      await tester.pump();
      expect(openedTab, 1);
      await tester.pump(const Duration(milliseconds: 800));
    });
  });
}

class _SeededNotifier extends LibraryNotifier {
  @override
  Library? build() => Library();
}
