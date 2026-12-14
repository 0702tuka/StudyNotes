import 'package:file_picker/file_picker.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../services/library_provider.dart';
import '../services/pdf_service.dart';
import 'alarm_screen.dart';
import 'chatgpt_screen.dart';
import 'command_palette.dart';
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
import 'workbook_screen.dart';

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
      const WorkbookScreen(),
      const ChatGptScreen(),
      ToolsScreen(onOpenTab: (i) => setState(() => _tab = i)),
      const SettingsScreen(),
    ];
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
                                resolveTheme(lib.settings).linearGradient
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
                            icon: Icon(Icons.menu_book_outlined),
                            label: Text('問題集'),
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
    // Phone: five destinations only; the rest live under その他.
    const phoneTabs = [0, 1, 5, 10];
    final phoneIndex = phoneTabs.indexOf(_tab);
    return Scaffold(
      body: content,
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: phoneIndex >= 0 ? phoneIndex : 4,
              onDestinationSelected: (i) {
                if (i < phoneTabs.length) {
                  setState(() => _tab = phoneTabs[i]);
                } else {
                  _moreTabsSheet();
                }
              },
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
                  icon: Icon(Icons.calendar_month_outlined),
                  label: 'カレンダー',
                ),
                NavigationDestination(
                  icon: Icon(Icons.build_outlined),
                  label: 'ツール',
                ),
                NavigationDestination(
                  icon: Icon(Icons.more_horiz),
                  label: 'その他',
                ),
              ],
            ),
    );
  }

  Future<void> _moreTabsSheet() async {
    final choice = await showModalBottomSheet<int>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (index, icon, label) in const [
              (2, Icons.timer_outlined, '学習タイマー'),
              (3, Icons.alarm_outlined, 'アラーム'),
              (4, Icons.mic_outlined, '録音'),
              (6, Icons.insights_outlined, '分析'),
              (7, Icons.quiz_outlined, '問題・復習'),
              (8, Icons.menu_book_outlined, '問題集'),
              (9, Icons.chat_bubble_outline, 'ChatGPT'),
              (11, Icons.settings_outlined, '設定'),
            ])
              ListTile(
                leading: Icon(icon),
                title: Text(label),
                selected: _tab == index,
                onTap: () => Navigator.pop(ctx, index),
              ),
          ],
        ),
      ),
    );
    if (choice != null && mounted) setState(() => _tab = choice);
  }

  /// Command palette (Ctrl+K) actions mapped to home tabs / note opening.
  void _commandAction(String action) {
    if (action.startsWith('note:')) {
      final id = action.substring(5);
      final lib = ref.read(libraryProvider);
      final note = lib?.notes.where((n) => n.id == id).firstOrNull;
      if (note != null) _openNote(note);
      return;
    }
    const tabIndex = {
      'home': 0,
      'flashcards': 1,
      'timer': 2,
      'alarm': 3,
      'recording': 4,
      'calendar': 5,
      'analytics': 6,
      'problems': 7,
      'workbook': 8,
      'chatgpt': 9,
      'tools': 10,
      'settings': 11,
    };
    final index = tabIndex[action.substring(4)];
    if (index != null) setState(() => _tab = index);
  }

  Future<void> _openNote(Note note) async {
    if (note.locked) {
      if (!await verifyPinDialog(context, ref, title: 'ノートのロック解除')) {
        return;
      }
    }
    if (!mounted) return;
    if (widget.onOpenNote != null) {
      widget.onOpenNote!(note.id);
    } else {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => EditorScreen(noteId: note.id)),
      );
    }
  }

  Widget _notesPage(Library lib, bool wide) {
    final notes = _visibleNotes(lib);
    final searching = _query.isNotEmpty;
    final browsing = !searching && _filter == _Filter.all && _folderId == null;
    return Column(
      children: [
        AppBar(
          title: const Text('ノート'),
          actions: [
            IconButton(
              tooltip: 'コマンド検索 (Ctrl+K)',
              icon: const Icon(Icons.search),
              onPressed: () =>
                  showCommandPalette(context, onAction: _commandAction),
            ),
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
            Padding(
              padding: const EdgeInsets.only(right: 12, left: 4),
              child: FilledButton.icon(
                onPressed: _newNoteMenu,
                icon: const Icon(Icons.add),
                label: const Text('新規'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 26,
                    vertical: 16,
                  ),
                  textStyle: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
        Expanded(
          child: searching
              ? _searchResults(lib, notes, wide)
              : CustomScrollView(
                  slivers: [
                    if (browsing) ...[
                      SliverToBoxAdapter(child: _recentSection(lib)),
                      SliverToBoxAdapter(child: _todayCard(lib)),
                      SliverToBoxAdapter(child: _folderSection(lib)),
                    ],
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                        child: SearchBar(
                          hintText: 'ノート・暗記カード・録音を検索',
                          leading: const Icon(Icons.search),
                          onChanged: (v) => setState(() => _query = v.trim()),
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(child: _filterChips(lib, wide)),
                    if (notes.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: _emptyState(),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        sliver: SliverGrid.builder(
                          gridDelegate:
                              SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: wide ? 250 : 210,
                                mainAxisExtent: 228,
                                crossAxisSpacing: 14,
                                mainAxisSpacing: 14,
                              ),
                          itemCount: notes.length,
                          itemBuilder: (ctx, i) => _noteCard(notes[i]),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _sectionTitle(String title, {Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Row(
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const Spacer(),
          ?trailing,
        ],
      ),
    );
  }

  /// 最近開いたノート: horizontal shelf at the very top of the desk.
  Widget _recentSection(Library lib) {
    final recent = lib.notes.where((n) => !n.trashed).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    if (recent.isEmpty) return const SizedBox.shrink();
    final stamps = lib.settings.customStamps;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('最近開いたノート'),
        SizedBox(
          height: 142,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: recent.take(10).length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (ctx, i) {
              final note = recent[i];
              return SizedBox(
                width: 168,
                child: Card(
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _openNote(note),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          height: 66,
                          width: double.infinity,
                          child: CoverDesign.forNote(note, stamps: stamps),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                          child: Text(
                            note.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
                          child: SubjectChip(
                            subject: note.subject,
                            compact: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  /// 今日の勉強カード: greeting + study time / due cards / next exam.
  Widget _todayCard(Library lib) {
    final now = DateTime.now();
    final greeting = now.hour < 11
        ? 'おはよう！今日もがんばろう'
        : now.hour < 17
        ? 'こんにちは！集中していこう'
        : 'こんばんは！復習の時間だよ';
    final today = DateTime(now.year, now.month, now.day);
    final todaySeconds = lib.sessions
        .where((s) => !s.startedAt.isBefore(today))
        .fold(0, (a, s) => a + s.seconds);
    final due = lib.cards.where((c) => !c.dueAt.isAfter(now)).length;
    final nextExam = lib.exams.where((e) => e.daysLeft >= 0).toList()
      ..sort((a, b) => a.daysLeft.compareTo(b.daysLeft));
    final theme = resolveTheme(lib.settings);
    final tokens = StudyTokens.of(context);
    final ink = inkColor(theme.seed);
    Widget stat(IconData icon, String value, String label, int tab) {
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(tokens.cardRadius * 0.7),
          onTap: () => setState(() => _tab = tab),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                Icon(icon, color: ink.withValues(alpha: 0.75), size: 20),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    color: ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  label,
                  style: TextStyle(
                    color: ink.withValues(alpha: 0.7),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 18, 16, 4),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      decoration: BoxDecoration(
        gradient: theme.linearGradient,
        borderRadius: BorderRadius.circular(tokens.cardRadius),
        boxShadow: tokens.softShadow(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      greeting,
                      style: TextStyle(
                        color: ink,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${now.month}月${now.day}日 ・ ノート ${lib.notes.where((n) => !n.trashed).length} 冊',
                      style: TextStyle(
                        color: ink.withValues(alpha: 0.72),
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.auto_stories, color: ink, size: 38),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              stat(Icons.timer_outlined, '${todaySeconds ~/ 60}分', '今日の勉強', 2),
              stat(Icons.style_outlined, '$due枚', '暗記の期限', 1),
              stat(
                Icons.event_outlined,
                nextExam.isEmpty ? 'なし' : 'あと${nextExam.first.daysLeft}日',
                nextExam.isEmpty ? '近いテスト' : nextExam.first.title,
                5,
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 教科フォルダ: color dot + name + note count cards.
  Widget _folderSection(Library lib) {
    if (lib.folders.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(
            '教科フォルダ',
            trailing: TextButton.icon(
              onPressed: () => _createFolder(null),
              icon: const Icon(Icons.create_new_folder_outlined, size: 18),
              label: const Text('作る'),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Text(
              '数学・英語などのフォルダを作ると、ノートを教科ごとに整理できます',
              style: TextStyle(fontSize: 13),
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(
          '教科フォルダ',
          trailing: TextButton.icon(
            onPressed: () => _createFolder(null),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('追加'),
          ),
        ),
        SizedBox(
          height: 76,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: lib.folders.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (ctx, i) {
              final folder = lib.folders[i];
              final count = lib.notes
                  .where((n) => n.folderId == folder.id && !n.trashed)
                  .length;
              final color = Color(folder.colorValue);
              return SizedBox(
                width: 150,
                child: Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(
                      StudyTokens.of(context).cardRadius,
                    ),
                    onTap: () async {
                      if (folder.locked) {
                        if (!await verifyPinDialog(
                          context,
                          ref,
                          title: 'フォルダのロック解除',
                        )) {
                          return;
                        }
                      }
                      if (mounted) setState(() => _folderId = folder.id);
                    },
                    onLongPress: () => _folderMenu(folder),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 14,
                                height: 14,
                                decoration: BoxDecoration(
                                  color: color,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  folder.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              if (folder.locked)
                                const Icon(Icons.lock, size: 15),
                            ],
                          ),
                          const Spacer(),
                          Text(
                            'ノート $count 冊',
                            style: TextStyle(
                              fontSize: 12,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _filterChips(Library lib, bool wide) {
    return SizedBox(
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
                selected: _filter == f && _folderId == null,
                onSelected: (_) => setState(() {
                  _filter = f;
                  _folderId = null;
                }),
              ),
            ),
          // Phone: subject chips for quick filtering.
          if (!wide)
            for (final subject in subjectColors.keys)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  avatar: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: subjectColor(subject),
                      shape: BoxShape.circle,
                    ),
                  ),
                  label: Text(subject),
                  selected: _subject == subject,
                  onSelected: (v) =>
                      setState(() => _subject = v ? subject : null),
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
              avatar: const Icon(Icons.create_new_folder_outlined, size: 16),
              label: const Text('フォルダを作成'),
              onPressed: () => _createFolder(null),
            ),
          ),
        ],
      ),
    );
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
          Text(
            '$count 件',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _noHits() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Text(
        '一致するものはありません',
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    );
  }

  /// Cross-search results: notes, flashcards and recordings.
  Widget _searchResults(Library lib, List<Note> notes, bool wide) {
    final cards = _cardHits(lib);
    final recordings = _recordingHits(lib);
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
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
              maxCrossAxisExtent: wide ? 250 : 210,
              mainAxisExtent: 228,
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
                  color: subjectColor(c.subject),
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
    return StudyEmptyState(
      icon: _filter == _Filter.trash
          ? Icons.delete_outline
          : Icons.menu_book_outlined,
      title: _filter == _Filter.trash ? 'ゴミ箱は空です' : 'ノートがまだありません',
      message: _filter == _Filter.trash ? null : '右上のボタンからノート作成やPDF取り込みができます',
      actionLabel: _filter == _Filter.trash ? null : 'ノートを作る',
      onAction: _filter == _Filter.trash ? null : _newNoteMenu,
    );
  }

  Widget _noteCard(Note note) {
    final date =
        '${note.updatedAt.month}/${note.updatedAt.day} ${note.updatedAt.hour}:${note.updatedAt.minute.toString().padLeft(2, '0')}';
    final stamps = ref.read(libraryProvider)?.settings.customStamps ?? const [];
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: note.trashed ? null : () => _openNote(note),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 118,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CoverDesign.forNote(note, stamps: stamps),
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
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.88),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: SubjectChip(
                              subject: note.subject,
                              compact: true,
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
                        fontWeight: FontWeight.w700,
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
                              value: 'cover',
                              child: Text('表紙メーカー'),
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
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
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
      case 'cover':
        await showCoverMaker(context, ref, note);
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
                Text(
                  'おすすめの教科名',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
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
