import 'dart:async';
import 'theme.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../services/alarm_service.dart';
import '../services/library_provider.dart';
import 'alarm_screen.dart';

enum _Mode { pomodoro, countdown, stopwatch }

class TimerScreen extends ConsumerStatefulWidget {
  const TimerScreen({super.key});
  @override
  ConsumerState<TimerScreen> createState() => _TimerScreenState();
}

class _TimerScreenState extends ConsumerState<TimerScreen> {
  _Mode _mode = _Mode.pomodoro;
  String _subject = '数学';
  int _focusMinutes = 25;
  int _breakMinutes = 5;
  bool _onBreak = false;
  int _remaining = 25 * 60;

  /// Free timer (カウントダウン改め「タイマー」) duration in seconds.
  int _timerSeconds = 25 * 60;
  int _elapsed = 0;
  bool _running = false;
  Timer? _timer;
  DateTime? _startedAt;

  /// Ticks every second so the alarm remaining time stays fresh.
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  int get _total => switch (_mode) {
    _Mode.stopwatch => 0,
    _Mode.countdown => _timerSeconds,
    _Mode.pomodoro => (_onBreak ? _breakMinutes : _focusMinutes) * 60,
  };

  String get _display {
    final s = _mode == _Mode.stopwatch ? _elapsed : _remaining;
    final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
    final mm = m.toString().padLeft(2, '0');
    final ss = sec.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
  }

  void _reset() {
    _timer?.cancel();
    setState(() {
      _running = false;
      _elapsed = 0;
      _onBreak = false;
      _remaining = _mode == _Mode.countdown
          ? _timerSeconds
          : _focusMinutes * 60;
      _startedAt = null;
    });
  }

  void _toggle() {
    if (_running) {
      _timer?.cancel();
      setState(() => _running = false);
      return;
    }
    _startedAt ??= DateTime.now();
    setState(() => _running = true);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        if (_mode == _Mode.stopwatch) {
          _elapsed++;
        } else {
          _remaining--;
          if (!_onBreak) _elapsed++;
          if (_remaining <= 0) {
            HapticFeedback.heavyImpact();
            if (_mode == _Mode.pomodoro) {
              final soundId =
                  ref.read(libraryProvider)?.settings.alarmSoundId ?? 'chime';
              AlarmPlayer.instance.play(soundId, loop: false);
              _onBreak = !_onBreak;
              _remaining = (_onBreak ? _breakMinutes : _focusMinutes) * 60;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(_onBreak ? '休憩時間です' : '集中を再開しましょう')),
              );
            } else {
              _timer?.cancel();
              _running = false;
              _remaining = 0;
              _saveSession();
              _ringCountdownDone();
            }
          }
        }
      });
    });
  }

  Future<void> _ringCountdownDone() async {
    final soundId = ref.read(libraryProvider)?.settings.alarmSoundId ?? 'chime';
    await AlarmPlayer.instance.play(soundId, loop: true);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.timer_off_outlined, size: 44),
        title: const Text('時間になりました'),
        content: const Text('タイマーが終わりました。お疲れさま！'),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('停止'),
          ),
        ],
      ),
    );
    await AlarmPlayer.instance.stop();
  }

  void _saveSession() {
    if (_elapsed < 10) return;
    ref.read(libraryProvider.notifier).mutate((lib) {
      lib.sessions.add(
        StudySession(
          subject: _subject,
          startedAt: _startedAt ?? DateTime.now(),
          seconds: _elapsed,
        ),
      );
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$_subject の学習 ${(_elapsed / 60).ceil()} 分を記録しました'),
      ),
    );
    _elapsed = 0;
    _startedAt = null;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lib = ref.watch(libraryProvider);
    if (lib == null) return const Center(child: CircularProgressIndicator());
    final now = DateTime.now();
    int sumSince(Duration d) => lib.sessions
        .where((s) => s.startedAt.isAfter(now.subtract(d)))
        .fold<int>(0, (a, s) => a + s.seconds);
    final today = lib.sessions
        .where(
          (s) =>
              s.startedAt.year == now.year &&
              s.startedAt.month == now.month &&
              s.startedAt.day == now.day,
        )
        .fold<int>(0, (a, s) => a + s.seconds);
    final bySubject = <String, int>{};
    for (final s in lib.sessions.where(
      (s) => s.startedAt.isAfter(now.subtract(const Duration(days: 7))),
    )) {
      bySubject[s.subject] = (bySubject[s.subject] ?? 0) + s.seconds;
    }
    final maxSubject = bySubject.values
        .fold(1, (a, b) => a > b ? a : b)
        .toDouble();

    return Scaffold(
      appBar: AppBar(title: const Text('学習タイマー')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          SegmentedButton<_Mode>(
            segments: const [
              ButtonSegment(value: _Mode.pomodoro, label: Text('ポモドーロ')),
              ButtonSegment(value: _Mode.countdown, label: Text('タイマー')),
              ButtonSegment(value: _Mode.stopwatch, label: Text('ストップウォッチ')),
            ],
            selected: {_mode},
            onSelectionChanged: (s) {
              setState(() => _mode = s.first);
              _reset();
            },
          ),
          const SizedBox(height: 24),
          Center(
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 240,
                  height: 240,
                  child: CircularProgressIndicator(
                    value: _mode == _Mode.stopwatch || _total == 0
                        ? null
                        : 1 - _remaining / _total,
                    strokeWidth: 10,
                    backgroundColor: Colors.grey.shade200,
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _display,
                      style: const TextStyle(
                        fontSize: 52,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      _mode == _Mode.pomodoro
                          ? (_onBreak ? '休憩中' : '集中中')
                          : _subject,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: _reset,
                icon: const Icon(Icons.restart_alt),
                label: const Text('リセット'),
              ),
              const SizedBox(width: 12),
              FilledButton.icon(
                onPressed: _toggle,
                icon: Icon(_running ? Icons.pause : Icons.play_arrow),
                label: Text(_running ? '一時停止' : '開始'),
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                onPressed: _elapsed >= 10
                    ? () {
                        _timer?.cancel();
                        setState(() => _running = false);
                        _saveSession();
                        _reset();
                      }
                    : null,
                icon: const Icon(Icons.save_outlined),
                label: const Text('記録'),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Builder(
            builder: (ctx) {
              // Subjects are the user's folder names; fall back to the
              // subject presets when no folder exists yet.
              final folderNames = <String>{for (final f in lib.folders) f.name}
                  .toList();
              final options = folderNames.isNotEmpty
                  ? folderNames
                  : subjectColors.keys.toList();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    folderNames.isNotEmpty ? 'フォルダ' : '教科',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final s in options)
                        ChoiceChip(
                          label: Text(s),
                          selected: _subject == s,
                          onSelected: (_) => setState(() => _subject = s),
                        ),
                      if (!options.contains(_subject))
                        ChoiceChip(
                          label: Text(_subject),
                          selected: true,
                          onSelected: (_) {},
                        ),
                      ActionChip(
                        avatar: const Icon(Icons.edit_outlined, size: 16),
                        label: const Text('自由入力'),
                        onPressed: _customSubject,
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
          if (_mode == _Mode.countdown) ...[
            const SizedBox(height: 16),
            _timerDurationPicker(),
          ],
          if (_mode == _Mode.pomodoro) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                const Text('集中'),
                Expanded(
                  child: Slider(
                    value: _focusMinutes.toDouble(),
                    min: 5,
                    max: 90,
                    divisions: 17,
                    label: '$_focusMinutes分',
                    onChanged: _running
                        ? null
                        : (v) => setState(() {
                            _focusMinutes = v.round();
                            if (!_onBreak) _remaining = _focusMinutes * 60;
                          }),
                  ),
                ),
                Text('$_focusMinutes分'),
              ],
            ),
            if (_mode == _Mode.pomodoro)
              Row(
                children: [
                  const Text('休憩'),
                  Expanded(
                    child: Slider(
                      value: _breakMinutes.toDouble(),
                      min: 1,
                      max: 30,
                      divisions: 29,
                      label: '$_breakMinutes分',
                      onChanged: _running
                          ? null
                          : (v) => setState(() => _breakMinutes = v.round()),
                    ),
                  ),
                  Text('$_breakMinutes分'),
                ],
              ),
          ],
          const SizedBox(height: 28),
          _alarmCard(lib),
          const SizedBox(height: 28),
          const Text(
            '学習記録',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _statCard('今日', today),
              _statCard('今週', sumSince(const Duration(days: 7))),
              _statCard('今月', sumSince(const Duration(days: 30))),
            ],
          ),
          const SizedBox(height: 16),
          Builder(
            builder: (ctx) {
              final goal = lib.settings.weeklyGoalMinutes;
              final weekMin = sumSince(const Duration(days: 7)) ~/ 60;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '週間目標 $weekMin / $goal 分'
                    '${weekMin >= goal ? ' 達成！' : ''}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(
                    value: goal == 0 ? 0 : (weekMin / goal).clamp(0.0, 1.0),
                    minHeight: 12,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          if (bySubject.isEmpty)
            const Text(
              'まだ記録がありません。タイマーで学習を記録しましょう。',
              style: TextStyle(color: Colors.grey),
            )
          else
            for (final e
                in bySubject.entries.toList()
                  ..sort((a, b) => b.value.compareTo(a.value)))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    SizedBox(width: 56, child: Text(e.key)),
                    Expanded(
                      child: LinearProgressIndicator(
                        value: e.value / maxSubject,
                        minHeight: 12,
                        color: () {
                          final folder = lib.folders
                              .where((f) => f.name == e.key)
                              .firstOrNull;
                          return folder != null
                              ? Color(folder.colorValue)
                              : subjectColor(e.key);
                        }(),
                        backgroundColor: Colors.grey.shade200,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('${(e.value / 60).round()}分'),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  Future<void> _customSubject() async {
    final ctrl = TextEditingController(text: _subject);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('名前を自由入力'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(labelText: 'フォルダ名・教科名'),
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
            child: const Text('決定'),
          ),
        ],
      ),
    );
    if (ok == true && ctrl.text.trim().isNotEmpty) {
      setState(() => _subject = ctrl.text.trim());
    }
  }

  /// Timer duration: presets plus a free 時・分・秒 input.
  Widget _timerDurationPicker() {
    const presets = [60, 180, 300, 600, 900, 1500, 1800, 2700, 3600, 5400];
    String label(int sec) => sec < 3600
        ? '${sec ~/ 60}分'
        : '${sec ~/ 3600}時間${sec % 3600 == 0 ? '' : '${(sec % 3600) ~/ 60}分'}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('時間', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final sec in presets)
              ChoiceChip(
                label: Text(label(sec)),
                selected: _timerSeconds == sec,
                onSelected: _running
                    ? null
                    : (_) => setState(() {
                        _timerSeconds = sec;
                        _remaining = sec;
                      }),
              ),
            ActionChip(
              avatar: const Icon(Icons.tune, size: 16),
              label: const Text('自由に設定'),
              onPressed: _running ? null : _customTimerDuration,
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _customTimerDuration() async {
    var h = _timerSeconds ~/ 3600;
    var m = (_timerSeconds % 3600) ~/ 60;
    var sec = _timerSeconds % 60;
    Widget field(String label, int value, int max, void Function(int) set) {
      final ctrl = TextEditingController(text: '$value');
      return Expanded(
        child: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
          ),
          onChanged: (t) {
            final v = int.tryParse(t) ?? 0;
            set(v.clamp(0, max));
          },
        ),
      );
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('タイマーの時間'),
          content: Row(
            children: [
              field('時間', h, 99, (v) => h = v),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child: Text(':'),
              ),
              field('分', m, 59, (v) => m = v),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child: Text(':'),
              ),
              field('秒', sec, 59, (v) => sec = v),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('キャンセル'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('決定'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      final total = h * 3600 + m * 60 + sec;
      if (total > 0) {
        setState(() {
          _timerSeconds = total;
          _remaining = total;
        });
      }
    }
  }

  Widget _alarmCard(Library lib) {
    final settings = lib.settings;
    final notifier = ref.read(libraryProvider.notifier);
    final hh = settings.alarmHour.toString().padLeft(2, '0');
    final mm = settings.alarmMinute.toString().padLeft(2, '0');
    final sound = alarmSoundById(settings.alarmSoundId);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.alarm),
                const SizedBox(width: 8),
                const Text(
                  'アラーム',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                Switch(
                  value: settings.alarmEnabled,
                  onChanged: (v) =>
                      notifier.mutate((l) => l.settings.alarmEnabled = v),
                ),
              ],
            ),
            Row(
              children: [
                TextButton(
                  onPressed: () async {
                    final picked = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay(
                        hour: settings.alarmHour,
                        minute: settings.alarmMinute,
                      ),
                    );
                    if (picked != null) {
                      notifier.mutate((l) {
                        l.settings.alarmHour = picked.hour;
                        l.settings.alarmMinute = picked.minute;
                        l.settings.alarmEnabled = true;
                      });
                    }
                  },
                  child: Text(
                    '$hh:$mm',
                    style: TextStyle(
                      fontSize: 40,
                      fontWeight: FontWeight.w800,
                      color: settings.alarmEnabled
                          ? null
                          : Theme.of(context).disabledColor,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    settings.alarmEnabled
                        ? '${alarmRemainingLabel(DateTime.now(), settings.alarmHour, settings.alarmMinute)}に鳴ります（アプリ起動中）'
                        : '好きな時刻に設定できます',
                    style: const TextStyle(color: Colors.grey),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.music_note_outlined, size: 20),
                const SizedBox(width: 6),
                Text('音：${sound.name}'),
                const Spacer(),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await pickAlarmSound(
                      context,
                      current: settings.alarmSoundId,
                    );
                    if (picked != null) {
                      notifier.mutate((l) => l.settings.alarmSoundId = picked);
                    }
                  },
                  icon: const Icon(Icons.library_music_outlined),
                  label: const Text('音を選ぶ・試聴'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _statCard(String label, int seconds) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              Text(label, style: const TextStyle(color: Colors.grey)),
              const SizedBox(height: 4),
              Text(
                seconds >= 3600
                    ? '${(seconds / 3600).toStringAsFixed(1)}時間'
                    : '${(seconds / 60).round()}分',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
