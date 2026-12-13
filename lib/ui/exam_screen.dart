import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../services/library_provider.dart';
import 'theme.dart';

/// Test preparation: exam countdowns and study tasks (Phase 3).
class ExamScreen extends ConsumerWidget {
  const ExamScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lib = ref.watch(libraryProvider);
    if (lib == null) return const Center(child: CircularProgressIndicator());
    final notifier = ref.read(libraryProvider.notifier);
    final exams = [...lib.exams]..sort((a, b) => a.date.compareTo(b.date));
    final preset = themeById(lib.settings.themeId);

    return Scaffold(
      appBar: AppBar(title: const Text('テスト対策')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addExam(context, ref),
        icon: const Icon(Icons.event),
        label: const Text('テストを追加'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          if (exams.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Text(
                'テストがまだ登録されていません\n右下の「テストを追加」から定期テストなどを登録しましょう',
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
                onPressed: () => _addTask(context, ref, exam),
                icon: const Icon(Icons.add_task),
                label: const Text('やることを追加'),
              ),
            ),
          ],
          if (lib.tasks.any((t) => t.examId == null)) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'その他のやること',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
            for (final t in lib.tasks.where((t) => t.examId == null))
              _taskTile(ref, t),
          ],
        ],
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
        subtitle: Text(t.subject),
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

  Future<void> _addExam(BuildContext context, WidgetRef ref) async {
    final titleCtrl = TextEditingController();
    var subject = '数学';
    var date = DateTime.now().add(const Duration(days: 14));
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
          Exam(title: titleCtrl.text.trim(), date: date, subject: subject),
        );
      });
    }
  }

  Future<void> _addTask(BuildContext context, WidgetRef ref, Exam exam) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('やることを追加'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(labelText: '内容（例: ワーク p.40〜55）'),
          autofocus: true,
          onSubmitted: (_) => Navigator.pop(ctx, true),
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
    );
    if (ok == true && ctrl.text.trim().isNotEmpty) {
      ref.read(libraryProvider.notifier).mutate((lib) {
        lib.tasks.add(
          StudyTask(
            title: ctrl.text.trim(),
            examId: exam.id,
            subject: exam.subject,
          ),
        );
      });
    }
  }
}
