import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../services/library_provider.dart';
import 'theme.dart';
import 'tools_screen.dart';
import '../data/workbook_data.dart';

/// One row in the command palette.
class CommandItem {
  const CommandItem({
    required this.category,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.color,
    required this.action,
  });

  final String category;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color? color;

  /// 'note:<id>' or 'tab:<key>' (home/flashcards/calendar/tools/
  /// settings/problems/timer/analytics/recording/chatgpt/alarm).
  final String action;
}

/// Builds the searchable index: notes, folders, flashcards, problems,
/// tools, settings entries and schedule. Pure given a [Library].
List<CommandItem> buildCommandIndex(Library lib) {
  final items = <CommandItem>[];
  for (final note in lib.notes.where((n) => !n.trashed)) {
    items.add(
      CommandItem(
        category: 'ノート',
        title: note.title,
        subtitle: '${note.subject} ・ ${note.pages.length}ページ',
        icon: note.isPdfNote ? Icons.picture_as_pdf : Icons.edit_note,
        color: subjectColor(note.subject),
        action: 'note:${note.id}',
      ),
    );
  }
  for (final folder in lib.folders) {
    items.add(
      CommandItem(
        category: 'フォルダ',
        title: folder.name,
        subtitle:
            'ノート ${lib.notes.where((n) => n.folderId == folder.id && !n.trashed).length} 冊',
        icon: Icons.folder_outlined,
        color: Color(folder.colorValue),
        action: 'tab:home',
      ),
    );
  }
  for (final card in lib.cards) {
    items.add(
      CommandItem(
        category: '暗記カード',
        title: card.front,
        subtitle: '${card.back} ・ ${card.subject} / ${card.deck}',
        icon: Icons.style_outlined,
        color: subjectColor(card.subject),
        action: 'tab:flashcards',
      ),
    );
  }
  for (final problem in lib.problems) {
    items.add(
      CommandItem(
        category: '問題',
        title: problem.question.isEmpty ? '（画像の問題）' : problem.question,
        subtitle: '${problem.subject} ${problem.unit}',
        icon: Icons.quiz_outlined,
        color: subjectColor(problem.subject),
        action: 'tab:problems',
      ),
    );
  }
  items.add(
    const CommandItem(
      category: '問題集',
      title: '問題集',
      subtitle: '中1〜高3・漢検・数検・英検の単元別問題',
      icon: Icons.menu_book_outlined,
      action: 'tab:workbook',
    ),
  );
  for (final grade in workbookGrades) {
    items.add(
      CommandItem(
        category: '問題集',
        title: '${grade.label}の問題集',
        subtitle: grade.subjects.map((s) => s.name).join('・'),
        icon: Icons.menu_book_outlined,
        action: 'tab:workbook',
      ),
    );
  }
  for (final exam in workbookExams) {
    items.add(
      CommandItem(
        category: '問題集',
        title: '${exam.label}の問題集',
        subtitle:
            '${exam.description} ・ ${exam.levels.first.label}〜${exam.levels.last.label}',
        icon: Icons.menu_book_outlined,
        action: 'tab:workbook',
      ),
    );
  }
  for (final entry in toolCatalog.entries) {
    for (final tool in entry.value) {
      if (!tool.implemented) continue;
      items.add(
        CommandItem(
          category: 'ツール',
          title: tool.name,
          subtitle: tool.description,
          icon: tool.icon,
          action: 'tab:tools',
        ),
      );
    }
  }
  for (final (title, subtitle, icon) in const [
    ('テーマを作る', '自分のテーマカラーを作成', Icons.palette_outlined),
    ('着せ替えテーマ', 'プリセットから選ぶ', Icons.color_lens_outlined),
    ('ダークモード', '明るさの切り替え', Icons.dark_mode_outlined),
    ('背景画像', '好きな画像を背景にする', Icons.image_outlined),
    ('新規ノートの用紙', 'デフォルト用紙の変更', Icons.description_outlined),
    ('アプリロック', 'PIN・生体認証', Icons.lock_outlined),
    ('クラウド同期', 'Supabase同期の設定', Icons.cloud_outlined),
    ('バックアップ', '書き出し・復元', Icons.backup_outlined),
  ]) {
    items.add(
      CommandItem(
        category: '設定',
        title: title,
        subtitle: subtitle,
        icon: icon,
        action: 'tab:settings',
      ),
    );
  }
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  for (final exam in lib.exams.where((e) => e.daysLeft >= 0)) {
    items.add(
      CommandItem(
        category: '予定',
        title: exam.title,
        subtitle:
            '${exam.subject} ・ ${exam.date.month}/${exam.date.day}（あと${exam.daysLeft}日）',
        icon: Icons.event_outlined,
        color: subjectColor(exam.subject),
        action: 'tab:calendar',
      ),
    );
  }
  for (final event in lib.events.where((e) => !e.date.isBefore(today))) {
    items.add(
      CommandItem(
        category: '予定',
        title: event.title,
        subtitle:
            '${event.subject} ・ ${event.date.month}/${event.date.day} ${event.timeLabel}',
        icon: Icons.schedule_outlined,
        color: event.colorValue != null
            ? Color(event.colorValue!)
            : subjectColor(event.subject),
        action: 'tab:calendar',
      ),
    );
  }
  return items;
}

/// Filters the index by [query] (title/subtitle/category, case-insensitive).
List<CommandItem> filterCommands(List<CommandItem> items, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) {
    // Default view: recent notes first, then a bit of everything.
    final notes = items.where((i) => i.category == 'ノート').take(8);
    final rest = items.where((i) => i.category != 'ノート').take(12);
    return [...notes, ...rest];
  }
  final scored = <(int, CommandItem)>[];
  for (final item in items) {
    final title = item.title.toLowerCase();
    final hay = '$title ${item.subtitle.toLowerCase()} ${item.category}';
    if (!hay.contains(q)) continue;
    final score = title.startsWith(q)
        ? 0
        : title.contains(q)
        ? 1
        : 2;
    scored.add((score, item));
  }
  scored.sort((a, b) => a.$1.compareTo(b.$1));
  return scored.take(50).map((e) => e.$2).toList();
}

/// Ctrl/Cmd+K command search. [onAction] receives 'note:<id>' / 'tab:<key>'.
Future<void> showCommandPalette(
  BuildContext context, {
  required void Function(String action) onAction,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => _CommandPaletteDialog(onAction: onAction),
  );
}

class _CommandPaletteDialog extends ConsumerStatefulWidget {
  const _CommandPaletteDialog({required this.onAction});
  final void Function(String action) onAction;

  @override
  ConsumerState<_CommandPaletteDialog> createState() =>
      _CommandPaletteDialogState();
}

class _CommandPaletteDialogState extends ConsumerState<_CommandPaletteDialog> {
  String _query = '';
  int _selected = 0;
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lib = ref.watch(libraryProvider);
    final tokens = StudyTokens.of(context);
    final items = lib == null
        ? const <CommandItem>[]
        : filterCommands(buildCommandIndex(lib), _query);
    if (_selected >= items.length)
      _selected = items.isEmpty ? 0 : items.length - 1;

    void choose(int i) {
      if (i < 0 || i >= items.length) return;
      final action = items[i].action;
      Navigator.pop(context);
      widget.onAction(action);
    }

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 40),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 560),
        child: KeyboardListener(
          focusNode: _focus,
          onKeyEvent: (event) {
            if (event is! KeyDownEvent) return;
            if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
              setState(
                () => _selected = (_selected + 1).clamp(0, items.length - 1),
              );
            } else if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
              setState(
                () => _selected = (_selected - 1).clamp(0, items.length),
              );
            } else if (event.logicalKey == LogicalKeyboardKey.enter) {
              choose(_selected);
            }
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: SearchBar(
                  autoFocus: true,
                  hintText: 'ノート・カード・ツール・設定・予定を検索',
                  leading: const Icon(Icons.search),
                  trailing: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'Ctrl+K',
                        style: TextStyle(fontSize: 11),
                      ),
                    ),
                  ],
                  onChanged: (v) => setState(() {
                    _query = v;
                    _selected = 0;
                  }),
                  onSubmitted: (_) => choose(_selected),
                ),
              ),
              Flexible(
                child: items.isEmpty
                    ? const StudyEmptyState(
                        icon: Icons.search_off_outlined,
                        title: '見つかりませんでした',
                        message: '別の言葉で検索してみてください',
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
                        itemCount: items.length,
                        itemBuilder: (ctx, i) {
                          final item = items[i];
                          final selected = i == _selected;
                          return Material(
                            color: selected
                                ? tokens.seed.withValues(alpha: 0.14)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(
                              tokens.cardRadius * 0.7,
                            ),
                            child: ListTile(
                              dense: true,
                              leading: CircleAvatar(
                                radius: 17,
                                backgroundColor: (item.color ?? tokens.seed)
                                    .withValues(alpha: 0.18),
                                child: Icon(
                                  item.icon,
                                  size: 18,
                                  color: item.color ?? tokens.seed,
                                ),
                              ),
                              title: Text(
                                item.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                item.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: Text(
                                item.category,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                              ),
                              onTap: () => choose(i),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
