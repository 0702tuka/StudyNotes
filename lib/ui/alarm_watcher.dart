import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/alarm_service.dart';
import '../services/library_provider.dart';

/// Watches the daily study alarm while the app is running (any screen).
/// When the set time arrives it loops the chosen sound and shows a
/// dialog with スヌーズ (5分) / 停止.
class AlarmWatcher extends ConsumerStatefulWidget {
  const AlarmWatcher({
    super.key,
    required this.navigatorKey,
    required this.child,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  ConsumerState<AlarmWatcher> createState() => _AlarmWatcherState();
}

class _AlarmWatcherState extends ConsumerState<AlarmWatcher> {
  Timer? _timer;

  /// 'yyyy-m-d H:M' of the alarm minute already fired, to avoid repeats.
  String? _firedKey;
  DateTime? _snoozeUntil;
  bool _ringing = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _check());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _check() {
    if (_ringing) return;
    final settings = ref.read(libraryProvider)?.settings;
    if (settings == null) return;
    final now = DateTime.now();
    if (_snoozeUntil != null) {
      if (!now.isBefore(_snoozeUntil!)) {
        _snoozeUntil = null;
        _ring(settings.alarmSoundId, snoozed: true);
      }
      return;
    }
    if (!settings.alarmEnabled) return;
    if (now.hour == settings.alarmHour && now.minute == settings.alarmMinute) {
      final key =
          '${now.year}-${now.month}-${now.day} ${now.hour}:${now.minute}';
      if (_firedKey == key) return;
      _firedKey = key;
      _ring(settings.alarmSoundId);
    }
  }

  Future<void> _ring(String soundId, {bool snoozed = false}) async {
    final nav = widget.navigatorKey.currentState;
    if (nav == null) return;
    _ringing = true;
    HapticFeedback.heavyImpact();
    await AlarmPlayer.instance.play(soundId, loop: true);
    if (!mounted) return;
    final action = await showDialog<String>(
      context: nav.context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.alarm, size: 44),
        title: Text(snoozed ? 'スヌーズ中です' : 'アラームの時間です'),
        content: const Text('勉強を始めましょう！'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'snooze'),
            child: const Text('スヌーズ（5分）'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'stop'),
            child: const Text('停止'),
          ),
        ],
      ),
    );
    await AlarmPlayer.instance.stop();
    _ringing = false;
    if (action == 'snooze') {
      _snoozeUntil = DateTime.now().add(const Duration(minutes: 5));
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
