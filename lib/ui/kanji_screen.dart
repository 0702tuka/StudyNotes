/// Kanji dictionary screen: search by kanji/reading, grade lists,
/// detail, tracing practice on a canvas (model character shown;
/// stroke-order data is not bundled and that is stated in the UI),
/// reading/writing quizzes, weak-kanji record persisted in settings
/// JSON, and flashcard registration.
library;

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/kanji_data.dart';
import '../models/models.dart';
import '../services/library_provider.dart';

Flashcard kanjiFlashcard(KanjiEntry k) => Flashcard(
  front: '「${k.kanji}」の読みは？（${k.grade}年生・${k.strokeCount}画）',
  back: '${k.readingsLabel}\n意味: ${k.meaning}\n例: ${k.compounds.join('、')}',
  subject: '国語',
  deck: '漢字',
);

class KanjiScreen extends ConsumerStatefulWidget {
  const KanjiScreen({super.key, this.onAddCard});
  final void Function(Flashcard card)? onAddCard;

  @override
  ConsumerState<KanjiScreen> createState() => _KanjiScreenState();
}

class _KanjiScreenState extends ConsumerState<KanjiScreen> {
  String _query = '';
  int? _grade;
  KanjiWeakRecord _weak = KanjiWeakRecord();
  bool _weakLoaded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadWeak());
  }

  void _loadWeak() {
    final lib = ref.read(libraryProvider);
    final raw = lib?.settings.kanjiWeakJson;
    if (raw != null) {
      try {
        _weak = KanjiWeakRecord.fromJson(
          Map<String, dynamic>.from(jsonDecode(raw) as Map),
        );
      } catch (_) {
        _weak = KanjiWeakRecord();
      }
    }
    if (mounted) setState(() => _weakLoaded = true);
  }

  void _saveWeak() {
    final encoded = jsonEncode(_weak.toJson());
    ref.read(libraryProvider.notifier).mutate((lib) {
      lib.settings.kanjiWeakJson = encoded;
    });
  }

  void _recordWeak(String kanji, bool correct) {
    _weak.record(kanji, correct);
    _saveWeak();
    if (mounted) setState(() {});
  }

  List<KanjiEntry> get _results {
    var list = searchKanji(_query);
    if (_grade != null) list = list.where((k) => k.grade == _grade).toList();
    return list;
  }

  void _addCard(KanjiEntry k) {
    final card = kanjiFlashcard(k);
    if (widget.onAddCard != null) {
      widget.onAddCard!(card);
    } else {
      final lib = ref.read(libraryProvider);
      if (lib != null && lib.cards.any((c) => c.front == card.front)) {
        _snack('「${k.kanji}」のカードは登録済みです');
        return;
      }
      ref.read(libraryProvider.notifier).mutate((lib) {
        lib.cards.add(card);
        if (!lib.cardSubjects.contains('国語')) lib.cardSubjects.add('国語');
      });
    }
    _snack('暗記カードに登録しました: ${k.kanji}');
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _showDetail(KanjiEntry k) {
    final counts = _weak.counts[k.kanji];
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(k.kanji, style: const TextStyle(fontSize: 64)),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(k.readingsLabel),
                      Text('${k.grade}年生・${k.strokeCount}画・部首「${k.radical}」'),
                      Text('意味: ${k.meaning}'),
                      Text('熟語: ${k.compounds.join('、')}'),
                      if (counts != null)
                        Text('テスト記録: 正解 ${counts.$1} / 不正解 ${counts.$2}'),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              '書き順データなし（お手本文字で練習してください）',
              style: TextStyle(color: Colors.orange),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => KanjiPracticeScreen(entry: k),
                      ),
                    );
                  },
                  icon: const Icon(Icons.draw_outlined),
                  label: const Text('書き取り練習'),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    _addCard(k);
                  },
                  icon: const Icon(Icons.style_outlined),
                  label: const Text('暗記カードに登録'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final weak = _weak.weakKanji;
    return Scaffold(
      appBar: AppBar(
        title: Text('漢字辞書（${allKanji.length}字）'),
        actions: [
          IconButton(
            icon: const Icon(Icons.quiz_outlined),
            tooltip: '漢字テスト',
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) =>
                      KanjiQuizScreen(grade: _grade, onRecord: _recordWeak),
                ),
              );
              if (mounted) setState(() {});
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: TextField(
              decoration: const InputDecoration(
                hintText: '漢字・読みで検索（例: 学、がく、まなぶ）',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: const Text('すべて'),
                    selected: _grade == null,
                    onSelected: (_) => setState(() => _grade = null),
                  ),
                ),
                for (var g = 1; g <= 4; g++)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text('$g年生（${kanjiByGrade(g).length}字）'),
                      selected: _grade == g,
                      onSelected: (_) => setState(() => _grade = g),
                    ),
                  ),
              ],
            ),
          ),
          if (_weakLoaded && weak.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text('苦手: '),
                    for (final kanji in weak.take(12))
                      ActionChip(
                        label: Text(kanji),
                        onPressed: () {
                          final entry = kanjiByChar[kanji];
                          if (entry != null) _showDetail(entry);
                        },
                      ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.all(12),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 92,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
              ),
              itemCount: _results.length,
              itemBuilder: (context, i) {
                final k = _results[i];
                final isWeak = weak.contains(k.kanji);
                return InkWell(
                  onTap: () => _showDetail(k),
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: isWeak
                            ? Colors.red.shade300
                            : Theme.of(context).dividerColor,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(k.kanji, style: const TextStyle(fontSize: 34)),
                        Text(
                          '${k.grade}年・${k.strokeCount}画',
                          style: const TextStyle(fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ---- Tracing practice ---------------------------------------------------

class KanjiPracticeScreen extends StatefulWidget {
  const KanjiPracticeScreen({super.key, required this.entry});
  final KanjiEntry entry;

  @override
  State<KanjiPracticeScreen> createState() => _KanjiPracticeScreenState();
}

class _KanjiPracticeScreenState extends State<KanjiPracticeScreen> {
  final List<List<Offset>> _strokes = [];
  bool _showModel = true;

  @override
  Widget build(BuildContext context) {
    final k = widget.entry;
    return Scaffold(
      appBar: AppBar(title: Text('書き取り練習「${k.kanji}」')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text('${k.readingsLabel}　${k.strokeCount}画・部首「${k.radical}」'),
            const Text(
              '書き順データなし：薄く表示されるお手本文字をなぞって練習してください',
              style: TextStyle(color: Colors.orange),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: 1,
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: GestureDetector(
                      onPanStart: (d) =>
                          setState(() => _strokes.add([d.localPosition])),
                      onPanUpdate: (d) =>
                          setState(() => _strokes.last.add(d.localPosition)),
                      child: CustomPaint(
                        painter: _TracePainter(
                          strokes: _strokes,
                          model: _showModel ? k.kanji : null,
                        ),
                        size: Size.infinite,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('書いた画数: ${_strokes.length} / ${k.strokeCount}画'),
                const SizedBox(width: 16),
                OutlinedButton.icon(
                  onPressed: _strokes.isEmpty
                      ? null
                      : () => setState(() => _strokes.removeLast()),
                  icon: const Icon(Icons.undo),
                  label: const Text('1画戻す'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () => setState(_strokes.clear),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('消す'),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text('お手本'),
                  selected: _showModel,
                  onSelected: (v) => setState(() => _showModel = v),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TracePainter extends CustomPainter {
  _TracePainter({required this.strokes, required this.model});
  final List<List<Offset>> strokes;
  final String? model;

  @override
  void paint(Canvas canvas, Size size) {
    final guide = Paint()
      ..color = Colors.grey.withValues(alpha: 0.35)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(size.width / 2, 0),
      Offset(size.width / 2, size.height),
      guide,
    );
    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      guide,
    );
    if (model != null) {
      final painter = TextPainter(
        text: TextSpan(
          text: model,
          style: TextStyle(
            fontSize: size.height * 0.82,
            color: Colors.grey.withValues(alpha: 0.28),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(
        canvas,
        Offset(
          (size.width - painter.width) / 2,
          (size.height - painter.height) / 2,
        ),
      );
    }
    final pen = Paint()
      ..color = Colors.black87
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final stroke in strokes) {
      if (stroke.length == 1) {
        canvas.drawCircle(stroke.first, 2.5, pen);
        continue;
      }
      final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
      for (final point in stroke.skip(1)) {
        path.lineTo(point.dx, point.dy);
      }
      canvas.drawPath(path, pen);
    }
  }

  @override
  bool shouldRepaint(_TracePainter old) => true;
}

// ---- Quiz -----------------------------------------------------------------

enum KanjiQuizType { reading, writing }

class KanjiQuizScreen extends StatefulWidget {
  const KanjiQuizScreen({super.key, this.grade, this.onRecord});
  final int? grade;
  final void Function(String kanji, bool correct)? onRecord;

  @override
  State<KanjiQuizScreen> createState() => _KanjiQuizScreenState();
}

class _KanjiQuizScreenState extends State<KanjiQuizScreen> {
  final _rng = math.Random();
  late List<(KanjiQuizType, KanjiEntry, List<String>)> _questions;
  int _index = 0;
  int _score = 0;
  bool _answered = false;
  bool _revealed = false;
  bool _lastCorrect = false;
  final _input = TextEditingController();
  final List<List<Offset>> _strokes = [];

  @override
  void initState() {
    super.initState();
    _build();
  }

  void _build() {
    final pool = widget.grade == null ? allKanji : kanjiByGrade(widget.grade!);
    final picked = <KanjiEntry>{};
    while (picked.length < 10 && picked.length < pool.length) {
      picked.add(pool[_rng.nextInt(pool.length)]);
    }
    _questions = [];
    var i = 0;
    for (final k in picked) {
      final type = i.isEven ? KanjiQuizType.reading : KanjiQuizType.writing;
      i++;
      if (type == KanjiQuizType.reading) {
        final answer = k.onReadings.isNotEmpty
            ? k.onReadings.first
            : k.kunReadings.first;
        final choices = <String>{answer};
        while (choices.length < 4) {
          final other = pool[_rng.nextInt(pool.length)];
          final reading = other.onReadings.isNotEmpty
              ? other.onReadings.first
              : (other.kunReadings.isNotEmpty ? other.kunReadings.first : '');
          if (reading.isNotEmpty) choices.add(reading);
        }
        _questions.add((type, k, choices.toList()..shuffle(_rng)));
      } else {
        _questions.add((type, k, const []));
      }
    }
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _answer(KanjiEntry k, bool correct) {
    widget.onRecord?.call(k.kanji, correct);
    setState(() {
      _answered = true;
      _lastCorrect = correct;
      if (correct) _score++;
    });
  }

  void _next() {
    setState(() {
      _index++;
      _answered = false;
      _revealed = false;
      _input.clear();
      _strokes.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final done = _index >= _questions.length;
    return Scaffold(
      appBar: AppBar(title: const Text('漢字テスト（読み・書き取り）')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: done
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '結果: $_score / ${_questions.length} 問正解',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const Text('間違えた漢字は苦手記録に保存されました'),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: () => setState(() {
                      _build();
                      _index = 0;
                      _score = 0;
                      _answered = false;
                      _revealed = false;
                    }),
                    child: const Text('もう一度'),
                  ),
                ],
              )
            : _questionView(),
      ),
    );
  }

  Widget _questionView() {
    final (type, k, choices) = _questions[_index];
    final answer = k.onReadings.isNotEmpty
        ? k.onReadings.first
        : k.kunReadings.first;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '第${_index + 1}問 / ${_questions.length}'
            '（${type == KanjiQuizType.reading ? '読み' : '書き取り'}）　正解 $_score',
          ),
          const SizedBox(height: 16),
          if (type == KanjiQuizType.reading) ...[
            Center(child: Text(k.kanji, style: const TextStyle(fontSize: 72))),
            const Center(child: Text('この漢字の読み（音読み）は？')),
            const SizedBox(height: 16),
            for (final choice in choices)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OutlinedButton(
                  onPressed: _answered
                      ? null
                      : () => _answer(k, choice == answer),
                  child: Text(choice),
                ),
              ),
          ] else ...[
            Text(
              '「${k.compounds.first}」の「${k.kanji}」を書いてください'
              '（読み: ${k.readingsLabel}、${k.strokeCount}画）',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const Text('下の枠に手書きするか、漢字を入力して答えてください'),
            const SizedBox(height: 12),
            Center(
              child: SizedBox(
                width: 240,
                height: 240,
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: GestureDetector(
                    onPanStart: _answered
                        ? null
                        : (d) =>
                              setState(() => _strokes.add([d.localPosition])),
                    onPanUpdate: _answered
                        ? null
                        : (d) => setState(
                            () => _strokes.last.add(d.localPosition),
                          ),
                    child: CustomPaint(
                      painter: _TracePainter(
                        strokes: _strokes,
                        model: _answered || _revealed ? k.kanji : null,
                      ),
                      size: Size.infinite,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _input,
              enabled: !_answered,
              decoration: const InputDecoration(
                hintText: '漢字を入力（例: 学）',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: _answered
                        ? null
                        : () => _answer(k, _input.text.trim() == k.kanji),
                    child: const Text('入力で答える'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: _answered || _revealed
                        ? null
                        : () => setState(() => _revealed = true),
                    child: const Text('手書きの答え合わせ'),
                  ),
                ),
              ],
            ),
            if (_revealed && !_answered) ...[
              const SizedBox(height: 12),
              const Text('お手本と比べて自己採点してください'),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: () => _answer(k, true),
                      child: const Text('書けた（○）'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _answer(k, false),
                      child: const Text('書けなかった（×）'),
                    ),
                  ),
                ],
              ),
            ],
          ],
          if (_answered) ...[
            const SizedBox(height: 16),
            Text(
              _lastCorrect
                  ? '正解！ ${k.kanji}（${k.readingsLabel}）'
                  : '不正解。正解は ${type == KanjiQuizType.reading ? answer : k.kanji}（${k.kanji}・${k.readingsLabel}）',
              style: TextStyle(
                color: _lastCorrect ? Colors.green : Colors.red,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(onPressed: _next, child: const Text('次へ')),
          ],
        ],
      ),
    );
  }
}
