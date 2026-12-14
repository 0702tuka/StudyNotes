import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:studynote/models/models.dart';
import 'package:studynote/services/library_provider.dart';
import 'package:studynote/services/theme_colors.dart';
import 'package:studynote/ui/command_palette.dart';
import 'package:studynote/ui/cover_design.dart';
import 'package:studynote/ui/home_screen.dart';
import 'package:studynote/ui/theme.dart';
import 'package:studynote/ui/theme_maker_screen.dart';

void main() {
  group('presets', () {
    test('ten presets, legacy ids kept, spec seeds', () {
      expect(studyThemes.length, 10);
      final byId = {for (final t in studyThemes) t.id: t};
      expect(byId['sakura']!.name, 'さくらミルク');
      expect(byId['sakura']!.seed, const Color(0xFFF49AC1));
      expect(byId['soda']!.seed, const Color(0xFF62B6E8));
      expect(byId['matcha']!.seed, const Color(0xFF8BC48A));
      expect(byId['lavender']!.seed, const Color(0xFFB39DDB));
      expect(byId['sunset']!.seed, const Color(0xFFFF9E7D));
      expect(byId['mono']!.seed, const Color(0xFF6B7280));
      expect(byId.keys, containsAll(['mintchoco', 'beige', 'navy', 'lemon']));
      expect(themeById('unknown').id, 'soda');
      expect(themeById(null).id, 'soda');
    });
  });

  group('pastel adjustment', () {
    test('saturation capped by mood, background very light', () {
      const neon = Color(0xFFFF00FF);
      final fluffy = HSLColor.fromColor(pastelAccent(neon, 'fluffy'));
      expect(fluffy.saturation, lessThanOrEqualTo(0.42));
      expect(fluffy.lightness, inInclusiveRange(0.42, 0.66));
      final mono = HSLColor.fromColor(pastelAccent(neon, 'mono'));
      expect(mono.saturation, lessThanOrEqualTo(0.07));
      final bg = HSLColor.fromColor(pastelBackground(neon, 'fluffy'));
      expect(bg.lightness, inInclusiveRange(0.94, 0.98));
      final ink = HSLColor.fromColor(inkColor(neon));
      expect(ink.lightness, lessThan(0.2));
    });

    test('gradient strength flattens the gradient', () {
      final strong = StudyTheme(
        id: 'x',
        name: 'x',
        seed: const Color(0xFFF49AC1),
        gradientStrength: 1,
      );
      final weak = StudyTheme(
        id: 'x',
        name: 'x',
        seed: const Color(0xFFF49AC1),
        gradientStrength: 0,
      );
      double spread(List<Color> cs) =>
          cs
              .map((c) => HSLColor.fromColor(c).lightness)
              .reduce((a, b) => a > b ? a : b) -
          cs
              .map((c) => HSLColor.fromColor(c).lightness)
              .reduce((a, b) => a < b ? a : b);
      expect(spread(weak.gradient), lessThan(spread(strong.gradient)));
    });
  });

  group('custom themes', () {
    test('resolveTheme picks custom, falls back when deleted', () {
      final settings = AppSettings(
        themeId: 'custom:abc',
        customThemes: [
          CustomTheme(id: 'abc', name: '推し', seedColor: 0xFF00AA88),
        ],
      );
      final theme = resolveTheme(settings);
      expect(theme.isCustom, isTrue);
      expect(theme.name, '推し');
      settings.customThemes.clear();
      expect(resolveTheme(settings).id, 'soda');
    });

    test('JSON round trip and old-save compatibility', () {
      final settings = AppSettings(
        themeId: 'custom:abc',
        themeModePref: 'auto',
        maskTapeDefault: true,
        customThemes: [
          CustomTheme(
            id: 'abc',
            name: '放課後',
            seedColor: 0xFF62B6E8,
            mood: 'fresh',
            brightnessPref: 'dark',
            gradientStrength: 0.3,
            bgPattern: 'dots',
            cornerStyle: 'sharp',
          ),
        ],
      );
      final restored = AppSettings.fromJson(settings.toJson());
      expect(restored.customThemes.single.name, '放課後');
      expect(restored.customThemes.single.bgPattern, 'dots');
      expect(restored.themeModePref, 'auto');
      expect(restored.maskTapeDefault, isTrue);

      // Pre-design-refresh save: only legacy fields.
      final old = AppSettings.fromJson({'themeId': 'sakura', 'darkMode': true});
      expect(old.themeId, 'sakura');
      expect(old.customThemes, isEmpty);
      expect(old.themeModePref, 'dark');
      expect(old.maskTapeDefault, isFalse);
    });

    test('brightness preference resolution', () {
      final settings = AppSettings(themeModePref: 'auto');
      expect(resolveBrightnessPref(settings, themeById('soda')), 'auto');
      final custom = StudyTheme.fromCustom(CustomTheme(brightnessPref: 'dark'));
      expect(resolveBrightnessPref(settings, custom), 'dark');
      expect(themeModeFor('auto'), ThemeMode.system);
    });
  });

  group('tokens', () {
    test('corner styles map to spec radii', () {
      StudyTheme t(String corner) => StudyTheme(
        id: 'x',
        name: 'x',
        seed: const Color(0xFF62B6E8),
        cornerStyle: corner,
      );
      final standard = StudyTokens.forTheme(t('standard'));
      expect(standard.cardRadius, 20);
      expect(standard.pillRadius, 999);
      expect(standard.sheetRadius, 28);
      expect(standard.toolbarRadius, inInclusiveRange(28, 32));
      final round = StudyTokens.forTheme(t('round'));
      expect(round.cardRadius, greaterThan(standard.cardRadius));
      final sharp = StudyTokens.forTheme(t('sharp'));
      expect(sharp.cardRadius, lessThan(standard.cardRadius));
    });

    test('buildStudyTheme carries tokens and dark tinted surface', () {
      final light = buildStudyTheme(themeById('sakura'), dark: false);
      expect(light.extension<StudyTokens>(), isNotNull);
      expect(light.scaffoldBackgroundColor, Colors.transparent);
      final dark = buildStudyTheme(themeById('sakura'), dark: true);
      final surface = HSLColor.fromColor(dark.colorScheme.surface);
      expect(surface.lightness, inInclusiveRange(0.08, 0.16));
      expect(surface.saturation, greaterThan(0)); // tinted, not pure gray
    });
  });

  group('subject colors', () {
    test('known subjects fixed, custom subjects stable pastel', () {
      expect(subjectColor('数学'), const Color(0xFF4C7DD9));
      expect(subjectColor('美術'), subjectColor('美術'));
      final hsl = HSLColor.fromColor(subjectColor('美術'));
      expect(hsl.saturation, lessThanOrEqualTo(0.5));
    });
  });

  group('theme colors from photo / hex', () {
    test('extracts dominant vivid colors', () {
      final image = img.Image(width: 40, height: 40);
      img.fill(image, color: img.ColorRgb8(244, 154, 193));
      for (var y = 0; y < 14; y++) {
        for (var x = 0; x < 40; x++) {
          image.setPixelRgb(x, y, 98, 182, 232);
        }
      }
      final colors = extractThemeColors(
        Uint8List.fromList(img.encodePng(image)),
      );
      expect(colors.length, greaterThanOrEqualTo(2));
      final hues = colors.map((c) => HSLColor.fromColor(Color(c)).hue).toList();
      expect(hues.any((h) => h > 300 && h < 350), isTrue); // pink
      expect(hues.any((h) => h > 190 && h < 220), isTrue); // blue
    });

    test('hex parse/format', () {
      expect(parseThemeHex('#F49AC1'), 0xFFF49AC1);
      expect(parseThemeHex('62b6e8'), 0xFF62B6E8);
      expect(parseThemeHex('nope'), isNull);
      expect(hexOfColor(0xFFF49AC1), '#F49AC1');
    });
  });

  group('command palette index', () {
    test('covers notes/folders/cards/problems/tools/settings/schedule', () {
      final lib = Library(
        notes: [Note(title: '数学ノート', subject: '数学')],
        folders: [Folder(name: '数学')],
        cards: [Flashcard(front: 'achieve', back: '達成する', subject: '英語')],
        problems: [ProblemObject(question: 'x+1=2', subject: '数学')],
        exams: [
          Exam(
            title: '期末テスト',
            date: DateTime.now().add(const Duration(days: 3)),
            subject: '数学',
          ),
        ],
      );
      final index = buildCommandIndex(lib);
      final categories = index.map((i) => i.category).toSet();
      expect(
        categories,
        containsAll(['ノート', 'フォルダ', '暗記カード', '問題', 'ツール', '設定', '予定']),
      );
      expect(filterCommands(index, '数学ノート').first.action, startsWith('note:'));
      expect(filterCommands(index, 'テーマを作る').first.action, 'tab:settings');
      expect(filterCommands(index, '存在しない言葉xyz'), isEmpty);
    });
  });

  group('cover maker data', () {
    test('note cover extras round-trip, old JSON loads', () {
      final note = Note(
        title: 't',
        coverText: '期末対策',
        coverSticker: 'star',
        coverTapeColor: 0xFFF49AC1,
      );
      final restored = Note.fromJson(note.toJson());
      expect(restored.coverText, '期末対策');
      expect(restored.coverSticker, 'star');
      expect(restored.coverTapeColor, 0xFFF49AC1);
      final old = Note.fromJson({'title': 'old', 'pages': []});
      expect(old.coverText, '');
      expect(old.coverSticker, isNull);
    });

    test('mask tape flag round-trips', () {
      final mask = MaskRect(x: 0, y: 0, width: 10, height: 10, tape: true);
      expect(MaskRect.fromJson(mask.toJson()).tape, isTrue);
      expect(MaskRect.fromJson({'x': 0, 'y': 0, 'w': 1, 'h': 1}).tape, isFalse);
    });
  });

  testWidgets('cover stickers and tape render', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Wrap(
            children: [
              for (final (id, _) in coverStickers)
                CoverSticker(sticker: id, color: const Color(0xFFF49AC1)),
              const MaskingTape(color: Color(0xFF62B6E8)),
              const SizedBox(
                width: 160,
                height: 110,
                child: CoverDesign(
                  style: 'gingham',
                  colorValue: 0xFFF49AC1,
                  text: '期末対策',
                  sticker: 'heart',
                  tapeColor: 0xFF62B6E8,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('期末対策'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('theme maker shows preview tabs and options', (tester) async {
    final lib = Library();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [libraryProvider.overrideWith(() => _SeededNotifier(lib))],
        child: MaterialApp(
          theme: buildStudyTheme(themeById('soda'), dark: false),
          home: const ThemeMakerScreen(),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('テーマを作る'), findsOneWidget);
    expect(find.text('ホーム'), findsOneWidget);
    expect(find.text('暗記カード'), findsOneWidget);
    expect(find.text('ベースカラー'), findsOneWidget);
    await tester.tap(find.text('ノート'));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('home shows recent shelf, today card and folders', (
    tester,
  ) async {
    final folder = Folder(name: '数学', colorValue: 0xFF4C7DD9);
    final lib = Library(
      folders: [folder],
      notes: [Note(title: '数学ノート', subject: '数学', folderId: folder.id)],
      cards: [Flashcard(front: 'a', back: 'b')],
      sessions: [
        StudySession(subject: '数学', startedAt: DateTime.now(), seconds: 1800),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [libraryProvider.overrideWith(() => _SeededNotifier(lib))],
        child: MaterialApp(
          theme: buildStudyTheme(themeById('soda'), dark: false),
          home: const HomeScreen(),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('最近開いたノート'), findsOneWidget);
    expect(find.text('今日の勉強'), findsOneWidget);
    expect(find.text('30分'), findsOneWidget);
    expect(find.text('教科フォルダ'), findsOneWidget);
    expect(find.text('新規'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _SeededNotifier extends LibraryNotifier {
  _SeededNotifier(this._lib);
  final Library _lib;

  @override
  Library? build() => _lib;
}
