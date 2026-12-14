import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/workbook_data.dart';
import '../models/models.dart';
import '../services/library_provider.dart';
import '../services/workbook_engine.dart';
import 'theme.dart';
import 'tts_screen.dart';

/// 問題集 wizard: one step per screen.
/// 学年: 学年か検定か → 何年生か → 教科 → 単元 → 問題
/// 検定: 学年か検定か → どの検定か → 何級か → 分野 → 問題
class WorkbookScreen extends ConsumerWidget {
  const WorkbookScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lib = ref.watch(libraryProvider);
    final progress =
        lib?.workbookProgress ?? const <String, WorkbookProgress>{};
    final index = workbookUnitIndex();
    final attempted = progress.entries
        .where((e) => e.value.attempts > 0 && index.containsKey(e.key))
        .toList();
    final recent = [...attempted]
      ..sort(
        (a, b) => (b.value.lastAt ?? DateTime(2000)).compareTo(
          a.value.lastAt ?? DateTime(2000),
        ),
      );
    final weak =
        attempted
            .where((e) => e.value.attempts >= 5 && e.value.rate < 0.7)
            .toList()
          ..sort((a, b) => a.value.rate.compareTo(b.value.rate));
    final recommended = <WbUnitRef>[
      for (final e in weak.take(3)) index[e.key]!,
    ];
    if (recommended.length < 3 && recent.isNotEmpty) {
      final ctx = index[recent.first.key]!.context.split(' ・ ').first;
      for (final r in index.values) {
        if (recommended.length >= 3) break;
        if (!r.context.startsWith(ctx)) continue;
        if ((progress[r.unit.id]?.attempts ?? 0) > 0) continue;
        if (recommended.any((x) => x.unit.id == r.unit.id)) continue;
        recommended.add(r);
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('問題集')),
      body: ListView(
        padding: const EdgeInsets.all(StudyTokens.spaceLg),
        children: [
          const _Breadcrumb(['問題集']),
          const SizedBox(height: StudyTokens.spaceMd),
          const _ExplainChoice(),
          const SizedBox(height: StudyTokens.spaceXl),
          Text(
            'どちらから選びますか？',
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: StudyTokens.spaceLg),
          _BigChoiceCard(
            icon: Icons.school_outlined,
            title: '学年から選ぶ',
            subtitle: '中1〜高3 ・ 教科と単元ごとに解く',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const _GradePickScreen()),
            ),
          ),
          const SizedBox(height: StudyTokens.spaceMd),
          _BigChoiceCard(
            icon: Icons.workspace_premium_outlined,
            title: '検定から選ぶ',
            subtitle: '漢検・数検・英検 ・ 級と分野ごとに解く',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const _ExamPickScreen()),
            ),
          ),
          if (recent.isNotEmpty) ...[
            const SizedBox(height: StudyTokens.spaceXl),
            _sectionTitle(context, '最近解いた単元'),
            for (final e in recent.take(3))
              _UnitTile(ref_: index[e.key]!, progress: e.value),
          ],
          if (weak.isNotEmpty) ...[
            const SizedBox(height: StudyTokens.spaceXl),
            _sectionTitle(context, '苦手な単元'),
            for (final e in weak.take(3))
              _UnitTile(ref_: index[e.key]!, progress: e.value),
          ],
          if (recommended.isNotEmpty) ...[
            const SizedBox(height: StudyTokens.spaceXl),
            _sectionTitle(context, 'おすすめ'),
            for (final r in recommended)
              _UnitTile(ref_: r, progress: progress[r.unit.id]),
          ],
        ],
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String title) => Padding(
    padding: const EdgeInsets.only(bottom: StudyTokens.spaceSm),
    child: Text(
      title,
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(fontWeight: FontWeight.w800),
    ),
  );
}

/// 説明あり/なし choice. Persisted in settings and remembered.
class _ExplainChoice extends ConsumerWidget {
  const _ExplainChoice();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final explain =
        ref.watch(libraryProvider)?.settings.workbookExplain ?? true;
    void set(bool v) => ref
        .read(libraryProvider.notifier)
        .mutate((lib) => lib.settings.workbookExplain = v);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '説明をつけますか？',
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: StudyTokens.spaceSm),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(
              value: true,
              icon: Icon(Icons.menu_book_outlined),
              label: Text('説明あり'),
            ),
            ButtonSegment(
              value: false,
              icon: Icon(Icons.bolt_outlined),
              label: Text('説明なし'),
            ),
          ],
          selected: {explain},
          onSelectionChanged: (s) => set(s.first),
        ),
        const SizedBox(height: StudyTokens.spaceSm),
        Text(
          explain
              ? '単元の要点まとめを見てから問題を解きます。答えた後の解説も表示します。'
              : 'すぐに問題から始めます。解説は「解説を見る」や結果画面で後から確認できます。',
        ),
      ],
    );
  }
}

/// Current position, e.g. 問題集 ＞ 中2 ＞ 数学.
class _Breadcrumb extends StatelessWidget {
  const _Breadcrumb(this.path);
  final List<String> path;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (var i = 0; i < path.length; i++) ...[
          if (i > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Icon(
                Icons.chevron_right,
                size: 16,
                color: scheme.onSurfaceVariant,
              ),
            ),
          Text(
            path[i],
            style: TextStyle(
              fontWeight: i == path.length - 1
                  ? FontWeight.w800
                  : FontWeight.w500,
              color: i == path.length - 1
                  ? scheme.primary
                  : scheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _BigChoiceCard extends StatelessWidget {
  const _BigChoiceCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.color,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = color ?? scheme.primary;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(StudyTokens.of(context).cardRadius),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: StudyTokens.spaceLg,
            vertical: 22,
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: c.withValues(alpha: 0.15),
                child: Icon(icon, size: 30, color: c),
              ),
              const SizedBox(width: StudyTokens.spaceLg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text(subtitle),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, size: 28),
            ],
          ),
        ),
      ),
    );
  }
}

class _StepScaffold extends StatelessWidget {
  const _StepScaffold({
    required this.title,
    required this.path,
    required this.question,
    required this.children,
  });
  final String title;
  final List<String> path;
  final String question;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.all(StudyTokens.spaceLg),
        children: [
          _Breadcrumb(path),
          const SizedBox(height: StudyTokens.spaceMd),
          Text(
            question,
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: StudyTokens.spaceLg),
          ...children,
        ],
      ),
    );
  }
}

// ---- grade route ---------------------------------------------------------

class _GradePickScreen extends StatelessWidget {
  const _GradePickScreen();

  @override
  Widget build(BuildContext context) {
    return _StepScaffold(
      title: '学年を選ぶ',
      path: const ['問題集', '学年'],
      question: '何年生ですか？',
      children: [
        for (final grade in workbookGrades) ...[
          _BigChoiceCard(
            icon: Icons.school_outlined,
            title: grade.label,
            subtitle:
                '${grade.subjects.map((s) => s.name).join('・')}（${grade.subjects.fold(0, (a, s) => a + s.units.length)}単元）',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => _SubjectPickScreen(grade: grade),
              ),
            ),
          ),
          const SizedBox(height: StudyTokens.spaceMd),
        ],
      ],
    );
  }
}

class _SubjectPickScreen extends ConsumerWidget {
  const _SubjectPickScreen({required this.grade});
  final WbGrade grade;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress =
        ref.watch(libraryProvider)?.workbookProgress ??
        const <String, WorkbookProgress>{};
    return _StepScaffold(
      title: '${grade.label}の教科',
      path: ['問題集', grade.label],
      question: 'どの教科を解きますか？',
      children: [
        for (final subject in grade.subjects) ...[
          _BigChoiceCard(
            icon: Icons.book_outlined,
            color: subjectColor(subject.name),
            title: subject.name,
            subtitle: _subjectSubtitle(subject, progress),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => _UnitPickScreen(grade: grade, subject: subject),
              ),
            ),
          ),
          const SizedBox(height: StudyTokens.spaceMd),
        ],
      ],
    );
  }

  String _subjectSubtitle(
    WbSubject subject,
    Map<String, WorkbookProgress> progress,
  ) {
    var attempts = 0;
    var correct = 0;
    for (final u in subject.units) {
      final p = progress[u.id];
      if (p != null) {
        attempts += p.attempts;
        correct += p.correct;
      }
    }
    final base = '${subject.units.length}単元';
    if (attempts == 0) return base;
    return '$base ・ $attempts問中$correct問正解（${(correct / attempts * 100).round()}%）';
  }
}

class _UnitPickScreen extends ConsumerWidget {
  const _UnitPickScreen({required this.grade, required this.subject});
  final WbGrade grade;
  final WbSubject subject;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress =
        ref.watch(libraryProvider)?.workbookProgress ??
        const <String, WorkbookProgress>{};
    return _StepScaffold(
      title: '${grade.label} ${subject.name}',
      path: ['問題集', grade.label, subject.name],
      question: 'どの単元を解きますか？',
      children: [
        for (final unit in subject.units)
          _UnitTile(
            ref_: WbUnitRef(
              unit,
              '${grade.label} ・ ${subject.name}',
              subject.name,
            ),
            progress: progress[unit.id],
          ),
      ],
    );
  }
}

// ---- exam route ------------------------------------------------------------

class _ExamPickScreen extends StatelessWidget {
  const _ExamPickScreen();

  @override
  Widget build(BuildContext context) {
    return _StepScaffold(
      title: '検定を選ぶ',
      path: const ['問題集', '検定'],
      question: 'どの検定ですか？',
      children: [
        for (final exam in workbookExams) ...[
          _BigChoiceCard(
            icon: exam.id == 'kanken'
                ? Icons.translate_outlined
                : exam.id == 'suken'
                ? Icons.calculate_outlined
                : Icons.language_outlined,
            title: exam.label,
            subtitle:
                '${exam.description} ・ ${exam.levels.first.label}〜${exam.levels.last.label}',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => _LevelPickScreen(exam: exam)),
            ),
          ),
          const SizedBox(height: StudyTokens.spaceMd),
        ],
      ],
    );
  }
}

class _LevelPickScreen extends StatelessWidget {
  const _LevelPickScreen({required this.exam});
  final WbExam exam;

  @override
  Widget build(BuildContext context) {
    return _StepScaffold(
      title: '${exam.label}の級',
      path: ['問題集', exam.label],
      question: '何級を解きますか？',
      children: [
        for (final level in exam.levels) ...[
          _BigChoiceCard(
            icon: Icons.workspace_premium_outlined,
            title: level.label,
            subtitle: level.note,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => _FieldPickScreen(exam: exam, level: level),
              ),
            ),
          ),
          const SizedBox(height: StudyTokens.spaceMd),
        ],
      ],
    );
  }
}

class _FieldPickScreen extends ConsumerWidget {
  const _FieldPickScreen({required this.exam, required this.level});
  final WbExam exam;
  final WbExamLevel level;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress =
        ref.watch(libraryProvider)?.workbookProgress ??
        const <String, WorkbookProgress>{};
    return _StepScaffold(
      title: '${exam.label} ${level.label}',
      path: ['問題集', exam.label, level.label],
      question: 'どの分野を解きますか？',
      children: [
        for (final unit in level.fields)
          _UnitTile(
            ref_: WbUnitRef(unit, '${exam.label} ${level.label}', exam.label),
            progress: progress[unit.id],
          ),
      ],
    );
  }
}

// ---- unit tile + start -----------------------------------------------------

class _UnitTile extends StatelessWidget {
  const _UnitTile({required this.ref_, required this.progress});
  final WbUnitRef ref_;
  final WorkbookProgress? progress;

  @override
  Widget build(BuildContext context) {
    final unit = ref_.unit;
    final p = progress;
    final supply = unit.supplyLabel(workbookBankCount(unit));
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: StudyTokens.spaceLg,
          vertical: StudyTokens.spaceSm,
        ),
        title: Text(
          unit.name,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              p == null || p.attempts == 0
                  ? '$supply'
                  : '$supply ・ ${p.attempts}問中${p.correct}問正解（${(p.rate * 100).round()}%）',
            ),
            if (p != null && p.attempts > 0) ...[
              const SizedBox(height: 6),
              LinearProgressIndicator(
                value: p.rate,
                minHeight: 6,
                borderRadius: BorderRadius.circular(999),
              ),
            ],
          ],
        ),
        trailing: const Icon(Icons.chevron_right, size: 28),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => _StartScreen(ref_: ref_)),
        ),
      ),
    );
  }
}

/// Final wizard step before the questions: mode and count.
class _StartScreen extends ConsumerStatefulWidget {
  const _StartScreen({required this.ref_});
  final WbUnitRef ref_;

  @override
  ConsumerState<_StartScreen> createState() => _StartScreenState();
}

class _StartScreenState extends ConsumerState<_StartScreen> {
  bool _testMode = false;
  int _count = 10;

  @override
  Widget build(BuildContext context) {
    final ref_ = widget.ref_;
    return _StepScaffold(
      title: ref_.unit.name,
      path: ['問題集', ...ref_.context.split(' ・ '), ref_.unit.name],
      question: '解き方を選んでスタート',
      children: [
        const _ExplainChoice(),
        const SizedBox(height: StudyTokens.spaceLg),
        _BigChoiceCard(
          icon: Icons.edit_note_outlined,
          title: '練習',
          subtitle: '1問ずつ採点して、すぐに解説を見られます',
          color: _testMode ? Colors.grey : null,
          onTap: () => setState(() => _testMode = false),
        ),
        const SizedBox(height: StudyTokens.spaceMd),
        _BigChoiceCard(
          icon: Icons.timer_outlined,
          title: '単元テスト',
          subtitle: '全部解いてからまとめて採点します',
          color: _testMode ? null : Colors.grey,
          onTap: () => setState(() => _testMode = true),
        ),
        const SizedBox(height: StudyTokens.spaceLg),
        Text(
          '問題数',
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: StudyTokens.spaceSm),
        Wrap(
          spacing: StudyTokens.spaceSm,
          children: [
            for (final c in [5, 10, 20])
              ChoiceChip(
                label: Text('$c問', style: const TextStyle(fontSize: 16)),
                selected: _count == c,
                onSelected: (_) => setState(() => _count = c),
              ),
          ],
        ),
        const SizedBox(height: StudyTokens.spaceXl),
        FilledButton.icon(
          icon: const Icon(Icons.play_arrow),
          label: const Text('スタート', style: TextStyle(fontSize: 18)),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 18),
          ),
          onPressed: () {
            final explain =
                ref.read(libraryProvider)?.settings.workbookExplain ?? true;
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => explain
                    ? _ExplanationScreen(
                        ref_: ref_,
                        count: _count,
                        testMode: _testMode,
                      )
                    : WorkbookQuizScreen(
                        ref_: ref_,
                        count: _count,
                        testMode: _testMode,
                        explain: false,
                      ),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// 要点まとめ shown before the questions when 説明あり is chosen.
class _ExplanationScreen extends StatelessWidget {
  const _ExplanationScreen({
    required this.ref_,
    required this.count,
    required this.testMode,
  });
  final WbUnitRef ref_;
  final int count;
  final bool testMode;

  @override
  Widget build(BuildContext context) {
    return _StepScaffold(
      title: '${ref_.unit.name}の説明',
      path: ['問題集', ...ref_.context.split(' ・ '), ref_.unit.name, '説明'],
      question: '要点まとめ',
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(StudyTokens.spaceLg),
            child: Text(
              WorkbookEngine.explanationFor(ref_.unit),
              style: Theme.of(context).textTheme.bodyLarge
                  ?.copyWith(height: 1.8),
            ),
          ),
        ),
        const SizedBox(height: StudyTokens.spaceXl),
        FilledButton.icon(
          icon: const Icon(Icons.play_arrow),
          label: const Text('問題を始める', style: TextStyle(fontSize: 18)),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 18),
          ),
          onPressed: () => Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (_) => WorkbookQuizScreen(
                ref_: ref_,
                count: count,
                testMode: testMode,
                explain: true,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class WorkbookQuizScreen extends ConsumerStatefulWidget {
  const WorkbookQuizScreen({
    super.key,
    required this.ref_,
    required this.count,
    required this.testMode,
    this.explain = true,
    this.presetQuestions,
  });

  final WbUnitRef ref_;
  final int count;
  final bool testMode;

  /// 説明あり: explanations shown right after answering. 説明なし:
  /// hidden behind a 解説を見る button / result-screen toggle.
  final bool explain;

  /// Retry-wrong sessions pass the exact questions again.
  final List<WbQuestion>? presetQuestions;

  @override
  ConsumerState<WorkbookQuizScreen> createState() => _WorkbookQuizScreenState();
}

class _WorkbookQuizScreenState extends ConsumerState<WorkbookQuizScreen> {
  late final List<WbQuestion> _questions;
  final List<String?> _answers = [];
  final List<bool?> _results = [];
  final _controller = TextEditingController();
  int _index = 0;
  bool _revealed = false;
  bool _showHint = false;
  bool _showExplanation = false;
  final Set<int> _resultExplanationsShown = {};
  bool _finished = false;
  bool _recorded = false;
  Timer? _timer;
  int _seconds = 0;

  @override
  void initState() {
    super.initState();
    _questions =
        widget.presetQuestions ??
        WorkbookEngine.generate(
          widget.ref_.unit,
          count: widget.count,
          seed: DateTime.now().microsecondsSinceEpoch & 0x7fffffff,
        );
    _answers.addAll(List.filled(_questions.length, null));
    _results.addAll(List.filled(_questions.length, null));
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && !_finished) setState(() => _seconds++);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  WbQuestion get _q => _questions[_index];
  int get _correctCount => _results.where((r) => r == true).length;

  String get _timeLabel =>
      '${_seconds ~/ 60}:${(_seconds % 60).toString().padLeft(2, '0')}';

  void _answer(String value) {
    if (_revealed) return;
    setState(() {
      _answers[_index] = value;
      _results[_index] = WorkbookEngine.grade(_q, value);
      if (!widget.testMode) _revealed = true;
    });
    if (widget.testMode) _next();
  }

  void _next() {
    if (_index + 1 >= _questions.length) {
      _finish();
    } else {
      setState(() {
        _index++;
        _revealed = false;
        _showHint = false;
        _showExplanation = false;
        _controller.clear();
      });
    }
  }

  void _finish() {
    setState(() {
      _finished = true;
      _revealed = false;
    });
    if (_recorded) return;
    _recorded = true;
    final answered = _results.where((r) => r != null).length;
    final correct = _correctCount;
    final subject = widget.ref_.subject;
    final seconds = _seconds;
    ref.read(libraryProvider.notifier).mutate((lib) {
      final p = lib.workbookProgress.putIfAbsent(
        widget.ref_.unit.id,
        WorkbookProgress.new,
      );
      p.record(answered: answered, correctCount: correct);
      // Link into study-time analytics.
      if (seconds >= 10) {
        lib.sessions.add(
          StudySession(
            subject: subject,
            startedAt: DateTime.now().subtract(Duration(seconds: seconds)),
            seconds: seconds,
          ),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_questions.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.ref_.label)),
        body: const StudyEmptyState(
          icon: Icons.quiz_outlined,
          title: '問題を用意できませんでした',
          message: '別の単元を選んでください。',
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.ref_.label),
        actions: [
          Center(child: Text(_timeLabel)),
          const SizedBox(width: StudyTokens.spaceLg),
        ],
      ),
      body: _finished ? _resultView(context) : _quizView(context),
    );
  }

  Widget _quizView(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final selected = _answers[_index];
    return ListView(
      padding: const EdgeInsets.all(StudyTokens.spaceLg),
      children: [
        _Breadcrumb([
          '問題集',
          ...widget.ref_.context.split(' ・ '),
          widget.ref_.unit.name,
        ]),
        const SizedBox(height: StudyTokens.spaceMd),
        Row(
          children: [
            Text(
              '第${_index + 1}問 / 全${_questions.length}問',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const Spacer(),
            if (widget.testMode) const Chip(label: Text('単元テスト')),
          ],
        ),
        const SizedBox(height: StudyTokens.spaceSm),
        LinearProgressIndicator(
          value: (_index + (_revealed ? 1 : 0)) / _questions.length,
          minHeight: 8,
          borderRadius: BorderRadius.circular(999),
        ),
        const SizedBox(height: StudyTokens.spaceLg),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(StudyTokens.spaceLg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _q.prompt,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(height: 1.6, fontWeight: FontWeight.w600),
                ),
                if (_q.speakText != null) ...[
                  const SizedBox(height: StudyTokens.spaceMd),
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.volume_up_outlined),
                    label: const Text('読み上げを聞く'),
                    onPressed: () async {
                      final ok = await speakEnglish(_q.speakText!);
                      if (!ok && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('この端末では読み上げを使えませんでした')),
                        );
                      }
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: StudyTokens.spaceLg),
        if (_q.isChoice)
          for (final choice in _q.choices)
            Card(
              color: _revealed
                  ? (choice == _q.answer
                        ? scheme.primaryContainer
                        : choice == selected
                        ? scheme.errorContainer
                        : null)
                  : null,
              child: ListTile(
                leading: Icon(
                  _revealed && choice == _q.answer
                      ? Icons.check_circle_outline
                      : _revealed && choice == selected
                      ? Icons.cancel_outlined
                      : Icons.circle_outlined,
                ),
                title: Text(choice),
                onTap: _revealed ? null : () => _answer(choice),
              ),
            )
        else ...[
          TextField(
            controller: _controller,
            enabled: !_revealed,
            decoration: const InputDecoration(
              labelText: '答えを入力',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (v) {
              if (v.trim().isNotEmpty) _answer(v);
            },
          ),
          const SizedBox(height: StudyTokens.spaceMd),
          FilledButton(
            onPressed: _revealed
                ? null
                : () {
                    if (_controller.text.trim().isNotEmpty) {
                      _answer(_controller.text);
                    }
                  },
            child: const Text('答える'),
          ),
        ],
        const SizedBox(height: StudyTokens.spaceMd),
        if (!_revealed && _q.hint.isNotEmpty)
          TextButton.icon(
            icon: const Icon(Icons.lightbulb_outline),
            label: Text(_showHint ? _q.hint : 'ヒントを見る'),
            onPressed: () => setState(() => _showHint = true),
          ),
        if (_revealed) ...[
          Card(
            color: _results[_index] == true
                ? scheme.primaryContainer
                : scheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(StudyTokens.spaceLg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _results[_index] == true ? '正解！' : '不正解… 正解は「${_q.answer}」',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  if (_q.explanation.isNotEmpty &&
                      (widget.explain || _showExplanation)) ...[
                    const SizedBox(height: StudyTokens.spaceSm),
                    Text(_q.explanation, style: const TextStyle(height: 1.6)),
                  ],
                  if (_q.explanation.isNotEmpty &&
                      !widget.explain &&
                      !_showExplanation)
                    TextButton.icon(
                      icon: const Icon(Icons.menu_book_outlined),
                      label: const Text('解説を見る'),
                      onPressed: () => setState(() => _showExplanation = true),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: StudyTokens.spaceMd),
          FilledButton.icon(
            icon: const Icon(Icons.arrow_forward),
            label: Text(_index + 1 >= _questions.length ? '結果を見る' : '次の問題'),
            onPressed: _next,
          ),
        ],
      ],
    );
  }

  Widget _resultView(BuildContext context) {
    final total = _questions.length;
    final correct = _correctCount;
    final rate = total == 0 ? 0.0 : correct / total;
    final wrong = [
      for (var i = 0; i < total; i++)
        if (_results[i] != true) _questions[i],
    ];
    return ListView(
      padding: const EdgeInsets.all(StudyTokens.spaceLg),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(StudyTokens.spaceLg),
            child: Column(
              children: [
                Text(
                  '${(rate * 100).round()}%',
                  style: Theme.of(context).textTheme.displayMedium
                      ?.copyWith(fontWeight: FontWeight.w900),
                ),
                Text('$total問中 $correct問正解 ・ かかった時間 $_timeLabel'),
                const SizedBox(height: StudyTokens.spaceMd),
                LinearProgressIndicator(
                  value: rate,
                  minHeight: 10,
                  borderRadius: BorderRadius.circular(999),
                ),
                const SizedBox(height: StudyTokens.spaceMd),
                Text(
                  rate >= 0.9
                      ? 'すばらしい！この単元はばっちりです。'
                      : rate >= 0.7
                      ? 'よくできました。間違えた問題を復習しましょう。'
                      : rate >= 0.4
                      ? 'もう少し。解説を読んで再挑戦しましょう。'
                      : '苦手な単元のようです。ヒントを使いながら練習しましょう。',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: StudyTokens.spaceLg),
        Wrap(
          spacing: StudyTokens.spaceSm,
          runSpacing: StudyTokens.spaceSm,
          children: [
            if (wrong.isNotEmpty)
              FilledButton.icon(
                icon: const Icon(Icons.replay),
                label: Text('間違えた${wrong.length}問を解き直す'),
                onPressed: () => Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                    builder: (_) => WorkbookQuizScreen(
                      ref_: widget.ref_,
                      count: wrong.length,
                      testMode: false,
                      explain: widget.explain,
                      presetQuestions: wrong,
                    ),
                  ),
                ),
              ),
            FilledButton.tonalIcon(
              icon: const Icon(Icons.refresh),
              label: const Text('同じ単元をもう一度'),
              onPressed: () => Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (_) => WorkbookQuizScreen(
                    ref_: widget.ref_,
                    count: widget.count,
                    testMode: widget.testMode,
                    explain: widget.explain,
                  ),
                ),
              ),
            ),
            OutlinedButton.icon(
              icon: const Icon(Icons.list_outlined),
              label: const Text('単元へ戻る'),
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
        const SizedBox(height: StudyTokens.spaceLg),
        Text(
          '答え合わせ',
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: StudyTokens.spaceSm),
        for (var i = 0; i < total; i++)
          Card(
            child: ListTile(
              leading: Icon(
                _results[i] == true
                    ? Icons.check_circle_outline
                    : Icons.cancel_outlined,
                color: _results[i] == true
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.error,
              ),
              title: Text('第${i + 1}問 ${_questions[i].prompt}'),
              subtitle: Text(
                'あなたの答え: ${_answers[i] ?? '（未回答）'}\n'
                '正解: ${_questions[i].answer}'
                '${_questions[i].explanation.isEmpty || (!widget.explain && !_resultExplanationsShown.contains(i)) ? '' : '\n${_questions[i].explanation}'}',
              ),
              trailing:
                  !widget.explain &&
                      _questions[i].explanation.isNotEmpty &&
                      !_resultExplanationsShown.contains(i)
                  ? TextButton(
                      child: const Text('解説を見る'),
                      onPressed: () =>
                          setState(() => _resultExplanationsShown.add(i)),
                    )
                  : null,
            ),
          ),
      ],
    );
  }
}
