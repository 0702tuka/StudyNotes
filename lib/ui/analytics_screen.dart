import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../services/library_provider.dart';

/// Study analytics: time per subject, accuracy per subject/deck, due cards,
/// study streak and weakest cards. All computed from local data.
class AnalyticsScreen extends ConsumerWidget {
  const AnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lib = ref.watch(libraryProvider);
    if (lib == null) return const Center(child: CircularProgressIndicator());

    final minutesBySubject = <String, int>{};
    for (final s in lib.sessions) {
      minutesBySubject[s.subject] =
          (minutesBySubject[s.subject] ?? 0) + (s.seconds ~/ 60);
    }
    final dueCount = lib.cards.where((c) => c.isDue).length;
    final streak = _streakDays(lib.sessions);
    final weak = lib.cards.where((c) => c.wrongCount > 0).toList()
      ..sort((a, b) {
        final byWrong = b.wrongCount.compareTo(a.wrongCount);
        return byWrong != 0 ? byWrong : a.accuracy.compareTo(b.accuracy);
      });

    return Scaffold(
      appBar: AppBar(title: const Text('学習分析')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              _statCard('連続学習', '$streak日'),
              _statCard('復習期限', '$dueCount枚'),
              _statCard(
                '総学習時間',
                '${minutesBySubject.values.fold(0, (a, b) => a + b)}分',
              ),
            ],
          ),
          const SizedBox(height: 20),
          const _Header('教科別 学習時間'),
          if (minutesBySubject.isEmpty)
            const _Empty('まだ学習記録がありません')
          else
            ..._barRows(
              minutesBySubject.entries.toList()
                ..sort((a, b) => b.value.compareTo(a.value)),
              (v) => '$v分',
            ),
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
                  backgroundColor: Color(
                    subjectColors[c.subject] ?? 0xFF8A93A6,
                  ),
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

  List<Widget> _barRows(
    List<MapEntry<String, int>> entries,
    String Function(int) format,
  ) {
    final max = entries.fold(0, (a, e) => e.value > a ? e.value : a);
    return [
      for (final e in entries)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              SizedBox(width: 72, child: Text(e.key)),
              Expanded(
                child: LinearProgressIndicator(
                  value: max == 0 ? 0 : e.value / max,
                  minHeight: 12,
                  color: Color(subjectColors[e.key] ?? 0xFF8A93A6),
                  backgroundColor: Colors.grey.shade200,
                ),
              ),
              const SizedBox(width: 8),
              Text(format(e.value)),
            ],
          ),
        ),
    ];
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
                  color: Color(subjectColors[k] ?? 0xFF8A93A6),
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
      Text(text, style: const TextStyle(color: Colors.grey));
}
