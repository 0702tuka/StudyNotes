import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/alarm_service.dart';
import '../services/library_provider.dart';

/// Watches the alarms while the app is running (any screen): the legacy
/// single alarm in settings plus every enabled alarm from the alarm tab.
/// When a set time arrives it loops that alarm's sound and shows a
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

  /// 'alarmId yyyy-m-d H:M' keys already fired, to avoid repeats.
  final Set<String> _firedKeys = {};
  DateTime? _snoozeUntil;
  String _snoozeSoundId = 'chime';
  String _snoozeLabel = 'アラーム';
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
    final lib = ref.read(libraryProvider);
    if (lib == null) return;
    final now = DateTime.now();
    if (_snoozeUntil != null) {
      if (!now.isBefore(_snoozeUntil!)) {
        _snoozeUntil = null;
        _ring(_snoozeSoundId, _snoozeLabel, snoozed: true);
      }
      return;
    }
    final minuteKey =
        '${now.year}-${now.month}-${now.day} '
        '${now.hour}:${now.minute}';
    // Drop stale fired keys so the set stays small.
    _firedKeys.removeWhere((k) => !k.endsWith(minuteKey));

    final settings = lib.settings;
    if (settings.alarmEnabled &&
        now.hour == settings.alarmHour &&
        now.minute == settings.alarmMinute) {
      final key = 'legacy $minuteKey';
      if (_firedKeys.add(key)) {
        _ring(settings.alarmSoundId, 'アラーム');
        return;
      }
    }
    for (final alarm in lib.alarms) {
      if (!alarm.enabled) continue;
      if (!alarm.weekdays.contains(now.weekday)) continue;
      if (now.hour != alarm.hour || now.minute != alarm.minute) continue;
      final key = '${alarm.id} $minuteKey';
      if (_firedKeys.add(key)) {
        _ring(alarm.soundId, alarm.label);
        return;
      }
    }
  }

  Future<void> _ring(
    String soundId,
    String label, {
    bool snoozed = false,
  }) async {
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
        title: Text(snoozed ? 'スヌーズ中です' : label),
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
      _snoozeSoundId = soundId;
      _snoozeLabel = label;
      _snoozeUntil = DateTime.now().add(const Duration(minutes: 5));
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
