import 'package:file_picker/file_picker.dart';

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../services/library_provider.dart';
import '../services/pdf_service.dart';
import 'alarm_screen.dart';
import 'chatgpt_screen.dart';
import 'analytics_screen.dart';
import 'color_palette.dart';
import 'cover_design.dart';
import 'editor_screen.dart';
import 'exam_screen.dart';
import 'recording_screen.dart';
import 'flashcards_screen.dart';
import 'problem_screen.dart';
import 'lock_screen.dart';
import 'new_note_screen.dart';
import 'print_pdf_screen.dart';
import 'settings_screen.dart';
import 'theme.dart';
import 'timer_screen.dart';
import 'tools_screen.dart';

enum _Filter { all, recent, favorites, trash }

enum _Sort { updated, created, title }

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key, this.onOpenNote});

  /// When set (workspace tabs), notes open as tabs instead of routes.
  final void Function(String noteId)? onOpenNote;
  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _tab = 0;
  _Filter _filter = _Filter.all;
  _Sort _sort = _Sort.updated;
  String? _subject;
  String? _folderId;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final lib = ref.watch(libraryProvider);
    if (lib == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final wide = MediaQuery.sizeOf(context).width >= 600;
    final pages = [
      _notesPage(lib, wide),
      const FlashcardsScreen(),
      const TimerScreen(),
      const AlarmScreen(),
      const RecordingScreen(),
      const ExamScreen(),
      const AnalyticsScreen(),
      const ProblemScreen(),
      const ChatGptScreen(),
      ToolsScreen(onOpenTab: (i) => setState(() => _tab = i)),
      const SettingsScreen(),
    ];
    final bg = lib.settings.bgImagePath;
    final content = wide
        ? Row(
            children: [
              // 10 destinations can overflow short windows; let the
              // rail scroll instead of clipping.
              LayoutBuilder(
                builder: (ctx, constraints) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: IntrinsicHeight(
                      child: NavigationRail(
                        selectedIndex: _tab,
                        onDestinationSelected: (i) => setState(() => _tab = i),
                        labelType: NavigationRailLabelType.all,
                        leading: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: ShaderMask(
                            shaderCallback: (r) =>
                                themeById(lib.settings.themeId).linearGradient
                                    .createShader(r),
                            child: const Text(
                              'StudyNotes',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                        destinations: const [
                          NavigationRailDestination(
                            icon: Icon(Icons.book_outlined),
                            label: Text('ノート'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.style_outlined),
                            label: Text('暗記カード'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.timer_outlined),
                            label: Text('学習タイマー'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.alarm_outlined),
                            label: Text('アラーム'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.mic_outlined),
                            label: Text('録音'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.calendar_month_outlined),
                            label: Text('カレンダー'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.insights_outlined),
                            label: Text('分析'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.quiz_outlined),
                            label: Text('問題・復習'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.chat_bubble_outline),
                            label: Text('ChatGPT'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.build_outlined),
                            label: Text('ツール'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.settings_outlined),
                            label: Text('設定'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const VerticalDivider(width: 1),
              Expanded(child: pages[_tab]),
            ],
          )
        : pages[_tab];
    return Scaffold(
      body: bg == null || !File(bg).existsSync()
          ? content
          : Stack(
              fit: StackFit.expand,
              children: [
                Image.file(File(bg), fit: BoxFit.cover),
                Container(
                  color: Theme.of(context).scaffoldBackgroundColor.withValues(
                    alpha: 1 - lib.settings.bgOpacity.clamp(0.0, 0.9),
                  ),
                ),
                Theme(
                  data: Theme.of(context)
                      .copyWith(scaffoldBackgroundColor: Colors.transparent),
                  child: content,
                ),
              ],
            ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.book_outlined),
                  label: 'ノート',
                ),
                NavigationDestination(
                  icon: Icon(Icons.style_outlined),
                  label: '暗記',
                ),
                NavigationDestination(
                  icon: Icon(Icons.timer_outlined),
                  label: 'タイマー',
                ),
                NavigationDestination(
                  icon: Icon(Icons.alarm_outlined),
                  label: 'アラーム',
                ),
                NavigationDestination(
                  icon: Icon(Icons.mic_outlined),
                  label: '録音',
                ),
                NavigationDestination(
                  icon: Icon(Icons.calendar_month_outlined),
                  label: 'カレンダー',
                ),
                NavigationDestination(
                  icon: Icon(Icons.insights_outlined),
                  label: '分析',
                ),
                NavigationDestination(
                  icon: Icon(Icons.quiz_outlined),
                  label: '問題',
                ),
                NavigationDestination(
                  icon: Icon(Icons.chat_bubble_outline),
                  label: 'ChatGPT',
                ),
                NavigationDestination(
                  icon: Icon(Icons.build_outlined),
                  label: 'ツール',
                ),
                NavigationDestination(
                  icon: Icon(Icons.settings_outlined),
                  label: '設定',
                ),
              ],
            ),
      floatingActionButton: _tab == 0
          ? FloatingActionButton.extended(
              onPressed: _newNoteMenu,
              icon: const Icon(Icons.add),
              label: const Text('新規'),
            )
          : null,
    );
  }

  Widget _notesPage(Library lib, bool wide) {
    final notes = _visibleNotes(lib);
    final content = Column(
      children: [
        AppBar(
          title: const Text('ノート'),
          actions: [
            if (!wide)
              IconButton(
                tooltip: 'ゴミ箱',
                icon: Icon(
                  Icons.delete_outline,
                  color: _filter == _Filter.trash
                      ? Theme.of(context).colorScheme.primary
                      : null,
                ),
                onPressed: () => setState(
                  () => _filter = _filter == _Filter.trash
                      ? _Filter.all
                      : _Filter.trash,
                ),
              ),
            PopupMenuButton<_Sort>(
              tooltip: '並べ替え',
              initialValue: _sort,
              onSelected: (s) => setState(() => _sort = s),
              itemBuilder: (_) => const [
                PopupMenuItem(value: _Sort.updated, child: Text('更新順')),
                PopupMenuItem(value: _Sort.created, child: Text('作成順')),
                PopupMenuItem(value: _Sort.title, child: Text('名前順')),
              ],
              icon: const Icon(Icons.sort),
            ),
          ],
        ),
        _greetingBanner(lib),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: SearchBar(
            hintText: 'ノート・暗記カード・録音を検索',
            leading: const Icon(Icons.search),
            onChanged: (v) => setState(() => _query = v.trim()),
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              for (final f in [_Filter.all, _Filter.recent])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(switch (f) {
                      _Filter.all => 'すべて',
                      _Filter.recent => '最近使った',
                      _Filter.favorites => 'お気に入り',
                      _Filter.trash => 'ゴミ箱',
                    }),
                    selected: _filter == f,
                    onSelected: (_) => setState(() => _filter = f),
                  ),
                ),
              for (final f in lib.folders)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: GestureDetector(
                    onLongPress: () => _folderMenu(f),
                    child: ChoiceChip(
                      avatar: Icon(
                        f.locked ? Icons.lock : Icons.folder,
                        size: 16,
                        color: Color(f.colorValue),
                      ),
                      label: Text('${f.parentId == null ? '' : '└ '}${f.name}'),
                      selected: _folderId == f.id,
                      onSelected: (_) async {
                        if (f.locked && _folderId != f.id) {
                          if (!await verifyPinDialog(
                            context,
                            ref,
                            title: 'フォルダのロック解除',
                          )) {
                            return;
                          }
                        }
                        if (mounted) setState(() => _folderId = f.id);
                      },
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ActionChip(
                  avatar: const Icon(
                    Icons.create_new_folder_outlined,
                    size: 16,
                  ),
                  label: const Text('フォルダを作成'),
                  onPressed: () => _createFolder(null),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _query.isNotEmpty
              ? _searchResults(lib, notes, wide)
              : notes.isEmpty
              ? _emptyState()
              : GridView.builder(
                  padding: const EdgeInsets.all(16),
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: wide ? 240 : 200,
                    mainAxisExtent: 190,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                  ),
                  itemCount: notes.length,
                  itemBuilder: (ctx, i) => _noteCard(notes[i]),
                ),
        ),
      ],
    );

    return content;
  }

  Widget _greetingBanner(Library lib) {
    final now = DateTime.now();
    final greeting = now.hour < 11
        ? 'おはよう！今日もがんばろう'
        : now.hour < 17
        ? 'こんにちは！集中していこう'
        : 'こんばんは！復習の時間だよ';
    final active = lib.notes.where((n) => !n.trashed).length;
    final preset = themeById(lib.settings.themeId);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        gradient: preset.linearGradient,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: preset.seed.withValues(alpha: 0.35),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  greeting,
                  style: const TextStyle(
                    color: Color(0xFF3A3340),
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${now.month}月${now.day}日 ・ ノート $active 冊',
                  style: TextStyle(
                    color: const Color(0xFF3A3340).withValues(alpha: 0.75),
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          const Icon(Icons.auto_stories, color: Color(0xFF3A3340), size: 40),
        ],
      ),
    );
  }

  Widget _sidebar(Library lib) {
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 12),
      children: [
        ListTile(
          leading: const Icon(Icons.folder_open_outlined),
          title: const Text('すべてのノート'),
          selected: _folderId == null,
          onTap: () => setState(() => _folderId = null),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(
            'フォルダ',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ),
        for (final f in lib.folders.where((f) => f.parentId == null))
          ..._folderTiles(lib, f, 0),
        ListTile(
          leading: const Icon(Icons.create_new_folder_outlined),
          title: const Text('フォルダを作成'),
          onTap: () => _createFolder(null),
        ),
      ],
    );
  }

  List<Widget> _folderTiles(Library lib, Folder folder, int depth) {
    final count = lib.notes
        .where((n) => n.folderId == folder.id && !n.trashed)
        .length;
    return [
      ListTile(
        contentPadding: EdgeInsets.only(left: 16 + depth * 18.0, right: 8),
        leading: Icon(Icons.folder, color: Color(folder.colorValue)),
        title: Text(folder.name, overflow: TextOverflow.ellipsis),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (folder.locked)
              const Icon(Icons.lock, size: 16, color: Colors.grey),
            Text('$count', style: const TextStyle(color: Colors.grey)),
          ],
        ),
        selected: _folderId == folder.id,
        onTap: () async {
          if (folder.locked && _folderId != folder.id) {
            if (!await verifyPinDialog(context, ref, title: 'フォルダのロック解除')) {
              return;
            }
          }
          if (mounted) setState(() => _folderId = folder.id);
        },
        onLongPress: () => _folderMenu(folder),
      ),
      for (final child in lib.folders.where((f) => f.parentId == folder.id))
        ..._folderTiles(lib, child, depth + 1),
    ];
  }

  List<Note> _visibleNotes(Library lib) {
    var notes = lib.notes.where((n) {
      if (_filter == _Filter.trash) return n.trashed;
      if (n.trashed) return false;
      if (_filter == _Filter.favorites && !n.favorite) return false;
      if (_folderId != null && n.folderId != _folderId) return false;
      if (_subject != null && n.subject != _subject) return false;
      if (_query.isNotEmpty) {
        final q = _query.toLowerCase();
        final inText = n.pages.any(
          (p) =>
              p.texts.any((t) => t.text.toLowerCase().contains(q)) ||
              p.pdfText.toLowerCase().contains(q) ||
              p.manuscriptText.toLowerCase().contains(q),
        );
        final hit =
            n.title.toLowerCase().contains(q) ||
            n.subject.contains(_query) ||
            n.tags.any((t) => t.toLowerCase().contains(q)) ||
            inText;
        if (!hit) return false;
      }
      return true;
    }).toList();
    switch (_sort) {
      case _Sort.updated:
        notes.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      case _Sort.created:
        notes.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      case _Sort.title:
        notes.sort((a, b) => a.title.compareTo(b.title));
    }
    if (_filter == _Filter.recent) notes = notes.take(20).toList();
    return notes;
  }

  /// Flashcards matching the query in front/back/subject/deck (単元).
  List<Flashcard> _cardHits(Library lib) {
    final q = _query.toLowerCase();
    return lib.cards
        .where(
          (c) =>
              c.front.toLowerCase().contains(q) ||
              c.back.toLowerCase().contains(q) ||
              c.subject.toLowerCase().contains(q) ||
              c.deck.toLowerCase().contains(q),
        )
        .toList();
  }

  /// Recordings matching the query in title.
  List<Recording> _recordingHits(Library lib) {
    final q = _query.toLowerCase();
    return lib.recordings
        .where((r) => r.title.toLowerCase().contains(q))
        .toList();
  }

  Widget _sectionHeader(String title, int count) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Row(
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(width: 8),
          Text('$count 件', style: const TextStyle(color: Colors.grey)),
        ],
      ),
    );
  }

  Widget _noHits() {
    return const Padding(
      padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Text('一致するものはありません', style: TextStyle(color: Colors.grey)),
    );
  }

  /// Cross-search results: notes, flashcards and recordings, shown as
  /// sections while a query is entered. Card/recording taps jump to
  /// their tab (暗記カード = 1, 録音 = 3).
  Widget _searchResults(Library lib, List<Note> notes, bool wide) {
    final cards = _cardHits(lib);
    final recordings = _recordingHits(lib);
    return ListView(
      padding: const EdgeInsets.only(bottom: 88),
      children: [
        _sectionHeader('ノート', notes.length),
        if (notes.isEmpty)
          _noHits()
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: wide ? 240 : 200,
              mainAxisExtent: 190,
              crossAxisSpacing: 14,
              mainAxisSpacing: 14,
            ),
            itemCount: notes.length,
            itemBuilder: (ctx, i) => _noteCard(notes[i]),
          ),
        _sectionHeader('暗記カード', cards.length),
        if (cards.isEmpty)
          _noHits()
        else
          for (final c in cards.take(50))
            Card(
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: ListTile(
                leading: Icon(
                  Icons.style_outlined,
                  color: Color(subjectColors[c.subject] ?? 0xFF8A93A6),
                ),
                title: Text(
                  c.front,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${c.back} ・ ${c.subject} / ${c.deck}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => setState(() => _tab = 1),
              ),
            ),
        _sectionHeader('録音', recordings.length),
        if (recordings.isEmpty)
          _noHits()
        else
          for (final r in recordings.take(50))
            Card(
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: ListTile(
                leading: const Icon(Icons.mic_outlined),
                title: Text(
                  r.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  _recordingSubtitle(r),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => setState(() => _tab = 4),
              ),
            ),
      ],
    );
  }

  String _recordingSubtitle(Recording r) =>
      '${r.createdAt.month}/${r.createdAt.day} ・ タイトルに一致';

  Widget _emptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.menu_book_outlined, size: 64, color: Colors.grey.shade400),
          const SizedBox(height: 12),
          Text(
            _filter == _Filter.trash
                ? 'ゴミ箱は空です'
                : 'ノートがまだありません\n右下の「新規」からノート作成やPDF取り込みができます',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _noteCard(Note note) {
    final date =
        '${note.updatedAt.month}/${note.updatedAt.day} ${note.updatedAt.hour}:${note.updatedAt.minute.toString().padLeft(2, '0')}';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: note.trashed
            ? null
            : () async {
                if (note.locked) {
                  if (!await verifyPinDialog(
                    context,
                    ref,
                    title: 'ノートのロック解除',
                  )) {
                    return;
                  }
                }
                if (!mounted) return;
                if (widget.onOpenNote != null) {
                  widget.onOpenNote!(note.id);
                } else {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => EditorScreen(noteId: note.id),
                    ),
                  );
                }
              },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 84,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CoverDesign(
                    style: note.coverStyle,
                    colorValue: note.colorValue,
                  ),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              note.isPdfNote
                                  ? Icons.picture_as_pdf
                                  : Icons.edit_note,
                              color: Colors.white,
                              size: 28,
                            ),
                            if (note.locked) ...[
                              const SizedBox(width: 6),
                              const Icon(
                                Icons.lock,
                                color: Colors.white,
                                size: 20,
                              ),
                            ],
                          ],
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.28),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            note.subject,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 4, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      note.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      note.favorite ? Icons.star : Icons.star_border,
                      color: note.favorite ? const Color(0xFFE8A93B) : null,
                      size: 20,
                    ),
                    onPressed: () => ref
                        .read(libraryProvider.notifier)
                        .mutate((_) => note.favorite = !note.favorite),
                  ),
                  PopupMenuButton<String>(
                    onSelected: (a) => _noteAction(note, a),
                    itemBuilder: (_) => note.trashed
                        ? const [
                            PopupMenuItem(value: 'restore', child: Text('復元')),
                            PopupMenuItem(
                              value: 'deleteForever',
                              child: Text('完全に削除'),
                            ),
                          ]
                        : [
                            const PopupMenuItem(
                              value: 'rename',
                              child: Text('名前を変更'),
                            ),
                            const PopupMenuItem(
                              value: 'duplicate',
                              child: Text('複製'),
                            ),
                            const PopupMenuItem(
                              value: 'tags',
                              child: Text('タグ・教科・色'),
                            ),
                            const PopupMenuItem(
                              value: 'folder',
                              child: Text('フォルダへ移動'),
                            ),
                            PopupMenuItem(
                              value: 'lock',
                              child: Text(note.locked ? 'ロックを解除' : 'ロックする'),
                            ),
                            const PopupMenuItem(
                              value: 'trash',
                              child: Text('ゴミ箱へ'),
                            ),
                          ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
              child: Text(
                '${note.pages.length}ページ ・ $date'
                '${note.tags.isEmpty ? '' : ' ・ ${note.tags.map((t) => '#$t').join(' ')}'}',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _noteAction(Note note, String action) async {
    final notifier = ref.read(libraryProvider.notifier);
    switch (action) {
      case 'restore':
        notifier.mutate((_) => note.trashed = false);
      case 'deleteForever':
        final ok = await _confirm('完全に削除しますか？', '「${note.title}」は元に戻せません。');
        if (ok) notifier.mutate((lib) => lib.notes.remove(note));
      case 'trash':
        notifier.mutate((_) => note.trashed = true);
      case 'duplicate':
        notifier.mutate((lib) => lib.notes.insert(0, note.duplicate()));
      case 'rename':
        final name = await _textDialog('名前を変更', note.title);
        if (name != null && name.trim().isNotEmpty) {
          notifier.mutate((_) => note.title = name.trim());
        }
      case 'tags':
        await _editNoteMeta(note);
      case 'folder':
        await _moveToFolder(note);
      case 'lock':
        if (note.locked) {
          if (await verifyPinDialog(context, ref, title: 'ロックを外す')) {
            notifier.mutate((_) => note.locked = false);
          }
        } else if (await ensurePinSet(context, ref)) {
          notifier.mutate((_) => note.locked = true);
        }
    }
  }

  Future<bool> _confirm(String title, String body) async {
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(title),
            content: Text(body),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('キャンセル'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('OK'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<String?> _textDialog(
    String title,
    String initial, {
    bool subjectSuggestions = false,
  }) async {
    final c = TextEditingController(text: initial);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(controller: c, autofocus: true),
              if (subjectSuggestions) ...[
                const SizedBox(height: 12),
                const Text(
                  'おすすめの教科名',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final subj in subjectColors.keys)
                      ActionChip(
                        label: Text(subj),
                        onPressed: () => setLocal(() => c.text = subj),
                      ),
                  ],
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('キャンセル'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    return ok == true ? c.text : null;
  }

  Future<void> _editNoteMeta(Note note) async {
    final tags = TextEditingController(text: note.tags.join(', '));
    var subject = note.subject;
    var color = note.colorValue;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('タグ・教科・表紙の色'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: subjectColors.containsKey(subject)
                    ? subject
                    : 'その他',
                decoration: const InputDecoration(labelText: '教科'),
                items: subjectColors.keys
                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                    .toList(),
                onChanged: (v) => setLocal(() => subject = v ?? subject),
              ),
              TextField(
                controller: tags,
                decoration: const InputDecoration(
                  labelText: 'タグ（カンマ区切り）',
                  hintText: '期末, 重要',
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  for (final c in subjectColors.values.toSet())
                    GestureDetector(
                      onTap: () => setLocal(() => color = c),
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: Color(c),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: color == c
                                ? Theme.of(ctx).colorScheme.primary
                                : Colors.transparent,
                            width: 3,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('キャンセル'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      ref.read(libraryProvider.notifier).mutate((_) {
        note
          ..subject = subject
          ..colorValue = color
          ..tags = tags.text
              .split(',')
              .map((t) => t.trim())
              .where((t) => t.isNotEmpty)
              .toList();
      });
    }
  }

  Future<void> _moveToFolder(Note note) async {
    final lib = ref.read(libraryProvider)!;
    final target = await showModalBottomSheet<String?>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.folder_open_outlined),
              title: const Text('フォルダなし'),
              onTap: () => Navigator.pop(ctx, ''),
            ),
            for (final f in lib.folders)
              ListTile(
                leading: Icon(Icons.folder, color: Color(f.colorValue)),
                title: Text(f.name),
                onTap: () => Navigator.pop(ctx, f.id),
              ),
          ],
        ),
      ),
    );
    if (target != null) {
      ref
          .read(libraryProvider.notifier)
          .mutate((_) => note.folderId = target.isEmpty ? null : target);
    }
  }

  Future<void> _createFolder(String? parentId) async {
    final name = await _textDialog('フォルダを作成', '', subjectSuggestions: true);
    if (name == null || name.trim().isEmpty) return;
    ref.read(libraryProvider.notifier).mutate((lib) {
      lib.folders.add(Folder(name: name.trim(), parentId: parentId));
    });
  }

  Future<int?> _pickColor(int current) =>
      showColorPalette(context, title: 'フォルダの色', current: current);

  Future<void> _folderMenu(Folder folder) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.drive_file_rename_outline),
              title: const Text('名前を変更'),
              onTap: () => Navigator.pop(ctx, 'rename'),
            ),
            ListTile(
              leading: const Icon(Icons.palette_outlined),
              title: const Text('色を変更'),
              onTap: () => Navigator.pop(ctx, 'color'),
            ),
            ListTile(
              leading: const Icon(Icons.create_new_folder_outlined),
              title: const Text('フォルダの中にフォルダを作成'),
              onTap: () => Navigator.pop(ctx, 'sub'),
            ),
            ListTile(
              leading: Icon(folder.locked ? Icons.lock_open : Icons.lock),
              title: Text(folder.locked ? 'ロックを解除' : 'ロックする'),
              onTap: () => Navigator.pop(ctx, 'lock'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('フォルダを削除（ノートは残ります）'),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
          ],
        ),
      ),
    );
    final notifier = ref.read(libraryProvider.notifier);
    if (action == 'rename') {
      final name = await _textDialog('フォルダ名', folder.name);
      if (name != null && name.trim().isNotEmpty) {
        notifier.mutate((_) => folder.name = name.trim());
      }
    } else if (action == 'color') {
      final picked = await _pickColor(folder.colorValue);
      if (picked != null) {
        notifier.mutate((_) => folder.colorValue = picked);
      }
    } else if (action == 'sub') {
      await _createFolder(folder.id);
    } else if (action == 'lock') {
      if (!mounted) return;
      if (folder.locked) {
        if (await verifyPinDialog(context, ref, title: 'ロックを外す')) {
          notifier.mutate((_) => folder.locked = false);
        }
      } else if (await ensurePinSet(context, ref)) {
        notifier.mutate((_) => folder.locked = true);
      }
    } else if (action == 'delete') {
      notifier.mutate((lib) {
        for (final n in lib.notes) {
          if (n.folderId == folder.id) n.folderId = folder.parentId;
        }
        for (final f in lib.folders) {
          if (f.parentId == folder.id) f.parentId = folder.parentId;
        }
        lib.folders.remove(folder);
      });
      if (_folderId == folder.id) setState(() => _folderId = null);
    }
  }

  Future<void> _newNoteMenu() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.note_add_outlined),
              title: const Text('新しいノート'),
              subtitle: const Text('用紙・フォルダを選んで作成'),
              onTap: () => Navigator.pop(ctx, 'note'),
            ),
            ListTile(
              leading: const Icon(Icons.picture_as_pdf_outlined),
              title: const Text('PDF教材を取り込む'),
              subtitle: const Text('右側に余白を追加して書き込めます'),
              onTap: () => Navigator.pop(ctx, 'pdf'),
            ),
            ListTile(
              leading: const Icon(Icons.document_scanner_outlined),
              title: const Text('プリントをPDF化'),
              subtitle: const Text('写真を撮ってPDFにし、余白ノートとして取り込めます'),
              onTap: () => Navigator.pop(ctx, 'print'),
            ),
            ListTile(
              leading: const Icon(Icons.create_new_folder_outlined),
              title: const Text('フォルダを作成'),
              onTap: () => Navigator.pop(ctx, 'folder'),
            ),
          ],
        ),
      ),
    );
    if (action == 'note') {
      await _createNote();
    } else if (action == 'pdf') {
      await _importPdf();
    } else if (action == 'print') {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              PrintPdfScreen(folderId: _folderId, onCreated: widget.onOpenNote),
        ),
      );
    } else if (action == 'folder') {
      await _createFolder(_folderId);
    }
  }

  Future<void> _createNote() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            NewNoteScreen(folderId: _folderId, onCreated: widget.onOpenNote),
      ),
    );
  }

  Future<void> _importPdf() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (files.isEmpty) return;
    final picked = files.first;
    if (picked.path == null) return;
    if (!mounted) return;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(),
            SizedBox(width: 16),
            Text('PDFを取り込み中…'),
          ],
        ),
      ),
    );
    try {
      final note = await PdfService.importPdf(
        ref.read(storageProvider),
        picked.path!,
        picked.name,
        folderId: _folderId,
      );
      ref
          .read(libraryProvider.notifier)
          .mutate((lib) => lib.notes.insert(0, note));
      if (mounted) Navigator.pop(context);
      if (mounted) {
        if (widget.onOpenNote != null) {
          widget.onOpenNote!(note.id);
        } else {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => EditorScreen(noteId: note.id)),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('PDFの取り込みに失敗しました: $e')));
      }
    }
  }
}
