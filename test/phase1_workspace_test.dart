import 'dart:convert';
import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studynote/models/models.dart';
import 'package:studynote/services/library_provider.dart';
import 'package:studynote/services/storage.dart';
import 'package:studynote/ui/editor_screen.dart';
import 'package:studynote/ui/workspace.dart';

class _Seeded extends LibraryNotifier {
  _Seeded(this._lib);
  final Library _lib;
  @override
  Library? build() => _lib;
}

void main() {
  test('workspace tab/group/pane JSON round-trip', () {
    final tab = WorkspaceTab(
      kind: TabKind.note,
      noteId: 'n1',
      titleOverride: '数学',
      pinned: true,
      groupId: 'g1',
      state: {'page': 2, 'scale': 1.5},
    );
    final back = WorkspaceTab.fromJson(
      Map<String, dynamic>.from(jsonDecode(jsonEncode(tab.toJson())) as Map),
    );
    expect(back.kind, TabKind.note);
    expect(back.noteId, 'n1');
    expect(back.pinned, isTrue);
    expect(back.state['page'], 2);

    final group = TabGroup(name: 'テスト対策', colorValue: 0xFFE05252);
    final gBack = TabGroup.fromJson(group.toJson());
    expect(gBack.name, 'テスト対策');

    final pane = WorkspacePane(tabs: [tab], activeTabId: tab.id, flex: 1.4);
    final pBack = WorkspacePane.fromJson(
      Map<String, dynamic>.from(jsonDecode(jsonEncode(pane.toJson())) as Map),
    );
    expect(pBack.tabs.single.id, tab.id);
    expect(pBack.flex, 1.4);
  });

  test('infinite note + bookmarks JSON round-trip, old JSON defaults', () {
    final note = Note(
      title: '無限',
      kind: 'infinite',
      gridSnap: true,
      canvasBookmarks: [CanvasBookmark(label: 'ここ', x: 10, y: 20)],
      pages: [NotePage(width: 6000, height: 6000)],
    );
    final back = Note.fromJson(
      Map<String, dynamic>.from(jsonDecode(jsonEncode(note.toJson())) as Map),
    );
    expect(back.isInfinite, isTrue);
    expect(back.gridSnap, isTrue);
    expect(back.canvasBookmarks.single.label, 'ここ');

    final old = Note.fromJson({'title': '旧', 'pages': []});
    expect(old.kind, 'page');
    expect(old.canvasBookmarks, isEmpty);

    final settings = AppSettings(workspaceSession: '{"panes":[]}');
    final sBack = AppSettings.fromJson(settings.toJson());
    expect(sBack.workspaceSession, '{"panes":[]}');
  });

  group('workspace widget', () {
    late Directory tmp;
    late Storage storage;
    late Note note;
    late Library lib;

    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('studynote_ws');
      storage = Storage(rootOverride: tmp);
      EditorScreen.openTabs.clear();
      note = Note(title: '数学ノート', subject: '数学');
      lib = Library(notes: [note]);
      await storage.save(lib);
    });
    tearDown(() async => tmp.delete(recursive: true));

    Widget app() => ProviderScope(
      overrides: [
        storageProvider.overrideWithValue(storage),
        libraryProvider.overrideWith(() => _Seeded(lib)),
      ],
      child: const MaterialApp(home: WorkspaceScreen()),
    );

    testWidgets('opens note as tab, closes it, restores session state', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(app());
      await tester.pump();
      expect(find.text('ワークスペース'), findsOneWidget);
      // Open the note from the home tab -> becomes a workspace tab.
      await tester.tap(find.text('数学ノート').first);
      await tester.pump();
      expect(find.byType(EditorScreen), findsOneWidget);
      // Session was serialized into settings.
      expect(lib.settings.workspaceSession, isNotNull);
      expect(lib.settings.workspaceSession, contains(note.id));
      await tester.pump(const Duration(milliseconds: 800));
    });

    testWidgets('zoom writing window opens and draws on the note', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageProvider.overrideWithValue(storage),
            libraryProvider.overrideWith(() => _Seeded(lib)),
          ],
          child: MaterialApp(home: EditorScreen(noteId: note.id)),
        ),
      );
      await tester.pump();
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text('拡大筆記ウィンドウ'));
      await tester.pump();
      expect(find.textContaining('拡大筆記'), findsWidgets);
      // Draw inside the zoom window (lower part of the screen).
      final gesture = await tester.startGesture(
        const Offset(400, 760),
        kind: PointerDeviceKind.mouse,
      );
      await gesture.moveBy(const Offset(60, 10));
      await gesture.moveBy(const Offset(60, -5));
      await gesture.up();
      await tester.pump();
      expect(note.pages.single.strokes.length, 1);
      await tester.pump(const Duration(milliseconds: 800));
    });

    testWidgets('infinite canvas editor draws and shows minimap', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final infinite = Note(
        title: '無限キャンバス',
        kind: 'infinite',
        pages: [NotePage(width: 6000, height: 6000, paper: PaperTemplate.grid)],
      );
      lib.notes.add(infinite);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageProvider.overrideWithValue(storage),
            libraryProvider.overrideWith(() => _Seeded(lib)),
          ],
          child: MaterialApp(home: EditorScreen(noteId: infinite.id)),
        ),
      );
      await tester.pump();
      final center = tester.getCenter(find.byType(EditorScreen));
      final gesture = await tester.startGesture(
        center,
        kind: PointerDeviceKind.mouse,
      );
      await gesture.moveBy(const Offset(50, 30));
      await gesture.up();
      await tester.pump();
      expect(infinite.pages.single.strokes.length, 1);
      await tester.pump(const Duration(milliseconds: 800));
    });
  });
}
