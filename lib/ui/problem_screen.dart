import 'dart:async';
import 'theme.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../services/library_provider.dart';
import '../services/problem_engine.dart';

/// 問題オブジェクト一覧・編集・演習。
class ProblemScreen extends ConsumerStatefulWidget {
  const ProblemScreen({super.key});
  @override
  ConsumerState<ProblemScreen> createState() => _ProblemScreenState();
}

class _ProblemScreenState extends ConsumerState<ProblemScreen> {
  String? _subject;
  int? _difficulty;
  bool _weakOnly = false;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final lib = ref.watch(libraryProvider) ?? Library();
    final subjects = {for (final p in lib.problems) p.subject}.toList()..sort();
    final list = ProblemEngine.filter(
      lib.problems,
      subject: _subject,
      difficulty: _difficulty,
      weakOnly: _weakOnly,
      query: _query,
    );
    final st = ProblemEngine.stats(lib.problems);
    return Scaffold(
      appBar: AppBar(
        title: const Text('問題・復習'),
        actions: [
          IconButton(
            tooltip: '問題集',
            icon: const Icon(Icons.collections_bookmark_outlined),
            onPressed: () => _setsDialog(lib),
          ),
          IconButton(
            tooltip: '演習を始める',
            icon: const Icon(Icons.play_circle_outline),
            onPressed: list.isEmpty ? null : () => _startPractice(list),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editProblem(null),
        icon: const Icon(Icons.add),
        label: const Text('問題を登録'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: '問題・単元・タグを検索',
                      prefixIcon: Icon(Icons.search),
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '解答 ${st.answered}問 / 正答率 ${(st.accuracy * 100).round()}% / '
                  '${st.earned.toStringAsFixed(1)}/${st.total.toStringAsFixed(1)}点',
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('すべて'),
                  selected: _subject == null,
                  onSelected: (_) => setState(() => _subject = null),
                ),
                for (final s in subjects)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: ChoiceChip(
                      label: Text(s),
                      selected: _subject == s,
                      onSelected: (_) => setState(() => _subject = s),
                    ),
                  ),
                const SizedBox(width: 12),
                for (var d = 1; d <= 5; d++)
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: ChoiceChip(
                      label: Text('難易度$d'),
                      selected: _difficulty == d,
                      onSelected: (sel) =>
                          setState(() => _difficulty = sel ? d : null),
                    ),
                  ),
                const SizedBox(width: 12),
                FilterChip(
                  label: const Text('苦手のみ'),
                  selected: _weakOnly,
                  onSelected: (v) => setState(() => _weakOnly = v),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  icon: const Icon(Icons.shuffle, size: 18),
                  label: const Text('ランダム出題'),
                  onPressed: list.isEmpty
                      ? null
                      : () => _startPractice(ProblemEngine.shuffled(list)),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  icon: const Icon(Icons.replay, size: 18),
                  label: const Text('間違い再出題'),
                  onPressed: () {
                    final m = ProblemEngine.filter(
                      lib.problems,
                      mistakesOnly: true,
                    );
                    if (m.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('間違えた問題はありません')),
                      );
                    } else {
                      _startPractice(m);
                    }
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? const StudyEmptyState(
                    icon: Icons.quiz_outlined,
                    title: '問題がまだありません',
                    message: 'ノート画面のメニューから切り抜いて登録するか、右下のボタンで登録してください',
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                    itemCount: list.length,
                    itemBuilder: (ctx, i) {
                      final p = list[i];
                      return Card(
                        child: ListTile(
                          leading: Icon(
                            p.correct == true
                                ? Icons.check_circle
                                : p.correct == false
                                ? Icons.cancel
                                : Icons.help_outline,
                            color: p.correct == true
                                ? Colors.green
                                : p.correct == false
                                ? Colors.red
                                : null,
                          ),
                          title: Text(
                            p.question.isEmpty ? '（画像の問題）' : p.question,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            '${p.subject} ${p.unit} ${p.number} 難易度${p.difficulty} '
                            '${p.points}点 間違い${p.mistakeCount}回 '
                            '解答${p.attempts.length}回'
                            '${p.sourceRef.isEmpty ? '' : ' / ${p.sourceRef}'}',
                          ),
                          trailing: PopupMenuButton<String>(
                            onSelected: (v) {
                              if (v == 'edit') _editProblem(p);
                              if (v == 'practice') _startPractice([p]);
                              if (v == 'delete') {
                                ref.read(libraryProvider.notifier).mutate((l) {
                                  l.problems.removeWhere((e) => e.id == p.id);
                                  for (final s in l.problemSets) {
                                    s.problemIds.remove(p.id);
                                  }
                                });
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'practice',
                                child: Text('解く'),
                              ),
                              PopupMenuItem(value: 'edit', child: Text('編集')),
                              PopupMenuItem(value: 'delete', child: Text('削除')),
                            ],
                          ),
                          onTap: () => _startPractice([p]),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  void _startPractice(List<ProblemObject> problems) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ProblemPracticeScreen(problems: problems),
      ),
    );
  }

  Future<void> _setsDialog(Library lib) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('オリジナル問題集'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final s in lib.problemSets)
                  ListTile(
                    title: Text(s.name),
                    subtitle: Text('${s.problemIds.length}問'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.play_arrow),
                          onPressed: () {
                            final ps = lib.problems
                                .where((p) => s.problemIds.contains(p.id))
                                .toList();
                            Navigator.pop(ctx);
                            if (ps.isNotEmpty) _startPractice(ps);
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () {
                            ref
                                .read(libraryProvider.notifier)
                                .mutate(
                                  (l) => l.problemSets.removeWhere(
                                    (e) => e.id == s.id,
                                  ),
                                );
                            setLocal(() {});
                          },
                        ),
                      ],
                    ),
                  ),
                if (lib.problemSets.isEmpty) const Text('問題集はまだありません'),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('閉じる'),
            ),
            FilledButton(
              onPressed: () async {
                final name = await _askText(ctx, '問題集の名前');
                if (name == null || name.isEmpty) return;
                // Collect currently filtered problems into the set.
                final ids = ProblemEngine.filter(
                  lib.problems,
                  subject: _subject,
                  difficulty: _difficulty,
                  weakOnly: _weakOnly,
                ).map((p) => p.id).toList();
                ref
                    .read(libraryProvider.notifier)
                    .mutate(
                      (l) => l.problemSets.add(
                        ProblemSet(name: name, problemIds: ids),
                      ),
                    );
                setLocal(() {});
              },
              child: const Text('表示中の問題で作る'),
            ),
          ],
        ),
      ),
    );
  }

  Future<String?> _askText(BuildContext ctx, String title) {
    final c = TextEditingController();
    return showDialog<String>(
      context: ctx,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _editProblem(ProblemObject? existing) async {
    final p = existing ?? ProblemObject(question: '');
    final fields = <String, TextEditingController>{
      'question': TextEditingController(text: p.question),
      'subject': TextEditingController(text: p.subject),
      'unit': TextEditingController(text: p.unit),
      'number': TextEditingController(text: p.number),
      'points': TextEditingController(text: '${p.points}'),
      'model': TextEditingController(text: p.modelAnswer),
      'accepted': TextEditingController(text: p.acceptedAnswers.join(', ')),
      'explanation': TextEditingController(text: p.explanation),
      'hints': TextEditingController(text: p.hints.join('\n')),
      'memo': TextEditingController(text: p.memo),
      'tags': TextEditingController(text: p.tags.join(', ')),
      'source': TextEditingController(text: p.sourceRef),
    };
    var difficulty = p.difficulty;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(existing == null ? '問題を登録' : '問題を編集'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final e in [
                    ('question', '問題文'),
                    ('subject', '教科'),
                    ('unit', '単元'),
                    ('number', '問題番号'),
                    ('points', '配点'),
                    ('model', '模範解答'),
                    ('accepted', '別の正解（カンマ区切り）'),
                    ('explanation', '解説'),
                    ('hints', 'ヒント（1行に1つ、段階順）'),
                    ('memo', 'メモ'),
                    ('tags', 'タグ（カンマ区切り）'),
                    ('source', '元の教材（参照）'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: TextField(
                        controller: fields[e.$1],
                        maxLines: e.$1 == 'question' || e.$1 == 'explanation'
                            ? 3
                            : 1,
                        decoration: InputDecoration(
                          labelText: e.$2,
                          isDense: true,
                        ),
                      ),
                    ),
                  Row(
                    children: [
                      const Text('難易度'),
                      Expanded(
                        child: Slider(
                          value: difficulty.toDouble(),
                          min: 1,
                          max: 5,
                          divisions: 4,
                          label: '$difficulty',
                          onChanged: (v) =>
                              setLocal(() => difficulty = v.round()),
                        ),
                      ),
                      Text('$difficulty'),
                    ],
                  ),
                ],
              ),
            ),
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
    if (ok != true) return;
    ref.read(libraryProvider.notifier).mutate((lib) {
      p.question = fields['question']!.text.trim();
      p.subject = fields['subject']!.text.trim().isEmpty
          ? 'その他'
          : fields['subject']!.text.trim();
      p.unit = fields['unit']!.text.trim();
      p.number = fields['number']!.text.trim();
      p.points = double.tryParse(fields['points']!.text) ?? 1;
      p.modelAnswer = fields['model']!.text.trim();
      p.acceptedAnswers = fields['accepted']!.text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      p.explanation = fields['explanation']!.text.trim();
      p.hints = fields['hints']!.text
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      p.memo = fields['memo']!.text.trim();
      p.tags = fields['tags']!.text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      p.sourceRef = fields['source']!.text.trim();
      p.difficulty = difficulty;
      if (existing == null) lib.problems.add(p);
    });
  }
}

/// One practice session: answer, staged hints, grading, history compare.
class ProblemPracticeScreen extends ConsumerStatefulWidget {
  const ProblemPracticeScreen({super.key, required this.problems});
  final List<ProblemObject> problems;
  @override
  ConsumerState<ProblemPracticeScreen> createState() =>
      _ProblemPracticeScreenState();
}

class _ProblemPracticeScreenState extends ConsumerState<ProblemPracticeScreen> {
  int _index = 0;
  int _hintLevel = 0;
  bool _showExplanation = false;
  bool _showPast = false;
  bool _hidePart = false;
  bool _graded = false;
  double? _score;
  final _answer = TextEditingController();
  final Stopwatch _watch = Stopwatch()..start();
  Timer? _ticker;

  ProblemObject get _p => widget.problems[_index];

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _answer.dispose();
    super.dispose();
  }

  void _resetForNext() {
    _index++;
    _hintLevel = 0;
    _showExplanation = false;
    _showPast = false;
    _graded = false;
    _score = null;
    _answer.clear();
    _watch
      ..reset()
      ..start();
  }

  void _grade({bool? manualCorrect, double? manualScore}) {
    final auto = manualCorrect == null && manualScore == null
        ? ProblemEngine.grade(_p, _answer.text)
        : null;
    if (manualCorrect == null && manualScore == null && auto == null) {
      // Cannot auto-grade: ask for manual grading.
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('手動採点'),
          content: Text(
            '模範解答: ${_p.modelAnswer.isEmpty ? '（未登録）' : _p.modelAnswer}\n'
            'あなたの解答: ${_answer.text}',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                _grade(manualCorrect: false, manualScore: 0);
              },
              child: const Text('不正解'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                _grade(manualCorrect: false, manualScore: _p.points / 2);
              },
              child: const Text('部分点（半分）'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                _grade(manualCorrect: true, manualScore: _p.points);
              },
              child: const Text('正解'),
            ),
          ],
        ),
      );
      return;
    }
    final score = manualScore ?? auto ?? 0;
    final correct = manualCorrect ?? score >= _p.points;
    ref.read(libraryProvider.notifier).mutate((lib) {
      _p.myAnswer = _answer.text;
      _p.correct = correct;
      _p.attempts.add(
        ProblemAttempt(
          answer: _answer.text,
          at: DateTime.now(),
          correct: correct,
          score: score,
          seconds: _watch.elapsed.inSeconds,
          manual: manualCorrect != null,
        ),
      );
      _p.reviewHistory.add(DateTime.now());
    });
    setState(() {
      _graded = true;
      _score = score;
      _showExplanation = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    final question = _hidePart && p.question.length > 4
        ? '${p.question.substring(0, p.question.length ~/ 2)}……（部分隠し中）'
        : p.question;
    return Scaffold(
      appBar: AppBar(
        title: Text('演習 ${_index + 1}/${widget.problems.length}'),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text(
                '${_watch.elapsed.inMinutes}:${(_watch.elapsed.inSeconds % 60).toString().padLeft(2, '0')}',
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            '${p.subject} ${p.unit} ${p.number} 難易度${p.difficulty} ${p.points}点',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 8),
          if (p.imagePath != null && File(p.imagePath!).existsSync())
            Image.file(File(p.imagePath!)),
          SelectableText(
            question,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _answer,
            decoration: const InputDecoration(
              labelText: '解答',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _graded ? null : _grade(),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: _graded ? null : () => _grade(),
                icon: const Icon(Icons.grading),
                label: const Text('採点する'),
              ),
              OutlinedButton.icon(
                onPressed: _hintLevel < p.hints.length
                    ? () => setState(() => _hintLevel++)
                    : null,
                icon: const Icon(Icons.lightbulb_outline),
                label: Text('ヒント $_hintLevel/${p.hints.length}'),
              ),
              OutlinedButton(
                onPressed: () =>
                    setState(() => _showExplanation = !_showExplanation),
                child: Text(_showExplanation ? '解説を隠す' : '解説を見る'),
              ),
              OutlinedButton(
                onPressed: () => setState(() => _showPast = !_showPast),
                child: Text(_showPast ? '過去の解答を隠す' : '過去の解答と比較'),
              ),
              FilterChip(
                label: const Text('部分隠し'),
                selected: _hidePart,
                onSelected: (v) => setState(() => _hidePart = v),
              ),
              OutlinedButton.icon(
                onPressed: () => setState(() {
                  _answer.clear();
                  _graded = false;
                  _score = null;
                  _showExplanation = false;
                  _watch
                    ..reset()
                    ..start();
                }),
                icon: const Icon(Icons.replay),
                label: const Text('解き直す'),
              ),
            ],
          ),
          for (var i = 0; i < _hintLevel && i < p.hints.length; i++)
            Card(
              child: ListTile(
                leading: const Icon(Icons.lightbulb_outline),
                title: Text('ヒント${i + 1}'),
                subtitle: Text(p.hints[i]),
              ),
            ),
          if (_graded)
            Card(
              color: (_score ?? 0) >= p.points
                  ? Colors.green.shade50
                  : Colors.red.shade50,
              child: ListTile(
                title: Text(
                  (_score ?? 0) >= p.points
                      ? '正解！ ${_score}/${p.points}点'
                      : '${_score}/${p.points}点',
                ),
                subtitle: Text('模範解答: ${p.modelAnswer}'),
              ),
            ),
          if (_showExplanation && p.explanation.isNotEmpty)
            Card(
              child: ListTile(
                title: const Text('解説'),
                subtitle: Text(p.explanation),
              ),
            ),
          if (_showPast)
            Card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const ListTile(title: Text('解答履歴')),
                  for (final a in p.attempts.reversed)
                    ListTile(
                      dense: true,
                      leading: Icon(
                        a.correct == true ? Icons.check : Icons.close,
                        color: a.correct == true ? Colors.green : Colors.red,
                      ),
                      title: Text(a.answer),
                      subtitle: Text(
                        '${a.at.month}/${a.at.day} ${a.score}/${p.points}点 ${a.seconds}秒',
                      ),
                    ),
                  if (p.attempts.isEmpty)
                    const ListTile(title: Text('まだ解答履歴がありません')),
                ],
              ),
            ),
          const SizedBox(height: 20),
          if (_index + 1 < widget.problems.length)
            FilledButton(
              onPressed: () => setState(_resetForNext),
              child: const Text('次の問題へ'),
            )
          else
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('演習を終える'),
            ),
        ],
      ),
    );
  }
}
