import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../services/library_provider.dart';
import 'alarm_screen.dart';
import 'analytics_screen.dart';
import 'chatgpt_screen.dart';
import 'command_palette.dart';
import 'editor_screen.dart';
import 'exam_screen.dart';
import 'flashcards_screen.dart';
import 'problem_screen.dart';
import 'graph_tool.dart';
import 'home_screen.dart';
import 'periodic_screen.dart';
import 'recording_screen.dart';
import 'settings_screen.dart';
import 'timer_screen.dart';
import 'tools_screen.dart';
import 'workbook_screen.dart';

/// Chrome-style workspace: multi-tabs + in-app split view.
///
/// Each pane owns its own tab strip. Tabs keep per-tab state (page,
/// viewport, tool, pen) and the whole layout is serialized into
/// [AppSettings.workspaceSession] so it survives restarts. Inactive
/// tabs stay mounted in an IndexedStack (no repaint, state kept);
/// the same note can be open in several tabs/pages at once because
/// every editor edits the shared library object.
enum TabKind {
  home('ホーム', Icons.home_outlined),
  note('ノート', Icons.book_outlined),
  flashcards('暗記カード', Icons.style_outlined),
  tools('ツール', Icons.build_outlined),
  calendar('カレンダー', Icons.calendar_month_outlined),
  timer('学習タイマー', Icons.timer_outlined),
  alarm('アラーム', Icons.alarm_outlined),
  recording('録音', Icons.mic_outlined),
  analytics('分析', Icons.insights_outlined),
  problems('問題・復習', Icons.quiz_outlined),
  workbook('問題集', Icons.menu_book_outlined),
  chatgpt('ChatGPT', Icons.chat_bubble_outline),
  graph('関数グラフ', Icons.show_chart_outlined),
  periodic('周期表', Icons.grid_view_outlined),
  settings('設定', Icons.settings_outlined);

  const TabKind(this.label, this.icon);
  final String label;
  final IconData icon;
}

class WorkspaceTab {
  WorkspaceTab({
    String? id,
    required this.kind,
    this.noteId,
    this.titleOverride,
    this.pinned = false,
    this.groupId,
    Map<String, dynamic>? state,
  }) : id = id ?? newId(),
       state = state ?? {};

  final String id;
  TabKind kind;
  String? noteId;
  String? titleOverride;
  bool pinned;
  String? groupId;
  Map<String, dynamic> state;

  WorkspaceTab copy() => WorkspaceTab(
    kind: kind,
    noteId: noteId,
    titleOverride: titleOverride,
    pinned: pinned,
    groupId: groupId,
    state: Map.of(state),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind.name,
    if (noteId != null) 'noteId': noteId,
    if (titleOverride != null) 'title': titleOverride,
    if (pinned) 'pinned': true,
    if (groupId != null) 'groupId': groupId,
    'state': state,
  };

  factory WorkspaceTab.fromJson(Map<String, dynamic> j) => WorkspaceTab(
    id: j['id'] as String?,
    kind:
        TabKind.values.where((k) => k.name == j['kind']).firstOrNull ??
        TabKind.home,
    noteId: j['noteId'] as String?,
    titleOverride: j['title'] as String?,
    pinned: j['pinned'] as bool? ?? false,
    groupId: j['groupId'] as String?,
    state: j['state'] is Map
        ? Map<String, dynamic>.from(j['state'] as Map)
        : {},
  );
}

class TabGroup {
  TabGroup({
    String? id,
    required this.name,
    this.colorValue = 0xFF4C7DD9,
    this.collapsed = false,
  }) : id = id ?? newId();
  final String id;
  String name;
  int colorValue;
  bool collapsed;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'color': colorValue,
    'collapsed': collapsed,
  };
  factory TabGroup.fromJson(Map<String, dynamic> j) => TabGroup(
    id: j['id'] as String?,
    name: j['name'] as String? ?? 'グループ',
    colorValue: (j['color'] as num?)?.toInt() ?? 0xFF4C7DD9,
    collapsed: j['collapsed'] as bool? ?? false,
  );
}

class WorkspacePane {
  WorkspacePane({
    String? id,
    List<WorkspaceTab>? tabs,
    this.activeTabId,
    this.flex = 1,
  }) : id = id ?? newId(),
       tabs = tabs ?? [];
  final String id;
  final List<WorkspaceTab> tabs;
  String? activeTabId;
  double flex;

  WorkspaceTab? get active =>
      tabs.where((t) => t.id == activeTabId).firstOrNull ??
      (tabs.isEmpty ? null : tabs.first);

  Map<String, dynamic> toJson() => {
    'id': id,
    'tabs': tabs.map((t) => t.toJson()).toList(),
    'activeTabId': activeTabId,
    'flex': flex,
  };
  factory WorkspacePane.fromJson(Map<String, dynamic> j) => WorkspacePane(
    id: j['id'] as String?,
    tabs: ((j['tabs'] as List?) ?? [])
        .map((e) => WorkspaceTab.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    activeTabId: j['activeTabId'] as String?,
    flex: (j['flex'] as num?)?.toDouble() ?? 1,
  );
}

class WorkspaceScreen extends ConsumerStatefulWidget {
  const WorkspaceScreen({super.key});
  @override
  ConsumerState<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends ConsumerState<WorkspaceScreen> {
  List<WorkspacePane> _panes = [];
  List<TabGroup> _groups = [];
  final List<WorkspaceTab> _closed = [];
  String _layout = 'single'; // single|row2|col2|three|grid4
  String? _activePaneId;
  String? _fullscreenPaneId;
  bool _syncScroll = false;
  bool _syncPage = false;
  bool _restored = false;
  final Map<String, ValueNotifier<Map<String, dynamic>?>> _syncNotifiers = {};

  WorkspacePane get _activePane =>
      _panes.where((p) => p.id == _activePaneId).firstOrNull ?? _panes.first;

  ValueNotifier<Map<String, dynamic>?> _syncFor(String paneId) =>
      _syncNotifiers.putIfAbsent(paneId, () => ValueNotifier(null));

  @override
  void dispose() {
    for (final n in _syncNotifiers.values) {
      n.dispose();
    }
    super.dispose();
  }

  void _restore(Library lib) {
    if (_restored) return;
    _restored = true;
    final raw = lib.settings.workspaceSession;
    if (raw != null && raw.isNotEmpty) {
      try {
        final j = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        _panes = ((j['panes'] as List?) ?? [])
            .map(
              (e) =>
                  WorkspacePane.fromJson(Map<String, dynamic>.from(e as Map)),
            )
            .toList();
        _groups = ((j['groups'] as List?) ?? [])
            .map((e) => TabGroup.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        _layout = j['layout'] as String? ?? 'single';
        _activePaneId = j['activePaneId'] as String?;
        _syncScroll = j['syncScroll'] as bool? ?? false;
        _syncPage = j['syncPage'] as bool? ?? false;
        // Drop tabs whose note no longer exists.
        for (final pane in _panes) {
          pane.tabs.removeWhere(
            (t) =>
                t.kind == TabKind.note &&
                !lib.notes.any((n) => n.id == t.noteId && !n.trashed),
          );
          if (pane.tabs.isEmpty) {
            pane.tabs.add(WorkspaceTab(kind: TabKind.home));
          }
          if (!pane.tabs.any((t) => t.id == pane.activeTabId)) {
            pane.activeTabId = pane.tabs.first.id;
          }
        }
      } catch (_) {
        _panes = [];
      }
    }
    if (_panes.isEmpty) {
      final tab = WorkspaceTab(kind: TabKind.home);
      _panes = [
        WorkspacePane(tabs: [tab], activeTabId: tab.id),
      ];
      _layout = 'single';
    }
    _activePaneId ??= _panes.first.id;
  }

  void _saveSession() {
    final data = jsonEncode({
      'panes': _panes.map((p) => p.toJson()).toList(),
      'groups': _groups.map((g) => g.toJson()).toList(),
      'layout': _layout,
      'activePaneId': _activePaneId,
      'syncScroll': _syncScroll,
      'syncPage': _syncPage,
    });
    ref.read(libraryProvider.notifier).mutate((lib) {
      lib.settings.workspaceSession = data;
    });
  }

  void _update(void Function() fn) {
    setState(fn);
    _saveSession();
  }

  String _tabTitle(WorkspaceTab tab, Library lib) {
    if (tab.titleOverride != null && tab.titleOverride!.isNotEmpty) {
      return tab.titleOverride!;
    }
    if (tab.kind == TabKind.note) {
      final note = lib.notes.where((n) => n.id == tab.noteId).firstOrNull;
      final page = (tab.state['page'] as num?)?.toInt() ?? 0;
      if (note == null) return 'ノート';
      return note.pages.length > 1 ? '${note.title} p${page + 1}' : note.title;
    }
    return tab.kind.label;
  }

  void _openTab(WorkspacePane pane, WorkspaceTab tab, {bool activate = true}) {
    _update(() {
      pane.tabs.add(tab);
      if (activate) pane.activeTabId = tab.id;
      _activePaneId = pane.id;
    });
  }

  void _openNote(WorkspacePane pane, String noteId, {int page = 0}) {
    // Reuse an existing tab for the same note+page in this pane.
    final existing = pane.tabs.where(
      (t) =>
          t.kind == TabKind.note &&
          t.noteId == noteId &&
          ((t.state['page'] as num?)?.toInt() ?? 0) == page,
    );
    if (existing.isNotEmpty) {
      _update(() {
        pane.activeTabId = existing.first.id;
        _activePaneId = pane.id;
      });
      return;
    }
    _openTab(
      pane,
      WorkspaceTab(kind: TabKind.note, noteId: noteId, state: {'page': page}),
    );
  }

  void _closeTab(WorkspacePane pane, WorkspaceTab tab) {
    _update(() {
      final idx = pane.tabs.indexOf(tab);
      pane.tabs.remove(tab);
      _closed.add(tab);
      if (_closed.length > 20) _closed.removeAt(0);
      if (pane.tabs.isEmpty) {
        final home = WorkspaceTab(kind: TabKind.home);
        pane.tabs.add(home);
        pane.activeTabId = home.id;
      } else if (pane.activeTabId == tab.id) {
        pane.activeTabId = pane.tabs[idx.clamp(0, pane.tabs.length - 1)].id;
      }
    });
  }

  void _restoreClosed() {
    if (_closed.isEmpty) return;
    final tab = _closed.removeLast();
    _openTab(_activePane, tab);
  }

  void _setLayout(String layout) {
    _update(() {
      _layout = layout;
      final need = switch (layout) {
        'row2' || 'col2' => 2,
        'three' => 3,
        'grid4' => 4,
        _ => 1,
      };
      while (_panes.length < need) {
        final tab = WorkspaceTab(kind: TabKind.home);
        _panes.add(WorkspacePane(tabs: [tab], activeTabId: tab.id));
      }
      if (_panes.length > need) {
        // Merge extra panes' tabs into the last kept pane.
        final extra = _panes.sublist(need);
        for (final p in extra) {
          _panes[need - 1].tabs.addAll(p.tabs);
        }
        _panes = _panes.sublist(0, need);
      }
      _fullscreenPaneId = null;
    });
  }

  void _splitWithTab(WorkspacePane from, WorkspaceTab tab, String layout) {
    _setLayout(layout);
    _update(() {
      from.tabs.remove(tab);
      if (from.tabs.isEmpty) {
        final home = WorkspaceTab(kind: TabKind.home);
        from.tabs.add(home);
        from.activeTabId = home.id;
      } else if (from.activeTabId == tab.id) {
        from.activeTabId = from.tabs.first.id;
      }
      final target = _panes.last;
      target.tabs.add(tab);
      target.activeTabId = tab.id;
      _activePaneId = target.id;
    });
  }

  @override
  Widget build(BuildContext context) {
    final lib = ref.watch(libraryProvider);
    if (lib == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    _restore(lib);
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              _workspaceBar(lib),
              Expanded(child: _layoutBody(lib)),
            ],
          ),
        ),
      ),
    );
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final ctrl =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final key = event.logicalKey;
    if (ctrl && key == LogicalKeyboardKey.keyT && shift) {
      _restoreClosed();
      return KeyEventResult.handled;
    }
    if (ctrl && key == LogicalKeyboardKey.keyT) {
      _openTab(_activePane, WorkspaceTab(kind: TabKind.home));
      return KeyEventResult.handled;
    }
    if (ctrl && key == LogicalKeyboardKey.keyW) {
      final tab = _activePane.active;
      if (tab != null) _closeTab(_activePane, tab);
      return KeyEventResult.handled;
    }
    if (ctrl && key == LogicalKeyboardKey.tab) {
      final pane = _activePane;
      if (pane.tabs.length > 1) {
        final idx = pane.tabs.indexWhere((t) => t.id == pane.activeTabId);
        final next = (idx + (shift ? -1 : 1)) % pane.tabs.length;
        _update(
          () => pane.activeTabId =
              pane.tabs[(next + pane.tabs.length) % pane.tabs.length].id,
        );
      }
      return KeyEventResult.handled;
    }
    if (ctrl && key == LogicalKeyboardKey.keyF) {
      _tabSearchDialog();
      return KeyEventResult.handled;
    }
    if (ctrl && key == LogicalKeyboardKey.keyK) {
      _commandPalette();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// Ctrl/Cmd+K command search across notes/cards/tools/settings.
  void _commandPalette() {
    showCommandPalette(context, onAction: _commandAction);
  }

  void _commandAction(String action) {
    if (action.startsWith('note:')) {
      _openNote(_activePane, action.substring(5));
      return;
    }
    if (action.startsWith('tab:')) {
      final kind = TabKind.values
          .where((k) => k.name == action.substring(4))
          .firstOrNull;
      if (kind != null) _openTab(_activePane, WorkspaceTab(kind: kind));
    }
  }

  Widget _workspaceBar(Library lib) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    return Material(
      elevation: 0,
      color: Theme.of(context).cardTheme.color,
      child: SizedBox(
        height: 44,
        child: Row(
          children: [
            const SizedBox(width: 10),
            const Icon(Icons.tab_outlined, size: 18),
            if (!compact) ...[
              const SizedBox(width: 6),
              const Text(
                'ワークスペース',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ],
            const Spacer(),
            IconButton(
              tooltip: 'コマンド検索 (Ctrl+K)',
              icon: const Icon(Icons.search),
              onPressed: _commandPalette,
            ),
            IconButton(
              tooltip: 'タブ一覧・検索',
              icon: const Icon(Icons.list_alt_outlined),
              onPressed: _tabSearchDialog,
            ),
            IconButton(
              tooltip: '閉じたタブを復元',
              icon: const Icon(Icons.restore_outlined),
              onPressed: _closed.isEmpty ? null : _restoreClosed,
            ),
            PopupMenuButton<String>(
              tooltip: '画面分割',
              icon: const Icon(Icons.splitscreen_outlined),
              onSelected: (v) {
                if (v == 'syncScroll') {
                  _update(() => _syncScroll = !_syncScroll);
                } else if (v == 'syncPage') {
                  _update(() => _syncPage = !_syncPage);
                } else {
                  _setLayout(v);
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'single', child: Text('分割なし')),
                const PopupMenuItem(value: 'row2', child: Text('左右2分割')),
                const PopupMenuItem(value: 'col2', child: Text('上下2分割')),
                const PopupMenuItem(value: 'three', child: Text('3画面分割')),
                const PopupMenuItem(value: 'grid4', child: Text('4画面分割')),
                const PopupMenuDivider(),
                CheckedPopupMenuItem(
                  value: 'syncScroll',
                  checked: _syncScroll,
                  child: const Text('スクロール同期'),
                ),
                CheckedPopupMenuItem(
                  value: 'syncPage',
                  checked: _syncPage,
                  child: const Text('ページ移動同期'),
                ),
              ],
            ),
            if (_fullscreenPaneId != null)
              IconButton(
                tooltip: '分割表示に戻る',
                icon: const Icon(Icons.fullscreen_exit),
                onPressed: () => setState(() => _fullscreenPaneId = null),
              ),
          ],
        ),
      ),
    );
  }

  Widget _layoutBody(Library lib) {
    if (_fullscreenPaneId != null) {
      final pane = _panes.where((p) => p.id == _fullscreenPaneId).firstOrNull;
      if (pane != null) return _paneWidget(pane, lib);
    }
    Widget divider({required bool vertical, required int a, required int b}) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanUpdate: (d) {
          setState(() {
            final delta = (vertical ? d.delta.dx : d.delta.dy) / 300;
            _panes[a].flex = (_panes[a].flex + delta).clamp(0.25, 4);
            _panes[b].flex = (_panes[b].flex - delta).clamp(0.25, 4);
          });
        },
        onPanEnd: (_) => _saveSession(),
        child: Container(
          width: vertical ? 8 : null,
          height: vertical ? null : 8,
          color: Theme.of(context).dividerColor.withValues(alpha: 0.5),
          child: Icon(
            vertical ? Icons.drag_indicator : Icons.horizontal_rule,
            size: 14,
            color: Colors.grey,
          ),
        ),
      );
    }

    Expanded ex(int i) => Expanded(
      flex: (_panes[i].flex * 100).round(),
      child: _paneWidget(_panes[i], lib),
    );

    return switch (_layout) {
      'row2' when _panes.length >= 2 => Row(
        children: [ex(0), divider(vertical: true, a: 0, b: 1), ex(1)],
      ),
      'col2' when _panes.length >= 2 => Column(
        children: [ex(0), divider(vertical: false, a: 0, b: 1), ex(1)],
      ),
      'three' when _panes.length >= 3 => Row(
        children: [
          ex(0),
          divider(vertical: true, a: 0, b: 1),
          Expanded(
            flex: ((_panes[1].flex + _panes[2].flex) * 100).round(),
            child: Column(
              children: [ex(1), divider(vertical: false, a: 1, b: 2), ex(2)],
            ),
          ),
        ],
      ),
      'grid4' when _panes.length >= 4 => Column(
        children: [
          Expanded(
            child: Row(
              children: [ex(0), divider(vertical: true, a: 0, b: 1), ex(1)],
            ),
          ),
          divider(vertical: false, a: 0, b: 2),
          Expanded(
            child: Row(
              children: [ex(2), divider(vertical: true, a: 2, b: 3), ex(3)],
            ),
          ),
        ],
      ),
      _ => _paneWidget(_panes.first, lib),
    };
  }

  Widget _paneWidget(WorkspacePane pane, Library lib) {
    final active = pane.active;
    return Container(
      decoration: BoxDecoration(
        border: Border.all(
          color: pane.id == _activePaneId && _panes.length > 1
              ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.6)
              : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: Column(
        children: [
          _tabStrip(pane, lib),
          Expanded(
            child: active == null
                ? const SizedBox.shrink()
                : IndexedStack(
                    index: pane.tabs.indexOf(active),
                    children: [
                      for (final tab in pane.tabs)
                        KeyedSubtree(
                          key: ValueKey(tab.id),
                          child: _tabContent(pane, tab, lib),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _tabContent(WorkspacePane pane, WorkspaceTab tab, Library lib) {
    switch (tab.kind) {
      case TabKind.home:
        return HomeScreen(onOpenNote: (id) => _openNote(pane, id));
      case TabKind.note:
        if (!lib.notes.any((n) => n.id == tab.noteId)) {
          return const Center(child: Text('ノートが見つかりません'));
        }
        return EditorScreen(
          noteId: tab.noteId!,
          embedded: true,
          initialPage: (tab.state['page'] as num?)?.toInt() ?? 0,
          tabState: tab.state,
          syncIn: _syncFor(pane.id),
          onTabState: (state) {
            tab.state = state;
            _saveSession();
            if (_syncScroll || _syncPage) {
              final payload = <String, dynamic>{
                if (_syncPage) 'page': state['page'],
                if (_syncScroll) ...{
                  'scale': state['scale'],
                  'dx': state['dx'],
                  'dy': state['dy'],
                },
              };
              for (final other in _panes) {
                if (other.id != pane.id) _syncFor(other.id).value = payload;
              }
            }
          },
        );
      case TabKind.flashcards:
        return const FlashcardsScreen();
      case TabKind.tools:
        return ToolsScreen(
          onOpenTab: (i) {
            const kinds = [
              TabKind.home,
              TabKind.flashcards,
              TabKind.timer,
              TabKind.alarm,
              TabKind.recording,
              TabKind.calendar,
              TabKind.analytics,
              TabKind.problems,
              TabKind.workbook,
              TabKind.chatgpt,
              TabKind.tools,
              TabKind.settings,
            ];
            if (i >= 0 && i < kinds.length) {
              _openTab(pane, WorkspaceTab(kind: kinds[i]));
            }
          },
        );
      case TabKind.calendar:
        return const ExamScreen();
      case TabKind.timer:
        return const TimerScreen();
      case TabKind.alarm:
        return const AlarmScreen();
      case TabKind.recording:
        return const RecordingScreen();
      case TabKind.analytics:
        return const AnalyticsScreen();
      case TabKind.problems:
        return const ProblemScreen();
      case TabKind.workbook:
        return const WorkbookScreen();
      case TabKind.chatgpt:
        return const ChatGptScreen();
      case TabKind.graph:
        return const GraphToolScreen();
      case TabKind.periodic:
        return const PeriodicScreen();
      case TabKind.settings:
        return const SettingsScreen();
    }
  }

  Widget _tabStrip(WorkspacePane pane, Library lib) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    final visible = <Widget>[];
    String? lastGroup;
    for (final tab in pane.tabs) {
      final group = _groups.where((g) => g.id == tab.groupId).firstOrNull;
      if (group != null && group.id != lastGroup) {
        visible.add(_groupChip(pane, group));
      }
      lastGroup = group?.id;
      if (group != null && group.collapsed && pane.activeTabId != tab.id) {
        continue;
      }
      visible.add(_tabChip(pane, tab, lib, compact));
    }
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest
          .withValues(alpha: 0.55),
      child: SizedBox(
        height: compact ? 40 : 44,
        child: Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: visible),
              ),
            ),
            IconButton(
              tooltip: '新しいタブ',
              icon: const Icon(Icons.add),
              onPressed: () => _newTabMenu(pane),
            ),
            if (_panes.length > 1)
              IconButton(
                tooltip: 'この領域を全画面',
                icon: const Icon(Icons.fullscreen),
                onPressed: () => setState(() => _fullscreenPaneId = pane.id),
              ),
          ],
        ),
      ),
    );
  }

  Widget _groupChip(WorkspacePane pane, TabGroup group) {
    return GestureDetector(
      onTap: () => _update(() => group.collapsed = !group.collapsed),
      onLongPress: () => _groupMenu(group),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 7),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: Color(group.colorValue),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              group.name,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
            Icon(
              group.collapsed ? Icons.chevron_right : Icons.expand_more,
              size: 15,
              color: Colors.white,
            ),
          ],
        ),
      ),
    );
  }

  Widget _tabChip(
    WorkspacePane pane,
    WorkspaceTab tab,
    Library lib,
    bool compact,
  ) {
    final selected = pane.activeTabId == tab.id;
    final group = _groups.where((g) => g.id == tab.groupId).firstOrNull;
    final chip = Container(
      constraints: BoxConstraints(maxWidth: compact ? 130 : 200),
      margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 5),
      padding: EdgeInsets.symmetric(
        horizontal: tab.pinned ? 8 : 10,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: selected
            ? Theme.of(context).cardTheme.color
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: selected
              ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.5)
              : Colors.transparent,
        ),
        boxShadow: selected
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (group != null)
            Container(
              width: 8,
              height: 8,
              margin: const EdgeInsets.only(right: 5),
              decoration: BoxDecoration(
                color: Color(group.colorValue),
                shape: BoxShape.circle,
              ),
            ),
          Icon(tab.pinned ? Icons.push_pin : tab.kind.icon, size: 15),
          if (!tab.pinned) ...[
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                _tabTitle(tab, lib),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 4),
            InkWell(
              onTap: () => _closeTab(pane, tab),
              child: const Icon(Icons.close, size: 15),
            ),
          ],
        ],
      ),
    );
    return DragTarget<WorkspaceTab>(
      onAcceptWithDetails: (details) {
        final dragged = details.data;
        _update(() {
          for (final p in _panes) {
            p.tabs.remove(dragged);
            if (p.tabs.isEmpty) {
              final home = WorkspaceTab(kind: TabKind.home);
              p.tabs.add(home);
              p.activeTabId = home.id;
            }
          }
          final idx = pane.tabs.indexOf(tab);
          pane.tabs.insert(idx < 0 ? pane.tabs.length : idx, dragged);
          pane.activeTabId = dragged.id;
          _activePaneId = pane.id;
        });
      },
      builder: (ctx, candidate, _) => LongPressDraggable<WorkspaceTab>(
        data: tab,
        feedback: Material(
          elevation: 6,
          borderRadius: BorderRadius.circular(10),
          child: chip,
        ),
        childWhenDragging: Opacity(opacity: 0.35, child: chip),
        child: GestureDetector(
          onTap: () => _update(() {
            pane.activeTabId = tab.id;
            _activePaneId = pane.id;
          }),
          onLongPress: () => _tabMenu(pane, tab),
          onSecondaryTap: () => _tabMenu(pane, tab),
          child: chip,
        ),
      ),
    );
  }

  Future<void> _newTabMenu(WorkspacePane pane) async {
    final lib = ref.read(libraryProvider)!;
    final choice = await showModalBottomSheet<Object>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(
              title: Text(
                '新しいタブ',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            for (final kind in TabKind.values.where((k) => k != TabKind.note))
              ListTile(
                leading: Icon(kind.icon),
                title: Text(kind.label),
                onTap: () => Navigator.pop(ctx, kind),
              ),
            const Divider(),
            const ListTile(
              title: Text(
                'ノートを開く',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            for (final note in lib.notes.where((n) => !n.trashed).take(30))
              ListTile(
                leading: Icon(
                  note.isInfinite ? Icons.all_inclusive : Icons.book_outlined,
                ),
                title: Text(
                  note.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  note.isInfinite ? '無限キャンバス' : '${note.pages.length}ページ',
                ),
                onTap: () => Navigator.pop(ctx, note.id),
              ),
          ],
        ),
      ),
    );
    if (choice is TabKind) {
      _openTab(pane, WorkspaceTab(kind: choice));
    } else if (choice is String) {
      _openNote(pane, choice);
    }
  }

  Future<void> _tabMenu(WorkspacePane pane, WorkspaceTab tab) async {
    final lib = ref.read(libraryProvider)!;
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: Text(
                _tabTitle(tab, lib),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.content_copy_outlined),
              title: const Text('複製'),
              onTap: () => Navigator.pop(ctx, 'duplicate'),
            ),
            ListTile(
              leading: Icon(
                tab.pinned ? Icons.push_pin_outlined : Icons.push_pin,
              ),
              title: Text(tab.pinned ? '固定を解除' : '固定'),
              onTap: () => Navigator.pop(ctx, 'pin'),
            ),
            ListTile(
              leading: const Icon(Icons.drive_file_rename_outline),
              title: const Text('タブ名を変更'),
              onTap: () => Navigator.pop(ctx, 'rename'),
            ),
            if (tab.kind == TabKind.note)
              ListTile(
                leading: const Icon(Icons.note_add_outlined),
                title: const Text('同じノートの別ページを新しいタブで'),
                onTap: () => Navigator.pop(ctx, 'otherPage'),
              ),
            ListTile(
              leading: const Icon(Icons.folder_outlined),
              title: const Text('グループに入れる'),
              onTap: () => Navigator.pop(ctx, 'group'),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.vertical_split_outlined),
              title: const Text('右に分割して表示'),
              onTap: () => Navigator.pop(ctx, 'splitRight'),
            ),
            ListTile(
              leading: const Icon(Icons.horizontal_split_outlined),
              title: const Text('下に分割して表示'),
              onTap: () => Navigator.pop(ctx, 'splitBelow'),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.close),
              title: const Text('タブを閉じる'),
              onTap: () => Navigator.pop(ctx, 'close'),
            ),
            ListTile(
              leading: const Icon(Icons.tab_unselected_outlined),
              title: const Text('他のタブをすべて閉じる'),
              onTap: () => Navigator.pop(ctx, 'closeOthers'),
            ),
            ListTile(
              leading: const Icon(Icons.keyboard_tab_outlined),
              title: const Text('右側のタブをすべて閉じる'),
              onTap: () => Navigator.pop(ctx, 'closeRight'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'duplicate':
        _openTab(pane, tab.copy());
      case 'pin':
        _update(() => tab.pinned = !tab.pinned);
      case 'rename':
        final controller = TextEditingController(text: _tabTitle(tab, lib));
        final name = await showDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('タブ名を変更'),
            content: TextField(controller: controller, autofocus: true),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('キャンセル'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, controller.text),
                child: const Text('変更'),
              ),
            ],
          ),
        );
        if (name != null) {
          _update(
            () => tab.titleOverride = name.trim().isEmpty ? null : name.trim(),
          );
        }
      case 'otherPage':
        final note = lib.notes.where((n) => n.id == tab.noteId).firstOrNull;
        if (note == null) return;
        final page = await showModalBottomSheet<int>(
          context: context,
          builder: (ctx) => SafeArea(
            child: ListView(
              shrinkWrap: true,
              children: [
                const ListTile(
                  title: Text(
                    '開くページ',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                for (var i = 0; i < note.pages.length; i++)
                  ListTile(
                    leading: const Icon(Icons.description_outlined),
                    title: Text('${i + 1}ページ目'),
                    onTap: () => Navigator.pop(ctx, i),
                  ),
              ],
            ),
          ),
        );
        if (page != null) _openNote(pane, tab.noteId!, page: page);
      case 'group':
        await _assignGroup(tab);
      case 'splitRight':
        _splitWithTab(pane, tab, 'row2');
      case 'splitBelow':
        _splitWithTab(pane, tab, 'col2');
      case 'close':
        _closeTab(pane, tab);
      case 'closeOthers':
        _update(() {
          _closed.addAll(pane.tabs.where((t) => t.id != tab.id && !t.pinned));
          pane.tabs.removeWhere((t) => t.id != tab.id && !t.pinned);
          pane.activeTabId = tab.id;
        });
      case 'closeRight':
        _update(() {
          final idx = pane.tabs.indexOf(tab);
          final right = pane.tabs.sublist(idx + 1);
          _closed.addAll(right.where((t) => !t.pinned));
          pane.tabs.removeWhere((t) => right.contains(t) && !t.pinned);
        });
    }
  }

  Future<void> _assignGroup(WorkspaceTab tab) async {
    final choice = await showModalBottomSheet<Object?>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(
              title: Text(
                'タブグループ',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.add),
              title: const Text('新しいグループを作成'),
              onTap: () => Navigator.pop(ctx, 'new'),
            ),
            for (final g in _groups)
              ListTile(
                leading: Icon(Icons.circle, color: Color(g.colorValue)),
                title: Text(g.name),
                onTap: () => Navigator.pop(ctx, g.id),
              ),
            if (tab.groupId != null)
              ListTile(
                leading: const Icon(Icons.folder_off_outlined),
                title: const Text('グループから外す'),
                onTap: () => Navigator.pop(ctx, ''),
              ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'new') {
      final controller = TextEditingController(text: 'グループ');
      var color = 0xFF4C7DD9;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setLocal) => AlertDialog(
            title: const Text('新しいタブグループ'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: controller, autofocus: true),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final c in const [
                      0xFF4C7DD9,
                      0xFFE05252,
                      0xFF2FA36B,
                      0xFFF2A93B,
                      0xFF7A5FD0,
                      0xFFD94C8A,
                      0xFF26A6A0,
                      0xFF8A93A6,
                    ])
                      InkWell(
                        onTap: () => setLocal(() => color = c),
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: Color(c),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: color == c
                                  ? Colors.black54
                                  : Colors.transparent,
                              width: 2.5,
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
                child: const Text('作成'),
              ),
            ],
          ),
        ),
      );
      if (ok == true) {
        final group = TabGroup(
          name: controller.text.trim().isEmpty
              ? 'グループ'
              : controller.text.trim(),
          colorValue: color,
        );
        _update(() {
          _groups.add(group);
          tab.groupId = group.id;
        });
      }
    } else {
      _update(() => tab.groupId = (choice as String).isEmpty ? null : choice);
    }
  }

  Future<void> _groupMenu(TabGroup group) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                group.name,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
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
              leading: const Icon(Icons.folder_delete_outlined),
              title: const Text('グループを解除（タブは残る）'),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'delete') {
      _update(() {
        for (final pane in _panes) {
          for (final t in pane.tabs) {
            if (t.groupId == group.id) t.groupId = null;
          }
        }
        _groups.remove(group);
      });
    } else if (action == 'rename') {
      final controller = TextEditingController(text: group.name);
      final name = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('グループ名'),
          content: TextField(controller: controller, autofocus: true),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text),
              child: const Text('変更'),
            ),
          ],
        ),
      );
      if (name != null && name.trim().isNotEmpty) {
        _update(() => group.name = name.trim());
      }
    } else if (action == 'color') {
      const colors = [
        0xFF4C7DD9,
        0xFFE05252,
        0xFF2FA36B,
        0xFFF2A93B,
        0xFF7A5FD0,
        0xFFD94C8A,
        0xFF26A6A0,
        0xFF8A93A6,
      ];
      final idx = colors.indexOf(group.colorValue);
      _update(() => group.colorValue = colors[(idx + 1) % colors.length]);
    }
  }

  Future<void> _tabSearchDialog() async {
    final lib = ref.read(libraryProvider)!;
    var query = '';
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final entries = <(WorkspacePane, WorkspaceTab)>[
            for (final pane in _panes)
              for (final tab in pane.tabs)
                if (query.isEmpty ||
                    _tabTitle(tab, lib).toLowerCase().contains(query))
                  (pane, tab),
          ];
          return AlertDialog(
            title: const Text('タブ一覧・検索'),
            content: SizedBox(
              width: 520,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    autofocus: true,
                    decoration: const InputDecoration(
                      hintText: 'タブ名で検索',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (v) =>
                        setLocal(() => query = v.trim().toLowerCase()),
                  ),
                  const SizedBox(height: 8),
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: entries.length,
                      itemBuilder: (_, i) {
                        final (pane, tab) = entries[i];
                        return ListTile(
                          leading: Icon(tab.kind.icon),
                          title: Text(_tabTitle(tab, lib)),
                          subtitle: Text(
                            '${_panes.indexOf(pane) + 1}つ目の領域${tab.pinned ? '・固定中' : ''}',
                          ),
                          trailing: IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () {
                              _closeTab(pane, tab);
                              setLocal(() {});
                            },
                          ),
                          onTap: () {
                            _update(() {
                              pane.activeTabId = tab.id;
                              _activePaneId = pane.id;
                              _fullscreenPaneId = null;
                            });
                            Navigator.pop(ctx);
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('閉じる'),
              ),
            ],
          );
        },
      ),
    );
  }
}
