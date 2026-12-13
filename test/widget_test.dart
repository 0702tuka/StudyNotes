import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studynote/models/models.dart';
import 'package:studynote/services/library_provider.dart';
import 'package:studynote/services/storage.dart';
import 'package:studynote/ui/editor_screen.dart';
import 'package:studynote/ui/home_screen.dart';

void main() {
  late Directory tmp;
  late Storage storage;
  late Note note;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('studynote_widget');
    storage = Storage(rootOverride: tmp);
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
    expect(find.text('数学ノート'), findsOneWidget);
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
}

class _SeededNotifier extends LibraryNotifier {
  _SeededNotifier(this._note);
  final Note _note;
  @override
  Library? build() => Library(notes: [_note]);
}
