import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studynote/models/models.dart';
import 'package:studynote/services/library_provider.dart';
import 'package:studynote/ui/calculator.dart';
import 'package:studynote/ui/editor_screen.dart';
import 'package:studynote/ui/periodic_screen.dart';
import 'package:studynote/ui/chatgpt_screen.dart';
import 'package:studynote/ui/subject_tools.dart';
import 'package:studynote/ui/tool_windows.dart';
import 'package:studynote/ui/tools_screen.dart';
import 'package:studynote/ui/zoomable_canvas.dart';

class _SeededLib extends LibraryNotifier {
  _SeededLib(this._lib);
  final Library _lib;
  @override
  Library? build() => _lib;
}

Widget _app(Widget home, {Library? lib}) => ProviderScope(
  overrides: [libraryProvider.overrideWith(() => _SeededLib(lib ?? Library()))],
  child: MaterialApp(home: home),
);

void main() {
  group('ToolWindowController', () {
    test('open dedupes, minimise and close work', () {
      final c = ToolWindowController();
      Widget build(BuildContext _) => const Text('x');
      c.open(id: 'a', title: 'A', icon: Icons.star, builder: build);
      c.open(id: 'b', title: 'B', icon: Icons.star, builder: build);
      c.open(id: 'a', title: 'A', icon: Icons.star, builder: build);
      expect(c.windows.length, 2);
      expect(c.windows.last.id, 'a'); // brought to front
      c.setMinimized('a', true);
      expect(c.windows.firstWhere((w) => w.id == 'a').minimized, isTrue);
      c.open(id: 'a', title: 'A', icon: Icons.star, builder: build);
      expect(c.windows.firstWhere((w) => w.id == 'a').minimized, isFalse);
      c.close('a');
      expect(c.isOpen('a'), isFalse);
      c.dispose();
    });
  });

  testWidgets('window drag, resize, zoom, minimise, restore, close', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final c = ToolWindowController();
    addTearDown(c.dispose);
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: Stack(
            children: [
              const Center(child: Text('ノート')),
              ToolWindowLayer(controller: c),
            ],
          ),
        ),
      ),
    );
    c.open(
      id: 'calc',
      title: '計算機',
      icon: Icons.calculate_outlined,
      initialSize: const Size(340, 520),
      builder: (_) => const Scaffold(body: Center(child: Text('電卓の中身'))),
    );
    c.open(
      id: 'graph',
      title: '関数グラフ',
      icon: Icons.show_chart,
      builder: (_) => const Scaffold(body: Center(child: Text('グラフの中身'))),
    );
    await tester.pumpAndSettle();
    expect(find.text('電卓の中身'), findsOneWidget);
    expect(find.text('グラフの中身'), findsOneWidget);

    // Drag the graph window by its title bar.
    final before = c.windows.firstWhere((w) => w.id == 'graph').position;
    await tester.drag(find.text('関数グラフ'), const Offset(-120, 60));
    await tester.pumpAndSettle();
    final after = c.windows.firstWhere((w) => w.id == 'graph').position;
    expect(after, isNot(before));

    // Content zoom buttons.
    await tester.tap(find.byIcon(Icons.zoom_in).last);
    await tester.pumpAndSettle();
    expect(find.text('120%'), findsOneWidget);
    await tester.tap(find.text('120%'));
    await tester.pumpAndSettle();
    expect(find.text('100%'), findsWidgets);

    // Resize via the corner handle.
    final sizeBefore = c.windows.firstWhere((w) => w.id == 'graph').size;
    await tester.drag(
      find.byIcon(Icons.drag_handle).last,
      const Offset(-160, -120),
    );
    await tester.pumpAndSettle();
    final sizeAfter = c.windows.firstWhere((w) => w.id == 'graph').size;
    expect(sizeAfter.width, lessThan(sizeBefore.width));
    expect(sizeAfter.height, lessThan(sizeBefore.height));

    // Minimise -> chip -> restore.
    await tester.tap(find.byIcon(Icons.minimize).last);
    await tester.pumpAndSettle();
    expect(find.text('グラフの中身'), findsNothing);
    await tester.tap(find.widgetWithText(ActionChip, '関数グラフ'));
    await tester.pumpAndSettle();
    expect(find.text('グラフの中身'), findsOneWidget);

    // Maximise and close.
    await tester.tap(find.byIcon(Icons.fullscreen).last);
    await tester.pumpAndSettle();
    expect(c.windows.firstWhere((w) => w.id == 'graph').maximized, isTrue);
    await tester.tap(find.byIcon(Icons.close).last);
    await tester.pumpAndSettle();
    expect(c.isOpen('graph'), isFalse);
    expect(find.text('電卓の中身'), findsOneWidget);
  });

  testWidgets('tool picker searches, filters by category, opens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    ToolEntry? opened;
    await tester.pumpWidget(
      _app(Scaffold(body: ToolPickerView(onOpen: (e) => opened = e))),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '周期表');
    await tester.pumpAndSettle();
    expect(find.text('周期表'), findsWidgets);
    expect(find.text('電卓'), findsNothing);
    await tester.tap(find.text('周期表').last);
    expect(opened?.id, 'periodic');

    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, '音楽'));
    await tester.pumpAndSettle();
    expect(find.text('メトロノーム'), findsWidgets);
    expect(find.text('周期表'), findsNothing);
  });

  testWidgets('every subject tool fits a small window', (tester) async {
    tester.view.physicalSize = const Size(380, 520);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const ids = [
      'math-calc',
      'function-graph',
      'stats-graph',
      'periodic',
      'mol',
      'physics',
      'circuit',
      'wave',
      'punnett',
      'solar-system',
      'prefecture-map',
      'music-staff',
      'kanji',
      'tts',
      'sheet',
      'mindmap',
    ];
    for (final id in ids) {
      await tester.pumpWidget(_app(buildSubjectTool(id)!));
      await tester.pump(const Duration(milliseconds: 120));
      expect(tester.takeException(), isNull, reason: id);
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('zoomable canvas buttons zoom and reset', (tester) async {
    await tester.pumpWidget(
      _app(
        const Scaffold(
          body: SizedBox(
            width: 400,
            height: 300,
            child: ZoomableCanvas(child: ColoredBox(color: Colors.red)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('100%'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.zoom_in));
    await tester.pumpAndSettle();
    expect(find.text('130%'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.center_focus_strong));
    await tester.pumpAndSettle();
    expect(find.text('100%'), findsOneWidget);
  });

  testWidgets('calculator view pastes result', (tester) async {
    String? pasted;
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: SizedBox(
            width: 340,
            child: CalculatorView(onPaste: (t) => pasted = t),
          ),
        ),
      ),
    );
    await tester.tap(find.text('7'));
    await tester.tap(find.text('+'));
    await tester.tap(find.text('8'));
    await tester.tap(find.text('='));
    await tester.pumpAndSettle();
    expect(find.text('= 15'), findsOneWidget);
    await tester.tap(find.text('ページに貼る'));
    expect(pasted, '7+8 = 15');
  });

  testWidgets('chatgpt view falls back gracefully without webview', (
    tester,
  ) async {
    // Test host is Linux: no WebView, so the browser fallback shows.
    await tester.pumpWidget(
      _app(const Scaffold(body: ChatGptView(initialPrompt: '質問です'))),
    );
    await tester.pumpAndSettle();
    expect(find.text('ブラウザでChatGPTを開く'), findsOneWidget);
    expect(find.textContaining('質問文をコピーしました'), findsWidgets);
  });

  testWidgets('editor opens tools and ChatGPT as floating windows', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    EditorScreen.openTabs.clear();
    final note = Note(title: '理科ノート', subject: '理科');
    await tester.pumpWidget(
      _app(
        EditorScreen(noteId: note.id),
        lib: Library(notes: [note]),
      ),
    );
    await tester.pumpAndSettle();

    // ChatGPT opens from the insert menu.
    await tester.tap(find.byIcon(Icons.add_circle_outline).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ChatGPT'));
    await tester.pumpAndSettle();
    expect(find.byType(ChatGptView), findsOneWidget);

    // Tools picker -> periodic table window on top of the note.
    await tester.tap(find.byIcon(Icons.apps_outlined).first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '周期表');
    await tester.pumpAndSettle();
    await tester.tap(find.text('周期表').last);
    await tester.pumpAndSettle();
    expect(find.byType(PeriodicScreen), findsOneWidget);
    expect(find.byType(ChatGptView), findsOneWidget); // both stay open

    // Minimise the periodic window; the note and ChatGPT remain.
    await tester.tap(find.byIcon(Icons.minimize).last);
    await tester.pumpAndSettle();
    expect(find.byType(PeriodicScreen), findsNothing);
    expect(find.widgetWithText(ActionChip, '周期表'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 800));
  });
}
