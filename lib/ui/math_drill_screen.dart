import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../services/library_provider.dart';
import '../services/math_problem_generator.dart';
import '../services/problem_engine.dart';

/// Math drill generator UI: grade/unit/difficulty/count/seed ->
/// problems -> answer -> auto-grade (ProblemEngine) -> steps/hint/
/// explanation -> retry mistakes (same or fresh similar problems).
/// Results can go to a note, flashcards, or the problem-exercise list.
class MathDrillScreen extends ConsumerStatefulWidget {
  const MathDrillScreen({super.key});
  @override
  ConsumerState<MathDrillScreen> createState() => _MathDrillScreenState();
}

/// Approximate Japanese curriculum placement, for the grade filter.
const _gradeUnits = <String, List<MathUnit>>{
  '小学生': [
    MathUnit.arithmetic,
    MathUnit.decimalFraction,
    MathUnit.planeGeometry,
    MathUnit.solidGeometry,
    MathUnit.circle,
    MathUnit.combinatorics,
    MathUnit.statistics,
  ],
  '中1': [
    MathUnit.signedNumbers,
    MathUnit.algebraicExpression,
    MathUnit.linearEquation,
    MathUnit.planeGeometry,
    MathUnit.solidGeometry,
    MathUnit.statistics,
  ],
  '中2': [
    MathUnit.algebraicExpression,
    MathUnit.simultaneousEquations,
    MathUnit.linearFunction,
    MathUnit.probability,
    MathUnit.planeGeometry,
  ],
  '中3': [
    MathUnit.expansion,
    MathUnit.factorization,
    MathUnit.squareRoot,
    MathUnit.quadraticEquation,
    MathUnit.quadraticFunction,
    MathUnit.pythagoras,
    MathUnit.circle,
  ],
  '高校': [
    MathUnit.inequality,
    MathUnit.trigRatio,
    MathUnit.trigFunction,
    MathUnit.expLog,
    MathUnit.combinatorics,
    MathUnit.probability,
    MathUnit.sequence,
    MathUnit.vector,
    MathUnit.derivative,
    MathUnit.integral,
  ],
};

class _Attempt {
  _Attempt(this.problem);
  final MathProblem problem;
  final controller = TextEditingController();
  bool? correct;
  bool hintShown = false;
  bool stepsShown = false;
}

class _MathDrillScreenState extends ConsumerState<MathDrillScreen> {
  String _grade = 'すべて';
  MathUnit _unit = MathUnit.linearEquation;
  int _difficulty = 1;
  int _count = 5;
  final _seedController = TextEditingController(
    text: '${DateTime.now().millisecondsSinceEpoch % 100000}',
  );
  List<_Attempt> _attempts = [];

  @override
  void dispose() {
    _seedController.dispose();
    for (final a in _attempts) {
      a.controller.dispose();
    }
    super.dispose();
  }

  List<MathUnit> get _units =>
      _grade == 'すべて' ? MathUnit.values : _gradeUnits[_grade]!;

  void _generate({List<MathProblem>? fixed}) {
    final seed = int.tryParse(_seedController.text.trim()) ?? 1;
    final problems =
        fixed ??
        MathProblemGenerator.generateSet(
          _unit,
          difficulty: _difficulty,
          seed: seed,
          count: _count,
        );
    setState(() {
      for (final a in _attempts) {
        a.controller.dispose();
      }
      _attempts = [for (final p in problems) _Attempt(p)];
    });
  }

  bool _gradeAttempt(_Attempt attempt) {
    final score = ProblemEngine.grade(
      ProblemObject(
        question: attempt.problem.question,
        modelAnswer: attempt.problem.answer,
      ),
      attempt.controller.text,
    );
    return (score ?? 0) > 0;
  }

  void _gradeAll() {
    setState(() {
      for (final a in _attempts) {
        if (a.controller.text.trim().isNotEmpty) {
          a.correct = _gradeAttempt(a);
        }
      }
    });
  }

  List<_Attempt> get _wrong =>
      _attempts.where((a) => a.correct == false).toList();

  void _snack(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _insertIntoNote() async {
    if (_attempts.isEmpty) return;
    final lib = ref.read(libraryProvider.notifier).library;
    final notes = lib.notes.where((n) => !n.trashed).toList();
    if (notes.isEmpty) {
      _snack('ノートがありません。先にノートを作ってください');
      return;
    }
    var withAnswers = false;
    final note = await showDialog<Note>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => SimpleDialog(
          title: const Text('挿入先のノート（新しいページに追加）'),
          children: [
            SwitchListTile(
              title: const Text('解答・解説も付ける'),
              value: withAnswers,
              onChanged: (v) => setLocal(() => withAnswers = v),
            ),
            for (final n in notes)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, n),
                child: Text('${n.title}（${n.subject}）'),
              ),
          ],
        ),
      ),
    );
    if (note == null || !mounted) return;
    final buffer = StringBuffer()
      ..writeln('数学類題: ${_unit.label}（難易度$_difficulty）');
    for (var i = 0; i < _attempts.length; i++) {
      buffer.writeln('問${i + 1}. ${_attempts[i].problem.question}');
    }
    if (withAnswers) {
      buffer.writeln('\n--- 解答 ---');
      for (var i = 0; i < _attempts.length; i++) {
        final p = _attempts[i].problem;
        buffer
          ..writeln('問${i + 1}. ${p.answer}')
          ..writeln(p.steps.map((s) => '  $s').join('\n'));
      }
    }
    ref.read(libraryProvider.notifier).mutate((_) {
      note.pages.add(
        NotePage(
          texts: [
            TextItem(x: 48, y: 48, text: buffer.toString().trim(), size: 18),
          ],
        ),
      );
      note.updatedAt = DateTime.now();
    });
    _snack('「${note.title}」の新しいページに挿入しました');
  }

  void _toFlashcards({required bool wrongOnly}) {
    final targets = wrongOnly ? _wrong : _attempts;
    if (targets.isEmpty) {
      _snack(wrongOnly ? '間違えた問題がありません' : '先に問題を出題してください');
      return;
    }
    ref.read(libraryProvider.notifier).mutate((lib) {
      if (!lib.cardSubjects.contains('数学')) lib.cardSubjects.add('数学');
      if (!lib.cardUnits.any(
        (u) => u.subject == '数学' && u.name == _unit.label,
      )) {
        lib.cardUnits.add(CardUnit(subject: '数学', name: _unit.label));
      }
      lib.cards.addAll([
        for (final a in targets)
          Flashcard(
            front: a.problem.question,
            back: '${a.problem.answer}\n${a.problem.explanation}',
            subject: '数学',
            deck: _unit.label,
          ),
      ]);
    });
    _snack('${targets.length}枚を暗記カード（数学 / ${_unit.label}）に登録しました');
  }

  void _toProblemExercise() {
    if (_attempts.isEmpty) return;
    var added = 0;
    ref.read(libraryProvider.notifier).mutate((lib) {
      for (final a in _attempts) {
        final p = a.problem;
        final exists = lib.problems.any(
          (e) => e.question == p.question && e.sourceRef.contains('類題'),
        );
        if (exists) continue;
        lib.problems.add(
          ProblemObject(
            question: p.question,
            subject: '数学',
            unit: p.unit.label,
            difficulty: p.difficulty,
            modelAnswer: p.answer,
            explanation: '${p.steps.join('\n')}\n${p.explanation}',
            hints: [p.hint],
            sourceRef: '数学類題生成 seed=${p.seed}',
            tags: ['類題'],
          ),
        );
        added++;
      }
    });
    _snack(added == 0 ? 'すべて登録済みでした（重複のため追加なし）' : '$added問を問題演習に追加しました');
  }

  @override
  Widget build(BuildContext context) {
    final answered = _attempts.where((a) => a.correct != null).length;
    final correctCount = _attempts.where((a) => a.correct == true).length;
    return Scaffold(
      appBar: AppBar(title: const Text('数学の類題生成')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('学年', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            children: [
              for (final grade in ['すべて', ..._gradeUnits.keys])
                ChoiceChip(
                  label: Text(grade),
                  selected: _grade == grade,
                  onSelected: (_) => setState(() {
                    _grade = grade;
                    if (!_units.contains(_unit)) _unit = _units.first;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: DropdownButtonFormField<MathUnit>(
                  initialValue: _unit,
                  decoration: const InputDecoration(
                    labelText: '単元',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final u in _units)
                      DropdownMenuItem(value: u, child: Text(u.label)),
                  ],
                  onChanged: (v) => setState(() => _unit = v ?? _unit),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _seedController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'シード（同じ値で同じ問題）',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      tooltip: 'ランダム',
                      icon: const Icon(Icons.casino_outlined),
                      onPressed: () => setState(
                        () => _seedController.text =
                            '${math.Random().nextInt(1000000)}',
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('難易度: '),
                  for (final d in [1, 2, 3])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(['基礎', '標準', '発展'][d - 1]),
                        selected: _difficulty == d,
                        onSelected: (_) => setState(() => _difficulty = d),
                      ),
                    ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('問題数: '),
                  IconButton(
                    icon: const Icon(Icons.remove),
                    onPressed: _count > 1
                        ? () => setState(() => _count--)
                        : null,
                  ),
                  Text('$_count'),
                  IconButton(
                    icon: const Icon(Icons.add),
                    onPressed: _count < 30
                        ? () => setState(() => _count++)
                        : null,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: () => _generate(),
            icon: const Icon(Icons.quiz_outlined),
            label: const Text('出題する'),
          ),
          if (_attempts.isNotEmpty) ...[
            const Divider(height: 32),
            Row(
              children: [
                Text(
                  answered == 0
                      ? '${_attempts.length}問'
                      : '$correctCount / $answered問 正解',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                FilledButton.icon(
                  onPressed: _gradeAll,
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text('採点する'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < _attempts.length; i++)
              _problemCard(i, _attempts[i]),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (_wrong.isNotEmpty) ...[
                  FilledButton.icon(
                    onPressed: () =>
                        _generate(fixed: [for (final a in _wrong) a.problem]),
                    icon: const Icon(Icons.replay_outlined),
                    label: Text('間違い${_wrong.length}問をもう一度'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      _seedController.text =
                          '${(int.tryParse(_seedController.text) ?? 1) + 104729}';
                      _generate();
                    },
                    icon: const Icon(Icons.shuffle_outlined),
                    label: const Text('類題を新しく出題'),
                  ),
                ],
                OutlinedButton.icon(
                  onPressed: _insertIntoNote,
                  icon: const Icon(Icons.note_add_outlined),
                  label: const Text('ノートへ挿入'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _toFlashcards(wrongOnly: false),
                  icon: const Icon(Icons.style_outlined),
                  label: const Text('暗記カード化'),
                ),
                if (_wrong.isNotEmpty)
                  OutlinedButton.icon(
                    onPressed: () => _toFlashcards(wrongOnly: true),
                    icon: const Icon(Icons.style_outlined),
                    label: const Text('間違いだけカード化'),
                  ),
                OutlinedButton.icon(
                  onPressed: _toProblemExercise,
                  icon: const Icon(Icons.assignment_outlined),
                  label: const Text('問題演習に追加'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _problemCard(int index, _Attempt attempt) {
    final p = attempt.problem;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    '問${index + 1}. ${p.question}',
                    style: const TextStyle(fontSize: 16),
                  ),
                ),
                if (attempt.correct != null)
                  Icon(
                    attempt.correct!
                        ? Icons.check_circle
                        : Icons.cancel_outlined,
                    color: attempt.correct! ? Colors.green : Colors.red,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: attempt.controller,
                    decoration: const InputDecoration(
                      labelText: '答え（例: x = 3、3/4、36π）',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onSubmitted: (_) => setState(
                      () => attempt.correct = _gradeAttempt(attempt),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: () =>
                      setState(() => attempt.correct = _gradeAttempt(attempt)),
                  child: const Text('採点'),
                ),
              ],
            ),
            Wrap(
              spacing: 4,
              children: [
                TextButton.icon(
                  icon: const Icon(Icons.lightbulb_outline, size: 18),
                  label: const Text('ヒント'),
                  onPressed: () =>
                      setState(() => attempt.hintShown = !attempt.hintShown),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.list_alt_outlined, size: 18),
                  label: const Text('途中式・解説'),
                  onPressed: () =>
                      setState(() => attempt.stepsShown = !attempt.stepsShown),
                ),
              ],
            ),
            if (attempt.hintShown)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('ヒント: ${p.hint}'),
              ),
            if (attempt.correct != null && attempt.correct == false)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  '正解: ${p.answer}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            if (attempt.stepsShown) ...[
              for (final step in p.steps) Text('・$step'),
              const SizedBox(height: 4),
              Text(p.explanation),
            ],
          ],
        ),
      ),
    );
  }
}
