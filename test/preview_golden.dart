import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studynote/models/models.dart';
import 'package:studynote/services/library_provider.dart';
import 'package:studynote/services/storage.dart';
import 'package:studynote/ui/editor_screen.dart';
import 'package:studynote/ui/home_screen.dart';
import 'package:studynote/ui/new_note_screen.dart';
import 'package:studynote/ui/theme.dart';

// Generates layout preview PNGs (goldens) for Windows / iPad / phone sizes.
// Run: flutter test test/preview_test.dart --update-goldens
void main() {
  late Directory tmp;
  late Storage storage;
  late Library library;
  late Note mathNote;

  Stroke hand(double x, double y, double w, int color, {double width = 3}) {
    final pts = <InkPoint>[];
    for (var i = 0; i <= 24; i++) {
      final t = i / 24;
      pts.add(
        InkPoint(
          x + w * t,
          y + math.sin(t * math.pi * 3) * 6 + (i % 5 == 0 ? -4 : 0),
          pressure: 0.6,
        ),
      );
    }
    return Stroke(
      pen: PenType.ball,
      colorValue: color,
      width: width,
      points: pts,
    );
  }

  setUpAll(() async {
    Future<void> load(String family, String path) async {
      final f = File(path);
      if (!f.existsSync()) return;
      final loader = FontLoader(family)
        ..addFont(f.readAsBytes().then((b) => ByteData.view(b.buffer)));
      await loader.load();
    }

    await load(
      'NotoSansJP',
      '/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc',
    );
    await load(
      'MaterialIcons',
      '/home/hatch/workspace/tools/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
  });

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('studynote_preview');
    storage = Storage(rootOverride: tmp);
    mathNote = Note(title: '数学 II 微分', subject: '数学', tags: ['定期テスト']);
    final page = mathNote.pages.single;
    page.paper = PaperTemplate.lined;
    page.strokes.addAll([
      hand(80, 120, 300, 0xFF1A1A2E, width: 3.5),
      hand(80, 190, 420, 0xFF1A1A2E),
      hand(80, 260, 260, 0xFFD32F2F, width: 3.5),
      hand(80, 330, 380, 0xFF1A1A2E),
      hand(80, 400, 200, 0xFF1565C0),
    ]);
    page.texts.add(
      TextItem(
        x: 80,
        y: 60,
        text: '接線の方程式',
        size: 34,
        colorValue: 0xFF1A1A2E,
        bold: true,
      ),
    );
    final eng = Note(title: '英単語 Unit 5', subject: '英語', favorite: true);
    final sci = Note(title: '化学 反応式まとめ', subject: '理科');
    final hist = Note(title: '日本史 明治維新', subject: '社会');
    final folder = Folder(name: "2学期");
    library = Library(
      settings: AppSettings(themeId: 'sakura'),
      notes: [mathNote, eng, sci, hist],
      folders: [folder],
    );
    await storage.save(library);
  });

  tearDown(() async => tmp.delete(recursive: true));

  Widget app(Widget home) => ProviderScope(
    overrides: [
      storageProvider.overrideWithValue(storage),
      libraryProvider.overrideWith(() => _Seeded(library)),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme:
          buildStudyTheme(
            themeById('sakura'),
            dark: false,
            customTextColor: library.settings.customTextColor,
            customBgColor: library.settings.customBgColor,
          ).copyWith(
            textTheme: ThemeData.light().textTheme.apply(
              fontFamily: 'NotoSansJP',
            ),
          ),
      home: home,
    ),
  );

  Future<void> shot(
    WidgetTester tester,
    Size size,
    Widget home,
    String name,
  ) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(home));
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile(name));
  }

  testWidgets('previews', (tester) async {
    await shot(
      tester,
      const Size(1440, 900),
      const HomeScreen(),
      'goldens/windows_home.png',
    );
    await shot(
      tester,
      const Size(1440, 900),
      EditorScreen(noteId: mathNote.id),
      'goldens/windows_editor.png',
    );
    await shot(
      tester,
      const Size(1180, 820),
      EditorScreen(noteId: mathNote.id),
      'goldens/ipad_editor.png',
    );
    library.settings.customBgColor = 0xFFFFF0F5;
    library.settings.customTextColor = 0xFF6A3D5C;
    await shot(
      tester,
      const Size(1440, 900),
      const HomeScreen(),
      'goldens/custom_colors.png',
    );
    library.settings.customBgColor = null;
    library.settings.customTextColor = null;
    await shot(
      tester,
      const Size(820, 1180),
      const HomeScreen(),
      'goldens/ipad_home.png',
    );
    await shot(
      tester,
      const Size(884, 1104),
      EditorScreen(noteId: mathNote.id),
      'goldens/foldable_editor.png',
    );
    await shot(
      tester,
      const Size(1280, 800),
      const HomeScreen(),
      'goldens/android_tablet_home.png',
    );
    await shot(
      tester,
      const Size(390, 844),
      const HomeScreen(),
      'goldens/phone_home.png',
    );
    await shot(
      tester,
      const Size(1180, 820),
      const NewNoteScreen(),
      'goldens/new_note.png',
    );
  });
}

class _Seeded extends LibraryNotifier {
  _Seeded(this._lib);
  final Library _lib;
  @override
  Library? build() => _lib;
}
