/// Periodic table screen: 118-element grid with category colours,
/// search, detail sheet, two-element comparison, a quiz
/// (symbol / number / name / fill-in), flashcard registration and
/// note-insertion data (kind='periodic').
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/elements.dart';
import '../models/models.dart';
import '../services/library_provider.dart';
import 'zoomable_canvas.dart';

Color categoryColor(ElementCategory c) => switch (c) {
  ElementCategory.alkaliMetal => const Color(0xFFF6B8B8),
  ElementCategory.alkalineEarth => const Color(0xFFF9D29D),
  ElementCategory.transitionMetal => const Color(0xFFF7E7A1),
  ElementCategory.postTransitionMetal => const Color(0xFFCDE7B0),
  ElementCategory.metalloid => const Color(0xFFA8D8C8),
  ElementCategory.nonmetal => const Color(0xFFA9C7E8),
  ElementCategory.halogen => const Color(0xFFC3B2E8),
  ElementCategory.nobleGas => const Color(0xFFF2B8D8),
  ElementCategory.lanthanide => const Color(0xFFF5C6A5),
  ElementCategory.actinide => const Color(0xFFE8A9A9),
  ElementCategory.unknown => const Color(0xFFD5D5D5),
};

/// Flashcard for an element (also used by tests / other screens).
Flashcard elementFlashcard(ChemicalElement e) => Flashcard(
  front: '元素記号 ${e.symbol} の名前と原子番号は？',
  back: '${e.nameJa}（原子番号 ${e.atomicNumber}、原子量 ${e.atomicWeight}）',
  subject: '理科',
  deck: '周期表',
);

class PeriodicScreen extends ConsumerStatefulWidget {
  const PeriodicScreen({super.key, this.onInsertToNote, this.onAddCard});

  /// Called with periodicNoteData(...) when the user asks to insert
  /// the selection into a note. When null, the data is shown in a
  /// dialog so it is never silently dropped.
  final void Function(Map<String, dynamic> data)? onInsertToNote;

  /// Custom flashcard sink; defaults to the Library via Riverpod.
  final void Function(Flashcard card)? onAddCard;

  @override
  ConsumerState<PeriodicScreen> createState() => _PeriodicScreenState();
}

class _PeriodicScreenState extends ConsumerState<PeriodicScreen> {
  String _query = '';
  ElementCategory? _filter;
  final List<ChemicalElement> _compare = [];

  bool get _searching => _query.trim().isNotEmpty || _filter != null;

  List<ChemicalElement> get _results {
    var list = searchElements(_query);
    if (_filter != null) {
      list = list.where((e) => e.category == _filter).toList();
    }
    return list;
  }

  void _addCard(ChemicalElement e) {
    final card = elementFlashcard(e);
    if (widget.onAddCard != null) {
      widget.onAddCard!(card);
    } else {
      final lib = ref.read(libraryProvider);
      if (lib != null && lib.cards.any((c) => c.front == card.front)) {
        _snack('${e.symbol} のカードは登録済みです');
        return;
      }
      ref.read(libraryProvider.notifier).mutate((lib) {
        lib.cards.add(card);
        if (!lib.cardSubjects.contains('理科')) lib.cardSubjects.add('理科');
      });
    }
    _snack('暗記カードに登録しました: ${e.symbol} ${e.nameJa}');
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _insertToNote(List<ChemicalElement> selected) {
    final data = periodicNoteData(selected);
    if (widget.onInsertToNote != null) {
      widget.onInsertToNote!(data);
      _snack('ノート挿入データを渡しました');
    } else {
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('ノート挿入データ'),
          content: SingleChildScrollView(
            child: SelectableText(
              'kind: periodic\n'
              '選択元素: ${selected.map((e) => '${e.symbol}(${e.nameJa})').join(', ')}\n\n'
              'ノート画面側でこのデータを受け取ると挿入できます。',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('閉じる'),
            ),
          ],
        ),
      );
    }
  }

  void _toggleCompare(ChemicalElement e) {
    setState(() {
      if (_compare.contains(e)) {
        _compare.remove(e);
      } else {
        if (_compare.length >= 2) _compare.removeAt(0);
        _compare.add(e);
      }
    });
  }

  void _showDetail(ChemicalElement e) {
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
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: categoryColor(e.category),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    e.symbol,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.nameJa,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      Text('原子番号 ${e.atomicNumber}　原子量 ${e.atomicWeight}'),
                      Text(
                        '第${e.period}周期　${e.group == 0 ? 'fブロック' : '${e.group}族'}　${e.category.label}',
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text('電子配置: ${e.electronConfiguration}'),
            Text('電子殻（K, L, M…）: ${shellElectrons(e.atomicNumber).join(', ')}'),
            const SizedBox(height: 8),
            Text(e.note),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    _addCard(e);
                  },
                  icon: const Icon(Icons.style_outlined),
                  label: const Text('暗記カードに登録'),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    _toggleCompare(e);
                  },
                  icon: const Icon(Icons.compare_arrows),
                  label: Text(_compare.contains(e) ? '比較から外す' : '比較に追加'),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    _insertToNote([e]);
                  },
                  icon: const Icon(Icons.note_add_outlined),
                  label: const Text('ノートに挿入'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _cell(ChemicalElement e, double size) {
    final selected = _compare.contains(e);
    return InkWell(
      onTap: () => _showDetail(e),
      child: Container(
        width: size,
        height: size,
        margin: const EdgeInsets.all(1),
        decoration: BoxDecoration(
          color: categoryColor(e.category),
          borderRadius: BorderRadius.circular(4),
          border: selected ? Border.all(color: Colors.black87, width: 2) : null,
        ),
        padding: const EdgeInsets.all(2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${e.atomicNumber}',
              style: const TextStyle(fontSize: 9, color: Colors.black54),
            ),
            Expanded(
              child: Center(
                child: Text(
                  e.symbol,
                  style: TextStyle(
                    fontSize: size * 0.34,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
              ),
            ),
            Center(
              child: Text(
                e.nameJa,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 8, color: Colors.black54),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _grid() {
    const cell = 54.0;
    final byPos = <(int, int), ChemicalElement>{
      for (final e in allElements) (e.gridRow, e.gridColumn): e,
    };
    return ZoomableCanvas(
      constrained: false,
      panAlways: true,
      minScale: 0.4,
      maxScale: 2.5,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var row = 1; row <= 9; row++)
              Row(
                children: [
                  for (var col = 1; col <= 18; col++)
                    if (byPos[(row, col)] != null)
                      _cell(byPos[(row, col)]!, cell)
                    else if (row == 6 && col == 3)
                      SizedBox(
                        width: cell,
                        height: cell,
                        child: const Center(
                          child: Text('57–71', style: TextStyle(fontSize: 10)),
                        ),
                      )
                    else if (row == 7 && col == 3)
                      SizedBox(
                        width: cell,
                        height: cell,
                        child: const Center(
                          child: Text('89–103', style: TextStyle(fontSize: 10)),
                        ),
                      )
                    else
                      SizedBox(width: cell + 2, height: cell + 2),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _compareBar() {
    if (_compare.isEmpty) return const SizedBox.shrink();
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '比較: ${_compare.map((e) => '${e.symbol} ${e.nameJa}').join('  vs  ')}'
                '${_compare.length < 2 ? '（もう1つ選んでください）' : ''}',
              ),
            ),
            if (_compare.length == 2)
              FilledButton(onPressed: _showCompare, child: const Text('比較表')),
            IconButton(
              onPressed: () => setState(_compare.clear),
              icon: const Icon(Icons.close),
              tooltip: '比較を解除',
            ),
          ],
        ),
      ),
    );
  }

  void _showCompare() {
    final a = _compare[0];
    final b = _compare[1];
    Widget row(String label, String va, String vb) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(width: 88, child: Text(label)),
          Expanded(child: Text(va)),
          Expanded(child: Text(vb)),
        ],
      ),
    );
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${a.symbol} と ${b.symbol} の比較'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              row('', '${a.symbol} ${a.nameJa}', '${b.symbol} ${b.nameJa}'),
              const Divider(),
              row('原子番号', '${a.atomicNumber}', '${b.atomicNumber}'),
              row('原子量', '${a.atomicWeight}', '${b.atomicWeight}'),
              row('周期', '第${a.period}周期', '第${b.period}周期'),
              row(
                '族',
                a.group == 0 ? 'fブロック' : '${a.group}族',
                b.group == 0 ? 'fブロック' : '${b.group}族',
              ),
              row('分類', a.category.label, b.category.label),
              row('電子配置', a.electronConfiguration, b.electronConfiguration),
              row('性質メモ', a.note, b.note),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('閉じる'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('周期表'),
        actions: [
          IconButton(
            icon: const Icon(Icons.quiz_outlined),
            tooltip: '元素テスト',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => const PeriodicQuizScreen(),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: TextField(
              decoration: const InputDecoration(
                hintText: '元素記号・名前・原子番号で検索（例: Fe、鉄、26）',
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
                for (final c in ElementCategory.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      avatar: CircleAvatar(
                        backgroundColor: categoryColor(c),
                        radius: 8,
                      ),
                      label: Text(c.label),
                      selected: _filter == c,
                      onSelected: (on) =>
                          setState(() => _filter = on ? c : null),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: _searching
                ? ListView.builder(
                    itemCount: _results.length,
                    itemBuilder: (context, i) {
                      final e = _results[i];
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: categoryColor(e.category),
                          child: Text(
                            e.symbol,
                            style: const TextStyle(color: Colors.black87),
                          ),
                        ),
                        title: Text('${e.nameJa}（${e.symbol}）'),
                        subtitle: Text(
                          '原子番号 ${e.atomicNumber}・原子量 ${e.atomicWeight}・${e.category.label}',
                        ),
                        onTap: () => _showDetail(e),
                      );
                    },
                  )
                : _grid(),
          ),
          _compareBar(),
        ],
      ),
    );
  }
}

// ---- Quiz ---------------------------------------------------------------

enum PeriodicQuizType {
  symbol('記号', '名前から元素記号を選ぶ'),
  number('原子番号', '記号から原子番号を選ぶ'),
  name('名前', '記号から名前を選ぶ'),
  fill('穴埋め', '説明に合う元素を入力する');

  const PeriodicQuizType(this.label, this.hint);
  final String label;
  final String hint;
}

class PeriodicQuestion {
  const PeriodicQuestion(this.type, this.element, this.choices);
  final PeriodicQuizType type;
  final ChemicalElement element;
  final List<ChemicalElement> choices;

  String get prompt => switch (type) {
    PeriodicQuizType.symbol => '「${element.nameJa}」の元素記号は？',
    PeriodicQuizType.number =>
      '元素記号 ${element.symbol}（${element.nameJa}）の原子番号は？',
    PeriodicQuizType.name => '元素記号 ${element.symbol} の名前は？',
    PeriodicQuizType.fill =>
      '原子番号 ${element.atomicNumber}、第${element.period}周期の${element.category.label}「${element.nameJa}」の元素記号を入力',
  };

  String choiceLabel(ChemicalElement e) => switch (type) {
    PeriodicQuizType.symbol || PeriodicQuizType.fill => e.symbol,
    PeriodicQuizType.number => '${e.atomicNumber}',
    PeriodicQuizType.name => e.nameJa,
  };
}

/// Build [count] questions of mixed types. Pure and testable.
List<PeriodicQuestion> buildPeriodicQuiz({
  int count = 10,
  math.Random? random,
  int maxAtomicNumber = 36,
}) {
  final rng = random ?? math.Random();
  final pool = allElements
      .where((e) => e.atomicNumber <= maxAtomicNumber)
      .toList();
  final questions = <PeriodicQuestion>[];
  final used = <int>{};
  while (questions.length < count && used.length < pool.length) {
    final e = pool[rng.nextInt(pool.length)];
    if (!used.add(e.atomicNumber)) continue;
    final type = PeriodicQuizType.values[questions.length % 4];
    final choices = <ChemicalElement>[e];
    while (choices.length < 4) {
      final other = pool[rng.nextInt(pool.length)];
      if (!choices.contains(other)) choices.add(other);
    }
    choices.shuffle(rng);
    questions.add(PeriodicQuestion(type, e, choices));
  }
  return questions;
}

class PeriodicQuizScreen extends StatefulWidget {
  const PeriodicQuizScreen({super.key});

  @override
  State<PeriodicQuizScreen> createState() => _PeriodicQuizScreenState();
}

class _PeriodicQuizScreenState extends State<PeriodicQuizScreen> {
  late List<PeriodicQuestion> _questions;
  int _index = 0;
  int _score = 0;
  bool _answered = false;
  bool _lastCorrect = false;
  final _input = TextEditingController();

  @override
  void initState() {
    super.initState();
    _questions = buildPeriodicQuiz();
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _answer(bool correct) {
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
      _input.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final done = _index >= _questions.length;
    return Scaffold(
      appBar: AppBar(title: const Text('元素テスト')),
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
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: () => setState(() {
                      _questions = buildPeriodicQuiz();
                      _index = 0;
                      _score = 0;
                      _answered = false;
                    }),
                    child: const Text('もう一度'),
                  ),
                ],
              )
            : _questionView(_questions[_index]),
      ),
    );
  }

  Widget _questionView(PeriodicQuestion q) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '第${_index + 1}問 / ${_questions.length}（${q.type.label}）　正解 $_score',
        ),
        const SizedBox(height: 12),
        Text(q.prompt, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 20),
        if (q.type == PeriodicQuizType.fill) ...[
          TextField(
            controller: _input,
            enabled: !_answered,
            decoration: const InputDecoration(
              hintText: '元素記号を入力（例: Fe）',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _answered
                ? null
                : () => _answer(
                    _input.text.trim().toLowerCase() ==
                        q.element.symbol.toLowerCase(),
                  ),
            child: const Text('答える'),
          ),
        ] else
          for (final choice in q.choices)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OutlinedButton(
                onPressed: _answered
                    ? null
                    : () => _answer(choice == q.element),
                child: Text(q.choiceLabel(choice)),
              ),
            ),
        if (_answered) ...[
          const SizedBox(height: 12),
          Text(
            _lastCorrect
                ? '正解！ ${q.element.symbol} は ${q.element.nameJa}（原子番号 ${q.element.atomicNumber}）'
                : '不正解。正解は ${q.choiceLabel(q.element)}（${q.element.symbol} ${q.element.nameJa}）',
            style: TextStyle(
              color: _lastCorrect ? Colors.green : Colors.red,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(onPressed: _next, child: const Text('次へ')),
        ],
      ],
    );
  }
}
