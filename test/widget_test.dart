import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studynote/models/models.dart';
import 'package:studynote/services/library_provider.dart';
import 'package:studynote/services/storage.dart';
import 'package:studynote/ui/calculator.dart';
import 'package:studynote/ui/editor_screen.dart';
import 'package:studynote/ui/home_screen.dart';

void main() {
  late Directory tmp;
  late Storage storage;
  late Note note;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('studynote_widget');
    storage = Storage(rootOverride: tmp);
    EditorScreen.openTabs.clear();
    note = Note(title: '数学ノート', subject: '数学');
    await storage.save(Library(notes: [note]));
  });

  tearDown(() async {
    await tmp.delete(recursive: true);
  });

  Widget app(Widget home) => ProviderScope(
    overrides: [
      storageProvider.overrideWithValue(storage),
      libraryProvider.overrideWith(() => _SeededNotifier(note)),
    ],
    child: MaterialApp(home: home),
  );

  testWidgets('home shows saved note and tabs', (tester) async {
    await tester.pumpWidget(app(const HomeScreen()));
    await tester.pump();
    expect(find.text('数学ノート'), findsWidgets); // recent shelf + grid
    expect(find.text('暗記カード'), findsOneWidget);
    expect(find.text('新規'), findsOneWidget);
  });

  testWidgets('editor opens and accepts a drawn stroke', (tester) async {
    await tester.pumpWidget(app(EditorScreen(noteId: note.id)));
    await tester.pump();
    expect(find.text('数学ノート'), findsOneWidget);
    expect(find.byIcon(Icons.undo), findsOneWidget);
    // Draw with the mouse (finger-draw is off by default, mouse draws).
    final center = tester.getCenter(find.byType(EditorScreen));
    final gesture = await tester.startGesture(
      center,
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(40, 20));
    await gesture.moveBy(const Offset(40, -10));
    await gesture.up();
    await tester.pump();
    expect(note.pages.single.strokes.length, 1);
    expect(note.pages.single.strokes.single.points.length, greaterThan(1));
    await tester.pump(const Duration(milliseconds: 800)); // autosave debounce
  });

  testWidgets('shape tool adds a closed rectangle stroke (mouse + finger)', (
    tester,
  ) async {
    await tester.pumpWidget(app(EditorScreen(noteId: note.id)));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.category_outlined));
    await tester.pump();
    expect(find.text('四角形'), findsOneWidget);
    await tester.tap(find.text('四角形'));
    await tester.pump();
    final center = tester.getCenter(find.byType(EditorScreen));
    // Mouse drag.
    var gesture = await tester.startGesture(
      center - const Offset(60, 40),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(120, 80));
    await gesture.up();
    await tester.pump();
    expect(note.pages.single.strokes.length, 1);
    final rect = note.pages.single.strokes.single;
    expect(rect.shape, isTrue);
    expect(rect.points.length, 5);
    expect(rect.points.first.x, rect.points.last.x);
    expect(rect.points.first.y, rect.points.last.y);
    // Finger drag also draws shapes even with finger-draw off.
    gesture = await tester.startGesture(
      center + const Offset(-40, 90),
      kind: PointerDeviceKind.touch,
    );
    await gesture.moveBy(const Offset(90, 60));
    await gesture.up();
    await tester.pump();
    expect(note.pages.single.strokes.length, 2);
    await tester.pump(const Duration(milliseconds: 800));
  });

  testWidgets('long-pressing a text box offers delete', (tester) async {
    note.pages.single.texts.add(
      TextItem(x: 300, y: 470, text: '消したい文字', size: 24),
    );
    await tester.pumpWidget(app(EditorScreen(noteId: note.id)));
    await tester.pump();
    final center = tester.getCenter(find.byType(EditorScreen));
    final gesture = await tester.startGesture(
      center,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump(const Duration(milliseconds: 700));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text('テキストを削除'), findsOneWidget);
    await tester.tap(find.text('テキストを削除'));
    await tester.pumpAndSettle();
    expect(note.pages.single.texts, isEmpty);
    await tester.pump(const Duration(milliseconds: 800));
  });

  testWidgets('eraser deletes erasable text, undo restores it', (tester) async {
    note.pages.single.texts.add(
      TextItem(x: 300, y: 470, text: '消したい文字', size: 24),
    );
    await tester.pumpWidget(app(EditorScreen(noteId: note.id)));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.auto_fix_off));
    await tester.pump();
    final center = tester.getCenter(find.byType(EditorScreen));
    final gesture = await tester.startGesture(
      center - const Offset(30, 0),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(60, 0));
    await gesture.up();
    await tester.pump();
    expect(note.pages.single.texts, isEmpty);
    await tester.tap(find.byIcon(Icons.undo));
    await tester.pump();
    expect(note.pages.single.texts.single.text, '消したい文字');
    await tester.pump(const Duration(milliseconds: 800));
  });

  testWidgets('protected text survives the eraser', (tester) async {
    note.pages.single.texts.add(
      TextItem(x: 300, y: 470, text: '守る文字', size: 24, erasable: false),
    );
    await tester.pumpWidget(app(EditorScreen(noteId: note.id)));
    await tester.pump();
    // Stroke eraser lives in the eraser tray now.
    await tester.tap(find.byIcon(Icons.auto_fix_off));
    await tester.pump();
    await tester.tap(find.text('ストローク消し'));
    await tester.pump();
    final center = tester.getCenter(find.byType(EditorScreen));
    final gesture = await tester.startGesture(
      center - const Offset(30, 0),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(60, 0));
    await gesture.up();
    await tester.pump();
    expect(note.pages.single.texts.single.text, '守る文字');
    await tester.pump(const Duration(milliseconds: 800));
  });

  testWidgets('calculator result can be pasted onto the page', (tester) async {
    await tester.pumpWidget(app(EditorScreen(noteId: note.id)));
    await tester.pump();
    // Calculator opens as a floating window from the tools picker.
    await tester.tap(find.byIcon(Icons.apps_outlined).first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '電卓');
    await tester.pumpAndSettle();
    await tester.tap(find.text('電卓').last);
    await tester.pumpAndSettle();
    expect(find.text('計算機'), findsOneWidget);
    Finder key(String label) => find.descendant(
      of: find.byType(CalculatorView),
      matching: find.text(label),
    );
    await tester.tap(key('1'));
    await tester.tap(key('+'));
    await tester.tap(key('2'));
    await tester.tap(key('='));
    await tester.pump();
    expect(find.text('= 3'), findsOneWidget);
    await tester.ensureVisible(find.text('ページに貼る'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ページに貼る'));
    await tester.pumpAndSettle();
    expect(note.pages.single.texts.single.text, '1+2 = 3');
    await tester.pump(const Duration(milliseconds: 800));
  });

  testWidgets('ruler toggles from the toolbar', (tester) async {
    await tester.pumpWidget(app(EditorScreen(noteId: note.id)));
    await tester.pump();
    // Ruler lives in the insert menu now.
    await tester.tap(find.byIcon(Icons.add_circle_outline));
    await tester.pumpAndSettle();
    await tester.tap(find.text('定規を表示'));
    await tester.pump();
    // Ruler is drawn (its painter is in the tree) and can be hidden again.
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is CustomPaint &&
            w.painter.runtimeType.toString() == 'RulerPainter',
      ),
      findsOneWidget,
    );
    await tester.tap(find.byIcon(Icons.add_circle_outline));
    await tester.pumpAndSettle();
    await tester.tap(find.text('定規を隠す'));
    await tester.pump();
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is CustomPaint &&
            w.painter.runtimeType.toString() == 'RulerPainter',
      ),
      findsNothing,
    );
    await tester.pump(const Duration(milliseconds: 800));
  });

  testWidgets('cannot draw on the ruler body, edge snaps straight', (
    tester,
  ) async {
    await tester.pumpWidget(app(EditorScreen(noteId: note.id)));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.add_circle_outline));
    await tester.pumpAndSettle();
    await tester.tap(find.text('定規を表示'));
    await tester.pump();
    // Locate the ruler from its painter geometry (toolbar layout changes
    // must not break this test).
    final rulerPaint = find.byWidgetPredicate(
      (w) =>
          w is CustomPaint &&
          w.painter.runtimeType.toString() == 'RulerPainter',
    );
    final dynamic geometry =
        (rulerPaint.evaluate().single.widget as CustomPaint).painter;
    final origin = tester.getTopLeft(rulerPaint);
    final center = origin + (geometry.geometry.center as Offset);
    // Start on the ruler body (its center): no stroke is created.
    var gesture = await tester.startGesture(
      center + const Offset(0, 10),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(80, 0));
    await gesture.up();
    await tester.pump();
    expect(note.pages.single.strokes, isEmpty);
    // Start near the top edge: snapped straight line is created.
    gesture = await tester.startGesture(
      center + const Offset(-80, -32),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(160, 12));
    await gesture.up();
    await tester.pump();
    expect(note.pages.single.strokes.length, 1);
    final ys = note.pages.single.strokes.single.points.map((p) => p.y).toSet();
    expect(ys.length, 1); // perfectly straight on the edge
    await tester.pump(const Duration(milliseconds: 800));
  });

  testWidgets('alarm tab opens from navigation', (tester) async {
    await tester.pumpWidget(app(const HomeScreen()));
    await tester.pump();
    expect(find.text('アラーム'), findsOneWidget);
    await tester.tap(find.text('アラーム'));
    await tester.pump();
    expect(find.text('アラームを追加'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 800));
  });
}

class _SeededNotifier extends LibraryNotifier {
  _SeededNotifier(this._note);
  final Note _note;
  @override
  Library? build() => Library(notes: [_note]);
}
