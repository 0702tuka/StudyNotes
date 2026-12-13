import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../services/holidays.dart';
import '../services/library_provider.dart';
import 'theme.dart';

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// The 42 days (6 weeks, Sunday first) shown for [year]/[month].
List<DateTime> calendarGridDays(int year, int month) {
  final first = DateTime(year, month, 1);
  final start = first.subtract(Duration(days: first.weekday % 7));
  return List.generate(42, (i) => start.add(Duration(days: i)));
}

/// Calendar: schedule events, exams and dated tasks on a month view,
/// plus test countdown cards with task progress below.
class ExamScreen extends ConsumerStatefulWidget {
  const ExamScreen({super.key});

  @override
  ConsumerState<ExamScreen> createState() => _ExamScreenState();
}

class _ExamScreenState extends ConsumerState<ExamScreen> {
  late DateTime _month;
  late DateTime _selected;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
    _selected = DateTime(now.year, now.month, now.day);
  }

  @override
  Widget build(BuildContext context) {
    final lib = ref.watch(libraryProvider);
    if (lib == null) return const Center(child: CircularProgressIndicator());
    final exams = [...lib.exams]..sort((a, b) => a.date.compareTo(b.date));
    final preset = themeById(lib.settings.themeId);
    final dayExams = exams.where((e) => sameDay(e.date, _selected)).toList();
    final dayTasks = lib.tasks
        .where((t) => t.date != null && sameDay(t.date!, _selected))
        .toList();
    final dayLabels = lib.dayLabels
        .where((l) => sameDay(l.date, _selected))
        .toList();
    final selectedHoliday = holidayName(_selected);
    final dayEvents =
        lib.events.where((e) => sameDay(e.date, _selected)).toList()
          ..sort((a, b) {
            final am = a.startMinutes ?? -1;
            final bm = b.startMinutes ?? -1;
            if (am != bm) return am.compareTo(bm);
            return a.title.compareTo(b.title);
          });

    return Scaffold(
      appBar: AppBar(
        title: const Text('カレンダー'),
        actions: [
          IconButton(
            tooltip: '毎週の予定を追加',
            icon: const Icon(Icons.repeat),
            onPressed: () => _addWeeklyEvents(context, ref),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _eventDialog(context, ref, initialDate: _selected),
        icon: const Icon(Icons.event),
        label: const Text('予定を追加'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          _calendar(context, lib),
          const SizedBox(height: 16),
          Text(
            '${_selected.month}月${_selected.day}日（${_weekdayLabel(_selected)}）の予定',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          if (selectedHoliday != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Icon(
                    Icons.celebration_outlined,
                    size: 18,
                    color: Colors.red.shade400,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    selectedHoliday,
                    style: TextStyle(
                      color: Colors.red.shade400,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          if (dayLabels.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final label in dayLabels)
                    InputChip(
                      label: Text(label.text),
                      backgroundColor: Color(label.colorValue)
                          .withValues(alpha: 0.28),
                      side: BorderSide(color: Color(label.colorValue)),
                      onPressed: () =>
                          _labelDialog(context, ref, existing: label),
                      onDeleted: () => ref
                          .read(libraryProvider.notifier)
                          .mutate(
                            (lib) => lib.dayLabels.removeWhere(
                              (l) => l.id == label.id,
                            ),
                          ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          if (dayExams.isEmpty && dayEvents.isEmpty && dayTasks.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('この日の予定はありません', style: TextStyle(color: Colors.grey)),
            ),
          for (final exam in dayExams) ...[
            _examCard(context, ref, exam, preset),
            const SizedBox(height: 8),
          ],
          for (final e in dayEvents) _eventTile(context, ref, lib, e),
          for (final t in dayTasks) _taskTile(ref, t),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              FilledButton.tonalIcon(
                onPressed: () =>
                    _eventDialog(context, ref, initialDate: _selected),
                icon: const Icon(Icons.event),
                label: const Text('予定を追加'),
              ),
              OutlinedButton.icon(
                onPressed: () => _addWeeklyEvents(context, ref),
                icon: const Icon(Icons.repeat),
                label: const Text('毎週の予定を追加'),
              ),
              TextButton.icon(
                onPressed: () => _addTask(context, ref, date: _selected),
                icon: const Icon(Icons.add_task),
                label: const Text('やることを追加'),
              ),
              TextButton.icon(
                onPressed: () => _addExam(context, ref, initialDate: _selected),
                icon: const Icon(Icons.school_outlined),
                label: const Text('テストを追加'),
              ),
              TextButton.icon(
                onPressed: () => _labelDialog(context, ref),
                icon: const Icon(Icons.label_outline),
                label: const Text('ラベルを貼る'),
              ),
            ],
          ),
          const Divider(height: 32),
          const Text(
            'テスト一覧',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          if (exams.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text(
                'テストがまだ登録されていません\n「テストを追加」から定期テストなどを登録しましょう',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
            ),
          for (final exam in exams) ...[
            _examCard(context, ref, exam, preset),
            const SizedBox(height: 8),
            ..._taskTiles(context, ref, lib, exam),
            Padding(
              padding: const EdgeInsets.only(left: 8, bottom: 20),
              child: TextButton.icon(
                onPressed: () => _addTask(context, ref, exam: exam),
                icon: const Icon(Icons.add_task),
                label: const Text('やることを追加'),
              ),
            ),
          ],
          if (lib.tasks.any((t) => t.examId == null && t.date == null)) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'その他のやること',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
            for (final t in lib.tasks.where(
              (t) => t.examId == null && t.date == null,
            ))
              _taskTile(ref, t),
          ],
        ],
      ),
    );
  }

  Widget _calendar(BuildContext context, Library lib) {
    final days = calendarGridDays(_month.year, _month.month);
    final today = DateTime.now();
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: '前の月',
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => setState(
                    () => _month = DateTime(_month.year, _month.month - 1),
                  ),
                ),
                Expanded(
                  child: Text(
                    '${_month.year}年${_month.month}月',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    _month = DateTime(today.year, today.month);
                    _selected = DateTime(today.year, today.month, today.day);
                  }),
                  child: const Text('今日'),
                ),
                IconButton(
                  tooltip: '次の月',
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => setState(
                    () => _month = DateTime(_month.year, _month.month + 1),
                  ),
                ),
              ],
            ),
            Row(
              children: [
                for (final (i, label) in [
                  '日',
                  '月',
                  '火',
                  '水',
                  '木',
                  '金',
                  '土',
                ].indexed)
                  Expanded(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: i == 0
                            ? Colors.red.shade400
                            : i == 6
                            ? Colors.blue.shade400
                            : Colors.grey,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            for (var week = 0; week < 6; week++)
              Row(
                children: [
                  for (var dow = 0; dow < 7; dow++)
                    Expanded(
                      child: _dayCell(
                        context,
                        lib,
                        days[week * 7 + dow],
                        today,
                        scheme,
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _dayCell(
    BuildContext context,
    Library lib,
    DateTime day,
    DateTime today,
    ColorScheme scheme,
  ) {
    final inMonth = day.month == _month.month;
    final isToday = sameDay(day, today);
    final isSelected = sameDay(day, _selected);
    final dayExams = lib.exams.where((e) => sameDay(e.date, day)).toList();
    final hasTask = lib.tasks.any(
      (t) => t.date != null && sameDay(t.date!, day) && !t.done,
    );
    final dayEvents = lib.events.where((e) => sameDay(e.date, day)).toList();
    final holiday = holidayName(day);
    final dayLabels = lib.dayLabels.where((l) => sameDay(l.date, day)).toList();
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => setState(() {
        _selected = DateTime(day.year, day.month, day.day);
        if (!inMonth) _month = DateTime(day.year, day.month);
      }),
      child: Container(
        height: 64,
        margin: const EdgeInsets.all(1),
        decoration: BoxDecoration(
          color: isSelected
              ? scheme.primaryContainer
              : isToday
              ? scheme.primary.withValues(alpha: 0.10)
              : null,
          borderRadius: BorderRadius.circular(12),
          border: isToday
              ? Border.all(color: scheme.primary, width: 1.4)
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '${day.day}',
              style: TextStyle(
                fontSize: 15,
                fontWeight: isToday || dayExams.isNotEmpty
                    ? FontWeight.w800
                    : FontWeight.w500,
                color: inMonth
                    ? (holiday != null || day.weekday == DateTime.sunday
                          ? Colors.red.shade400
                          : day.weekday == DateTime.saturday
                          ? Colors.blue.shade400
                          : null)
                    : Colors.grey.withValues(alpha: 0.45),
              ),
            ),
            const SizedBox(height: 2),
            SizedBox(
              height: 8,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final e in dayExams.take(2))
                    Container(
                      width: 7,
                      height: 7,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        color: Color(subjectColors[e.subject] ?? 0xFF8A93A6),
                        shape: BoxShape.circle,
                      ),
                    ),
                  for (final e in dayEvents.take(3))
                    Container(
                      width: 7,
                      height: 7,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        color: Color(
                          e.colorValue ??
                              subjectColors[e.subject] ??
                              0xFF8A93A6,
                        ),
                        shape: BoxShape.circle,
                      ),
                    ),
                  if (hasTask)
                    Container(
                      width: 7,
                      height: 7,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        color: scheme.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ),
            ),
            SizedBox(
              height: 14,
              child: holiday != null
                  ? Text(
                      holiday,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9,
                        color: Colors.red.shade400,
                        fontWeight: FontWeight.w700,
                      ),
                    )
                  : dayLabels.isNotEmpty
                  ? Container(
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      decoration: BoxDecoration(
                        color: Color(dayLabels.first.colorValue)
                            .withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        dayLabels.length > 1
                            ? '${dayLabels.first.text} +${dayLabels.length - 1}'
                            : dayLabels.first.text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _examCard(
    BuildContext context,
    WidgetRef ref,
    Exam exam,
    StudyTheme preset,
  ) {
    final days = exam.daysLeft;
    final color = Color(subjectColors[exam.subject] ?? preset.seed.toARGB32());
    final label = days < 0
        ? '終了'
        : days == 0
        ? '今日！'
        : 'あと $days 日';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [color.withValues(alpha: 0.8), color],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.35),
            blurRadius: 14,
            offset: const Offset(0, 5),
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
                  exam.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  '${exam.subject} ・ ${exam.date.month}月${exam.date.day}日',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.9)),
                ),
              ],
            ),
          ),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w900,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline, color: Colors.white),
            tooltip: '削除',
            onPressed: () => ref.read(libraryProvider.notifier).mutate((lib) {
              lib.exams.removeWhere((e) => e.id == exam.id);
              lib.tasks.removeWhere((t) => t.examId == exam.id);
            }),
          ),
        ],
      ),
    );
  }

  List<Widget> _taskTiles(
    BuildContext context,
    WidgetRef ref,
    Library lib,
    Exam exam,
  ) {
    final tasks = lib.tasks.where((t) => t.examId == exam.id).toList();
    if (tasks.isEmpty) return const [];
    final done = tasks.where((t) => t.done).length;
    return [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          children: [
            Expanded(
              child: LinearProgressIndicator(
                value: done / tasks.length,
                minHeight: 8,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            const SizedBox(width: 12),
            Text('$done / ${tasks.length} 完了'),
          ],
        ),
      ),
      for (final t in tasks) _taskTile(ref, t),
    ];
  }

  Widget _taskTile(WidgetRef ref, StudyTask t) {
    final notifier = ref.read(libraryProvider.notifier);
    final subtitle = [
      t.subject,
      if (t.date != null) '${t.date!.month}月${t.date!.day}日',
    ].join(' ・ ');
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 3),
      child: CheckboxListTile(
        value: t.done,
        onChanged: (v) => notifier.mutate((_) => t.done = v ?? false),
        title: Text(
          t.title,
          style: TextStyle(
            decoration: t.done ? TextDecoration.lineThrough : null,
            color: t.done ? Colors.grey : null,
          ),
        ),
        subtitle: Text(subtitle),
        secondary: IconButton(
          icon: const Icon(Icons.close, size: 18),
          onPressed: () => notifier.mutate(
            (lib) => lib.tasks.removeWhere((x) => x.id == t.id),
          ),
        ),
        controlAffinity: ListTileControlAffinity.leading,
      ),
    );
  }

  /// Add/edit a colored label stuck on the selected day.
  Future<void> _labelDialog(
    BuildContext context,
    WidgetRef ref, {
    DayLabel? existing,
  }) async {
    final ctrl = TextEditingController(text: existing?.text ?? '');
    var colorValue = existing?.colorValue ?? _eventColors[1];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(existing == null ? 'ラベルを貼る' : 'ラベルを編集'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _dateLabel(existing?.date ?? _selected),
                style: const TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: ctrl,
                decoration: const InputDecoration(
                  labelText: 'ラベルの文字（例: 提出日、遠足、締切）',
                ),
                autofocus: true,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => Navigator.pop(ctx, true),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in _eventColors)
                    InkWell(
                      onTap: () => setState(() => colorValue = c),
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: Color(c),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: colorValue == c
                                ? Colors.black87
                                : Colors.black12,
                            width: colorValue == c ? 2.5 : 1,
                          ),
                        ),
                        child: colorValue == c
                            ? const Icon(
                                Icons.check,
                                size: 16,
                                color: Colors.white,
                              )
                            : null,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Color(colorValue).withValues(alpha: 0.3),
                  border: Border.all(color: Color(colorValue)),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  ctrl.text.trim().isEmpty ? 'プレビュー' : ctrl.text.trim(),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          actions: [
            if (existing != null)
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx, false);
                  ref
                      .read(libraryProvider.notifier)
                      .mutate(
                        (lib) => lib.dayLabels.removeWhere(
                          (l) => l.id == existing.id,
                        ),
                      );
                },
                child: const Text('はがす', style: TextStyle(color: Colors.red)),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('キャンセル'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(existing == null ? '貼る' : '保存'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || ctrl.text.trim().isEmpty) return;
    ref.read(libraryProvider.notifier).mutate((lib) {
      if (existing == null) {
        lib.dayLabels.add(
          DayLabel(
            date: _selected,
            text: ctrl.text.trim(),
            colorValue: colorValue,
          ),
        );
      } else {
        existing
          ..text = ctrl.text.trim()
          ..colorValue = colorValue;
      }
    });
  }

  Future<void> _addExam(
    BuildContext context,
    WidgetRef ref, {
    DateTime? initialDate,
  }) async {
    final titleCtrl = TextEditingController();
    final subjectCtrl = TextEditingController();
    var subject = '数学';
    var date = initialDate ?? DateTime.now().add(const Duration(days: 14));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('テストを追加'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(
                  labelText: '名前（例: 2学期 期末テスト）',
                ),
                autofocus: true,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: subjectCtrl,
                decoration: const InputDecoration(
                  labelText: '教科を自由入力（空欄なら下の選択）',
                  hintText: '例: 情報、家庭科、英検',
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  DropdownButton<String>(
                    value: subject,
                    items: subjectColors.keys
                        .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                        .toList(),
                    onChanged: (v) => setState(() => subject = v ?? subject),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    icon: const Icon(Icons.calendar_month),
                    label: Text('${date.month}月${date.day}日'),
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: date,
                        firstDate: DateTime.now().subtract(
                          const Duration(days: 30),
                        ),
                        lastDate: DateTime.now().add(const Duration(days: 730)),
                      );
                      if (picked != null) setState(() => date = picked);
                    },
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
              child: const Text('追加'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && titleCtrl.text.trim().isNotEmpty) {
      ref.read(libraryProvider.notifier).mutate((lib) {
        lib.exams.add(
          Exam(
            title: titleCtrl.text.trim(),
            date: date,
            subject: subjectCtrl.text.trim().isEmpty
                ? subject
                : subjectCtrl.text.trim(),
          ),
        );
      });
      setState(() {
        _selected = DateTime(date.year, date.month, date.day);
        _month = DateTime(date.year, date.month);
      });
    }
  }

  Future<void> _addTask(
    BuildContext context,
    WidgetRef ref, {
    Exam? exam,
    DateTime? date,
  }) async {
    final ctrl = TextEditingController();
    var taskDate = date;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('やることを追加'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: ctrl,
                decoration: const InputDecoration(
                  labelText: '内容（例: ワーク p.40〜55）',
                ),
                autofocus: true,
                onSubmitted: (_) => Navigator.pop(ctx, true),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.calendar_month, size: 20),
                  const SizedBox(width: 6),
                  Text(
                    taskDate == null
                        ? '日付なし'
                        : '${taskDate!.month}月${taskDate!.day}日',
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: taskDate ?? DateTime.now(),
                        firstDate: DateTime.now().subtract(
                          const Duration(days: 30),
                        ),
                        lastDate: DateTime.now().add(const Duration(days: 730)),
                      );
                      if (picked != null) setState(() => taskDate = picked);
                    },
                    child: const Text('日付を選ぶ'),
                  ),
                  if (taskDate != null)
                    TextButton(
                      onPressed: () => setState(() => taskDate = null),
                      child: const Text('なし'),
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
              child: const Text('追加'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && ctrl.text.trim().isNotEmpty) {
      ref.read(libraryProvider.notifier).mutate((lib) {
        lib.tasks.add(
          StudyTask(
            title: ctrl.text.trim(),
            examId: exam?.id,
            subject: exam?.subject ?? 'その他',
            date: taskDate,
          ),
        );
      });
    }
  }

  static String _weekdayLabel(DateTime d) =>
      const ['月', '火', '水', '木', '金', '土', '日'][d.weekday - 1];

  static String _dateLabel(DateTime d) =>
      '${d.year}年${d.month}月${d.day}日（${_weekdayLabel(d)}）';

  /// Color choices for events (null = subject color).
  static const _eventColors = <int>[
    0xFFE05252,
    0xFFF28BA8,
    0xFFE08A2E,
    0xFFF2C94C,
    0xFF6BAE3F,
    0xFF2FA36B,
    0xFF2E8FB8,
    0xFF4C7DD9,
    0xFF7A5FD0,
    0xFFB388D9,
    0xFFA66A4A,
    0xFF8A93A6,
  ];

  Widget _eventTile(
    BuildContext context,
    WidgetRef ref,
    Library lib,
    ScheduleEvent event,
  ) {
    final color = Color(
      event.colorValue ?? subjectColors[event.subject] ?? 0xFF8A93A6,
    );
    final subtitle = [
      event.timeLabel,
      event.subject,
      if (event.memo.isNotEmpty) event.memo,
    ].join(' ・ ');
    final seriesCount = event.repeatGroupId == null
        ? 0
        : lib.events
              .where((e) => e.repeatGroupId == event.repeatGroupId)
              .length;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 3),
      child: ListTile(
        leading: Container(
          width: 6,
          height: 40,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(999),
          ),
        ),
        title: Row(
          children: [
            Flexible(child: Text(event.title, overflow: TextOverflow.ellipsis)),
            if (event.repeatGroupId != null) ...[
              const SizedBox(width: 6),
              const Icon(Icons.repeat, size: 15, color: Colors.grey),
            ],
          ],
        ),
        subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
        onTap: () => _eventDialog(context, ref, existing: event),
        trailing: PopupMenuButton<String>(
          tooltip: '予定の操作',
          onSelected: (v) {
            if (v == 'edit') _eventDialog(context, ref, existing: event);
            if (v == 'delete') _deleteEvent(context, ref, event);
            if (v == 'deleteSeries') {
              _deleteSeries(context, ref, event, seriesCount);
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'edit', child: Text('編集')),
            const PopupMenuItem(value: 'delete', child: Text('この予定を削除')),
            if (event.repeatGroupId != null)
              PopupMenuItem(
                value: 'deleteSeries',
                child: Text('この繰り返しをすべて削除（$seriesCount件）'),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _deleteEvent(
    BuildContext context,
    WidgetRef ref,
    ScheduleEvent event,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('予定を削除'),
        content: Text('「${event.title}」（${_dateLabel(event.date)}）を削除しますか？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('削除'),
          ),
        ],
      ),
    );
    if (ok == true) {
      ref
          .read(libraryProvider.notifier)
          .mutate((lib) => lib.events.removeWhere((e) => e.id == event.id));
    }
  }

  Future<void> _deleteSeries(
    BuildContext context,
    WidgetRef ref,
    ScheduleEvent event,
    int count,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('繰り返しをすべて削除'),
        content: Text('「${event.title}」の繰り返し予定 $count件をすべて削除しますか？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('すべて削除'),
          ),
        ],
      ),
    );
    if (ok == true) {
      ref
          .read(libraryProvider.notifier)
          .mutate(
            (lib) => lib.events.removeWhere(
              (e) => e.repeatGroupId == event.repeatGroupId,
            ),
          );
    }
  }

  Widget _subjectAndColorRow({
    required String subject,
    required int? colorValue,
    required void Function(String subject, int? colorValue) onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text('教科'),
            const SizedBox(width: 12),
            DropdownButton<String>(
              value: subjectColors.containsKey(subject) ? subject : 'その他',
              items: subjectColors.keys
                  .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                  .toList(),
              onChanged: (v) => onChanged(v ?? subject, colorValue),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ChoiceChip(
              label: const Text('教科色'),
              selected: colorValue == null,
              onSelected: (_) => onChanged(subject, null),
            ),
            for (final c in _eventColors)
              InkWell(
                onTap: () => onChanged(subject, c),
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: Color(c),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: colorValue == c ? Colors.black87 : Colors.black12,
                      width: colorValue == c ? 2.5 : 1,
                    ),
                  ),
                  child: colorValue == c
                      ? const Icon(Icons.check, size: 16, color: Colors.white)
                      : null,
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _timeRow({
    required BuildContext context,
    required bool hasTime,
    required TimeOfDay time,
    required void Function(bool hasTime, TimeOfDay time) onChanged,
  }) {
    return Row(
      children: [
        const Icon(Icons.schedule, size: 20),
        const SizedBox(width: 6),
        const Text('時刻'),
        Switch(value: hasTime, onChanged: (v) => onChanged(v, time)),
        if (hasTime)
          TextButton(
            onPressed: () async {
              final picked = await showTimePicker(
                context: context,
                initialTime: time,
              );
              if (picked != null) onChanged(true, picked);
            },
            child: Text(time.format(context)),
          )
        else
          const Text('終日', style: TextStyle(color: Colors.grey)),
      ],
    );
  }

  Future<DateTime?> _pickDate(BuildContext context, DateTime initial) {
    final now = DateTime.now();
    return showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
    );
  }

  /// Add a new event on [initialDate], or edit [existing].
  Future<void> _eventDialog(
    BuildContext context,
    WidgetRef ref, {
    DateTime? initialDate,
    ScheduleEvent? existing,
  }) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final memoCtrl = TextEditingController(text: existing?.memo ?? '');
    var date = existing?.date ?? initialDate ?? _selected;
    var subject = existing?.subject ?? 'その他';
    int? colorValue = existing?.colorValue;
    var hasTime = existing?.startMinutes != null;
    var time = existing?.startMinutes != null
        ? TimeOfDay(
            hour: existing!.startMinutes! ~/ 60,
            minute: existing.startMinutes! % 60,
          )
        : const TimeOfDay(hour: 16, minute: 0);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(existing == null ? '予定を追加' : '予定を編集'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'タイトル（例: 塾・数学）'),
                  autofocus: true,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.calendar_month, size: 20),
                    const SizedBox(width: 6),
                    Expanded(child: Text(_dateLabel(date))),
                    TextButton(
                      onPressed: () async {
                        final picked = await _pickDate(ctx, date);
                        if (picked != null) setState(() => date = picked);
                      },
                      child: const Text('日付を選ぶ'),
                    ),
                  ],
                ),
                _timeRow(
                  context: ctx,
                  hasTime: hasTime,
                  time: time,
                  onChanged: (h, t) => setState(() {
                    hasTime = h;
                    time = t;
                  }),
                ),
                _subjectAndColorRow(
                  subject: subject,
                  colorValue: colorValue,
                  onChanged: (s, c) => setState(() {
                    subject = s;
                    colorValue = c;
                  }),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: memoCtrl,
                  decoration: const InputDecoration(labelText: 'メモ（任意）'),
                  maxLines: 2,
                ),
                if (existing?.repeatGroupId != null)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                      '毎週の繰り返しの1件です。編集はこの日だけに反映されます。',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            if (existing != null)
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx, false);
                  _deleteEvent(context, ref, existing);
                },
                child: const Text('削除', style: TextStyle(color: Colors.red)),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('キャンセル'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(existing == null ? '追加' : '保存'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || titleCtrl.text.trim().isEmpty) return;
    final startMinutes = hasTime ? time.hour * 60 + time.minute : null;
    ref.read(libraryProvider.notifier).mutate((lib) {
      if (existing == null) {
        lib.events.add(
          ScheduleEvent(
            title: titleCtrl.text.trim(),
            date: DateTime(date.year, date.month, date.day),
            startMinutes: startMinutes,
            subject: subject,
            colorValue: colorValue,
            memo: memoCtrl.text.trim(),
          ),
        );
      } else {
        existing
          ..title = titleCtrl.text.trim()
          ..date = DateTime(date.year, date.month, date.day)
          ..startMinutes = startMinutes
          ..subject = subject
          ..colorValue = colorValue
          ..memo = memoCtrl.text.trim();
      }
    });
    setState(() {
      _selected = DateTime(date.year, date.month, date.day);
      _month = DateTime(date.year, date.month);
    });
  }

  /// Bulk-create a weekly event: chosen weekdays within a date range.
  Future<void> _addWeeklyEvents(BuildContext context, WidgetRef ref) async {
    final titleCtrl = TextEditingController();
    final memoCtrl = TextEditingController();
    final weekdays = <int>{_selected.weekday};
    var start = _selected;
    var end = _selected.add(const Duration(days: 90));
    var subject = 'その他';
    int? colorValue;
    var hasTime = true;
    var time = const TimeOfDay(hour: 16, minute: 0);
    const maxCount = 500;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final dates = weeklyEventDates(
            weekdays: weekdays,
            start: start,
            end: end,
          );
          final valid = dates.isNotEmpty && dates.length <= maxCount;
          return AlertDialog(
            title: const Text('毎週の予定を追加'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'タイトル（例: 塾・英語）',
                    ),
                    autofocus: true,
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 12),
                  const Text('曜日（複数選べます）'),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final (label, value) in const [
                        ('日', DateTime.sunday),
                        ('月', DateTime.monday),
                        ('火', DateTime.tuesday),
                        ('水', DateTime.wednesday),
                        ('木', DateTime.thursday),
                        ('金', DateTime.friday),
                        ('土', DateTime.saturday),
                      ])
                        FilterChip(
                          label: Text(label),
                          selected: weekdays.contains(value),
                          onSelected: (sel) => setState(() {
                            if (sel) {
                              weekdays.add(value);
                            } else {
                              weekdays.remove(value);
                            }
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(Icons.date_range, size: 20),
                      const SizedBox(width: 6),
                      const Text('期間'),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          onPressed: () async {
                            final picked = await _pickDate(ctx, start);
                            if (picked != null) {
                              setState(() {
                                start = picked;
                                if (end.isBefore(start)) end = start;
                              });
                            }
                          },
                          child: Text(_dateLabel(start)),
                        ),
                      ),
                      const Text('〜'),
                      Expanded(
                        child: TextButton(
                          onPressed: () async {
                            final picked = await _pickDate(ctx, end);
                            if (picked != null) {
                              setState(() {
                                end = picked;
                                if (end.isBefore(start)) start = end;
                              });
                            }
                          },
                          child: Text(_dateLabel(end)),
                        ),
                      ),
                    ],
                  ),
                  _timeRow(
                    context: ctx,
                    hasTime: hasTime,
                    time: time,
                    onChanged: (h, t) => setState(() {
                      hasTime = h;
                      time = t;
                    }),
                  ),
                  _subjectAndColorRow(
                    subject: subject,
                    colorValue: colorValue,
                    onChanged: (s, c) => setState(() {
                      subject = s;
                      colorValue = c;
                    }),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: memoCtrl,
                    decoration: const InputDecoration(labelText: 'メモ（任意）'),
                    maxLines: 2,
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(ctx).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      dates.isEmpty
                          ? 'この期間・曜日では予定が作られません'
                          : dates.length > maxCount
                          ? '${dates.length}件になります。期間を短くしてください（最大$maxCount件）'
                          : '${dates.length}件の予定を作成します\n'
                                '${_dateLabel(dates.first)} 〜 ${_dateLabel(dates.last)}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('キャンセル'),
              ),
              FilledButton(
                onPressed: valid && titleCtrl.text.trim().isNotEmpty
                    ? () => Navigator.pop(ctx, true)
                    : null,
                child: Text('${dates.length}件を作成'),
              ),
            ],
          );
        },
      ),
    );
    if (ok != true || titleCtrl.text.trim().isEmpty) return;
    final dates = weeklyEventDates(weekdays: weekdays, start: start, end: end);
    if (dates.isEmpty || dates.length > maxCount) return;
    final groupId = newId();
    final startMinutes = hasTime ? time.hour * 60 + time.minute : null;
    ref.read(libraryProvider.notifier).mutate((lib) {
      for (final d in dates) {
        lib.events.add(
          ScheduleEvent(
            title: titleCtrl.text.trim(),
            date: d,
            startMinutes: startMinutes,
            subject: subject,
            colorValue: colorValue,
            memo: memoCtrl.text.trim(),
            repeatGroupId: groupId,
          ),
        );
      }
    });
    setState(() {
      _selected = dates.first;
      _month = DateTime(dates.first.year, dates.first.month);
    });
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('${dates.length}件の予定を追加しました')));
    }
  }
}
