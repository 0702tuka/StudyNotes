import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../services/library_provider.dart';
import '../data/workbook_data.dart';

enum _Period { day, month, all }

/// Study analytics: time per folder (subject names are folder names),
/// a pie chart for today / this month, accuracy, due cards, streak and
/// weakest cards. All computed from local data.
class AnalyticsScreen extends ConsumerStatefulWidget {
  const AnalyticsScreen({super.key});
  @override
  ConsumerState<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends ConsumerState<AnalyticsScreen> {
  _Period _period = _Period.day;

  /// Selected folder name, or null for すべて (all folders combined).
  String? _selected;

  static const _palette = <int>[
    0xFF4C7DD9,
    0xFFE05252,
    0xFF2FA36B,
    0xFFE08A2E,
    0xFF7A5FD0,
    0xFF2E8FB8,
    0xFFF28BA8,
    0xFF6BAE3F,
    0xFFC47B3A,
    0xFF8A93A6,
  ];

  Color _colorFor(Library lib, String name, int index) {
    for (final f in lib.folders) {
      if (f.name == name) return Color(f.colorValue);
    }
    return subjectColor(name);
  }

  bool _inPeriod(DateTime t, DateTime now) => switch (_period) {
    _Period.day =>
      t.year == now.year && t.month == now.month && t.day == now.day,
    _Period.month => t.year == now.year && t.month == now.month,
    _Period.all => true,
  };

  static String _timeLabel(int seconds) {
    if (seconds < 60) return '$seconds秒';
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    if (h == 0) return '$m分';
    if (m == 0) return '$h時間';
    return '$h時間$m分';
  }

  @override
  Widget build(BuildContext context) {
    final lib = ref.watch(libraryProvider);
    if (lib == null) return const Center(child: CircularProgressIndicator());
    final now = DateTime.now();

    // Folder names first (in folder order), then any session subjects
    // that are not folder names (older records).
    final names = <String>[];
    for (final f in lib.folders) {
      if (!names.contains(f.name)) names.add(f.name);
    }
    for (final s in lib.sessions) {
      if (!names.contains(s.subject)) names.add(s.subject);
    }

    final periodSeconds = <String, int>{for (final n in names) n: 0};
    final totalSeconds = <String, int>{for (final n in names) n: 0};
    for (final s in lib.sessions) {
      totalSeconds[s.subject] = (totalSeconds[s.subject] ?? 0) + s.seconds;
      if (_inPeriod(s.startedAt, now)) {
        periodSeconds[s.subject] = (periodSeconds[s.subject] ?? 0) + s.seconds;
      }
    }
    final periodTotal = periodSeconds.values.fold(0, (a, b) => a + b);
    final grandTotal = totalSeconds.values.fold(0, (a, b) => a + b);
    final sortedNames = [
      ...names,
    ]..sort((a, b) => (periodSeconds[b] ?? 0).compareTo(periodSeconds[a] ?? 0));
    final pieEntries = [
      for (final (i, n) in sortedNames.indexed)
        if ((periodSeconds[n] ?? 0) > 0)
          (name: n, seconds: periodSeconds[n]!, color: _colorFor(lib, n, i)),
    ];

    final dueCount = lib.cards.where((c) => c.isDue).length;
    final streak = _streakDays(lib.sessions);
    final weak = lib.cards.where((c) => c.wrongCount > 0).toList()
      ..sort((a, b) {
        final byWrong = b.wrongCount.compareTo(a.wrongCount);
        return byWrong != 0 ? byWrong : a.accuracy.compareTo(b.accuracy);
      });

    final selectedPeriod = _selected == null
        ? periodTotal
        : periodSeconds[_selected] ?? 0;
    final selectedTotal = _selected == null
        ? grandTotal
        : totalSeconds[_selected] ?? 0;

    return Scaffold(
      appBar: AppBar(title: const Text('学習分析')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              _statCard('連続学習', '$streak日'),
              _statCard('復習期限', '$dueCount枚'),
              _statCard('総学習時間', _timeLabel(grandTotal)),
            ],
          ),
          const SizedBox(height: 20),
          const _Header('フォルダ別 学習時間'),
          SegmentedButton<_Period>(
            segments: const [
              ButtonSegment(value: _Period.day, label: Text('1日（今日）')),
              ButtonSegment(value: _Period.month, label: Text('1ヶ月（今月）')),
              ButtonSegment(value: _Period.all, label: Text('全期間')),
            ],
            selected: {_period},
            onSelectionChanged: (s) => setState(() => _period = s.first),
          ),
          const SizedBox(height: 16),
          if (pieEntries.isEmpty)
            const _Empty('この期間の学習記録はまだありません')
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: 170,
                  height: 170,
                  child: CustomPaint(
                    painter: _PiePainter(
                      pieEntries,
                      periodTotal,
                      Theme.of(context).scaffoldBackgroundColor,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final e in pieEntries)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            children: [
                              Container(
                                width: 12,
                                height: 12,
                                decoration: BoxDecoration(
                                  color: e.color,
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  e.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text(
                                '${_timeLabel(e.seconds)} '
                                '(${(e.seconds / periodTotal * 100).round()}%)',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(
                    _selected == null
                        ? Icons.folder_copy_outlined
                        : Icons.folder_outlined,
                    size: 30,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _selected ?? 'すべて',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '${switch (_period) {
                            _Period.day => '今日',
                            _Period.month => '今月',
                            _Period.all => '全期間',
                          }}：${_timeLabel(selectedPeriod)}'
                          '（${selectedPeriod ~/ 60}分）'
                          ' ・ 合計：${_timeLabel(selectedTotal)}'
                          '（${selectedTotal ~/ 60}分）',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          _folderRow(
            name: 'すべて',
            seconds: periodTotal,
            maxSeconds: periodTotal,
            color: Theme.of(context).colorScheme.primary,
            selected: _selected == null,
            onTap: () => setState(() => _selected = null),
          ),
          for (final (i, n) in sortedNames.indexed)
            _folderRow(
              name: n,
              seconds: periodSeconds[n] ?? 0,
              maxSeconds: periodTotal,
              color: _colorFor(lib, n, i),
              selected: _selected == n,
              onTap: () => setState(() => _selected = n),
            ),
          if (names.isEmpty) const _Empty('フォルダを作ってタイマーで学習すると、ここに表示されます'),
          const SizedBox(height: 20),
          const _Header('問題集'),
          ..._workbookRows(lib),
          const SizedBox(height: 20),
          const _Header('教科別 正答率'),
          ..._accuracyRows(lib.cards, (c) => c.subject),
          const SizedBox(height: 20),
          const _Header('デッキ別 正答率'),
          ..._accuracyRows(lib.cards, (c) => c.deck),
          const SizedBox(height: 20),
          const _Header('苦手カード（間違いが多い順）'),
          if (weak.isEmpty)
            const _Empty('間違えたカードはまだありません')
          else
            for (final c in weak.take(20))
              ListTile(
                dense: true,
                leading: CircleAvatar(
                  backgroundColor: subjectColor(c.subject),
                  child: Text(
                    '${c.wrongCount}',
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ),
                title: Text(c.front, maxLines: 1, overflow: .ellipsis),
                subtitle: Text(
                  '${c.back} ・ ${c.subject} / ${c.deck} ・ '
                  '正答率 ${(c.accuracy * 100).round()}%',
                  maxLines: 1,
                  overflow: .ellipsis,
                ),
              ),
        ],
      ),
    );
  }

  List<Widget> _workbookRows(Library lib) {
    final index = workbookUnitIndex();
    final entries = lib.workbookProgress.entries
        .where((e) => e.value.attempts > 0 && index.containsKey(e.key))
        .toList();
    if (entries.isEmpty) {
      return [const _Empty('問題集を解くと、単元ごとの正答率がここに表示されます')];
    }
    final totalAttempts = entries.fold(0, (a, e) => a + e.value.attempts);
    final totalCorrect = entries.fold(0, (a, e) => a + e.value.correct);
    final weak = entries.where((e) => e.value.attempts >= 5).toList()
      ..sort((a, b) => a.value.rate.compareTo(b.value.rate));
    return [
      ListTile(
        dense: true,
        leading: const Icon(Icons.menu_book_outlined),
        title: Text(
          '全体: $totalAttempts問中$totalCorrect問正解'
          '（${totalAttempts == 0 ? 0 : (totalCorrect / totalAttempts * 100).round()}%）'
          ' ・ ${entries.length}単元',
        ),
      ),
      for (final e in weak.take(5))
        ListTile(
          dense: true,
          leading: CircleAvatar(
            backgroundColor: subjectColor(index[e.key]!.subject),
            child: Text(
              '${(e.value.rate * 100).round()}%',
              style: const TextStyle(color: Colors.white, fontSize: 11),
            ),
          ),
          title: Text(index[e.key]!.label, maxLines: 1, overflow: .ellipsis),
          subtitle: Text('${e.value.attempts}問中${e.value.correct}問正解'),
        ),
    ];
  }

  Widget _folderRow({
    required String name,
    required int seconds,
    required int maxSeconds,
    required Color color,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? Theme.of(context).colorScheme.primaryContainer
              : null,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(Icons.folder, size: 18, color: color),
            const SizedBox(width: 8),
            SizedBox(
              width: 92,
              child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            Expanded(
              child: LinearProgressIndicator(
                value: maxSeconds == 0 ? 0 : seconds / maxSeconds,
                minHeight: 12,
                color: color,
                backgroundColor: Colors.grey.shade200,
              ),
            ),
            const SizedBox(width: 8),
            Text(_timeLabel(seconds)),
          ],
        ),
      ),
    );
  }

  int _streakDays(List<StudySession> sessions) {
    if (sessions.isEmpty) return 0;
    final days = sessions
        .map(
          (s) => DateTime(s.startedAt.year, s.startedAt.month, s.startedAt.day),
        )
        .toSet();
    final now = DateTime.now();
    var day = DateTime(now.year, now.month, now.day);
    if (!days.contains(day)) {
      day = day.subtract(const Duration(days: 1));
      if (!days.contains(day)) return 0;
    }
    var streak = 0;
    while (days.contains(day)) {
      streak++;
      day = day.subtract(const Duration(days: 1));
    }
    return streak;
  }

  Widget _statCard(String label, String value) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(label, style: const TextStyle(color: Colors.grey)),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _accuracyRows(
    List<Flashcard> cards,
    String Function(Flashcard) keyOf,
  ) {
    final correct = <String, int>{};
    final total = <String, int>{};
    for (final c in cards) {
      final k = keyOf(c);
      correct[k] = (correct[k] ?? 0) + c.correctCount;
      total[k] = (total[k] ?? 0) + c.correctCount + c.wrongCount;
    }
    final keys = total.keys.where((k) => total[k]! > 0).toList()
      ..sort(
        (a, b) => (correct[a]! / total[a]!).compareTo(correct[b]! / total[b]!),
      );
    if (keys.isEmpty) return const [_Empty('まだ回答記録がありません')];
    return [
      for (final k in keys)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              SizedBox(width: 72, child: Text(k)),
              Expanded(
                child: LinearProgressIndicator(
                  value: correct[k]! / total[k]!,
                  minHeight: 12,
                  color: subjectColor(k),
                  backgroundColor: Colors.grey.shade200,
                ),
              ),
              const SizedBox(width: 8),
              Text('${(correct[k]! / total[k]! * 100).round()}%'),
            ],
          ),
        ),
    ];
  }
}

/// Donut pie chart of folder study-time shares.
class _PiePainter extends CustomPainter {
  _PiePainter(this.entries, this.total, this.holeColor);
  final List<({String name, int seconds, Color color})> entries;
  final int total;
  final Color holeColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (total <= 0) return;
    final rect = Offset.zero & size;
    final paint = Paint()..style = PaintingStyle.fill;
    var start = -math.pi / 2;
    for (final e in entries) {
      final sweep = e.seconds / total * 2 * math.pi;
      paint.color = e.color;
      canvas.drawArc(rect.deflate(4), start, sweep, true, paint);
      start += sweep;
    }
    // Donut hole + total in the middle.
    canvas.drawCircle(
      rect.center,
      size.width * 0.27,
      Paint()..color = holeColor,
    );
    final tp = TextPainter(
      text: TextSpan(
        text: total >= 3600
            ? '${(total / 3600).toStringAsFixed(1)}時間'
            : '${(total / 60).round()}分',
        style: TextStyle(
          color: holeColor.computeLuminance() > 0.5
              ? Colors.black87
              : Colors.white,
          fontSize: 17,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, rect.center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(_PiePainter old) =>
      old.total != total || old.entries.length != entries.length;
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);
  final String text;
  @override
  Widget build(BuildContext context) =>
      StudyEmptyState(icon: Icons.insights_outlined, title: text);
}
