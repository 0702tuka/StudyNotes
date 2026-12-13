import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../services/alarm_service.dart';
import '../services/library_provider.dart';

/// Shared alarm-sound picker sheet with preview. Returns the chosen
/// sound id, or null when dismissed without choosing.
Future<String?> pickAlarmSound(
  BuildContext context, {
  required String current,
}) async {
  var selected = current;
  var previewing = false;
  final result = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text(
                    'アラーム音',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, selected),
                    child: const Text('完了'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final sound in alarmSounds)
                      ListTile(
                        leading: Icon(
                          selected == sound.id
                              ? Icons.check_circle
                              : Icons.circle_outlined,
                          color: selected == sound.id
                              ? Theme.of(ctx).colorScheme.primary
                              : null,
                        ),
                        title: Text(sound.name),
                        trailing: IconButton(
                          tooltip: '試聴',
                          icon: const Icon(Icons.play_arrow),
                          onPressed: () {
                            previewing = true;
                            AlarmPlayer.instance.play(sound.id, loop: false);
                          },
                        ),
                        onTap: () {
                          setLocal(() => selected = sound.id);
                          previewing = true;
                          AlarmPlayer.instance.play(sound.id, loop: false);
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  if (previewing) await AlarmPlayer.instance.stop();
  return result;
}

/// Remaining-time label for an absolute [target] (e.g. 「あと 7時間30分」).
String remainingUntilLabel(DateTime now, DateTime target) {
  final diff = target.difference(now);
  if (diff.inSeconds <= 0) return 'まもなく鳴ります';
  final d = diff.inDays;
  final h = diff.inHours % 24;
  final m = diff.inMinutes % 60;
  if (d > 0) return 'あと $d日$h時間';
  if (h == 0 && m == 0) return 'まもなく鳴ります';
  if (h == 0) return 'あと $m分';
  if (m == 0) return 'あと $h時間';
  return 'あと $h時間$m分';
}

/// Alarm tab: multiple alarms with time, weekdays, sound and label.
/// Alarms ring while the app is running (see AlarmWatcher).
class AlarmScreen extends ConsumerStatefulWidget {
  const AlarmScreen({super.key});
  @override
  ConsumerState<AlarmScreen> createState() => _AlarmScreenState();
}

class _AlarmScreenState extends ConsumerState<AlarmScreen> {
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lib = ref.watch(libraryProvider);
    if (lib == null) return const Center(child: CircularProgressIndicator());
    final now = DateTime.now();
    final alarms = [...lib.alarms]
      ..sort((a, b) {
        final am = a.hour * 60 + a.minute;
        final bm = b.hour * 60 + b.minute;
        return am.compareTo(bm);
      });
    DateTime? next;
    for (final a in alarms) {
      final t = a.nextFire(now);
      if (t != null && (next == null || t.isBefore(next))) next = t;
    }
    return Scaffold(
      appBar: AppBar(title: const Text('アラーム')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editAlarm(context, null),
        icon: const Icon(Icons.alarm_add),
        label: const Text('アラームを追加'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          if (next != null)
            Card(
              child: ListTile(
                leading: const Icon(Icons.alarm_on),
                title: Text(
                  '次は ${next.hour.toString().padLeft(2, '0')}:'
                  '${next.minute.toString().padLeft(2, '0')}',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                subtitle: Text(
                  '${remainingUntilLabel(now, next)}に鳴ります（アプリ起動中）',
                ),
              ),
            ),
          if (alarms.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Text(
                'アラームがまだありません\n「アラームを追加」から勉強開始の時刻などを設定しましょう',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
            ),
          for (final alarm in alarms) _alarmCard(context, alarm, now),
        ],
      ),
    );
  }

  Widget _alarmCard(BuildContext context, AlarmItem alarm, DateTime now) {
    final notifier = ref.read(libraryProvider.notifier);
    final fire = alarm.nextFire(now);
    final dim = !alarm.enabled;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 5),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _editAlarm(context, alarm),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 8, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      alarm.timeLabel,
                      style: TextStyle(
                        fontSize: 38,
                        fontWeight: FontWeight.w800,
                        color: dim ? Theme.of(context).disabledColor : null,
                      ),
                    ),
                    Text(
                      '${alarm.label} ・ ${alarm.weekdaysLabel} ・ '
                      '${alarmSoundById(alarm.soundId).name}'
                      '${fire != null ? ' ・ ${remainingUntilLabel(now, fire)}' : ''}',
                      style: TextStyle(
                        color: dim ? Theme.of(context).disabledColor : null,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: alarm.enabled,
                onChanged: (v) => notifier.mutate((_) => alarm.enabled = v),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _editAlarm(BuildContext context, AlarmItem? existing) async {
    final notifier = ref.read(libraryProvider.notifier);
    final labelCtrl = TextEditingController(text: existing?.label ?? '勉強開始');
    var time = TimeOfDay(
      hour: existing?.hour ?? 7,
      minute: existing?.minute ?? 0,
    );
    var soundId = existing?.soundId ?? 'chime';
    var enabled = existing?.enabled ?? true;
    final weekdays = {...?existing?.weekdays};
    if (weekdays.isEmpty) weekdays.addAll([1, 2, 3, 4, 5, 6, 7]);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(existing == null ? 'アラームを追加' : 'アラームを編集'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: TextButton(
                    onPressed: () async {
                      final picked = await showTimePicker(
                        context: ctx,
                        initialTime: time,
                      );
                      if (picked != null) setLocal(() => time = picked);
                    },
                    child: Text(
                      '${time.hour.toString().padLeft(2, '0')}:'
                      '${time.minute.toString().padLeft(2, '0')}',
                      style: const TextStyle(
                        fontSize: 44,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                TextField(
                  controller: labelCtrl,
                  decoration: const InputDecoration(labelText: '名前'),
                ),
                const SizedBox(height: 12),
                const Text('鳴らす曜日'),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final (label, value) in const [
                      ('日', DateTime.sunday),
                      ('月', DateTime.monday),
                      ('火', DateTime.tuesday),
                      ('水', DateTime.wednesday),
                      ('木', DateTime.thursday),
                      ('金', DateTime.friday),
                      ('土', DateTime.saturday),
                    ])
                      FilterChip(
                        label: Text(label),
                        selected: weekdays.contains(value),
                        onSelected: (sel) => setLocal(() {
                          if (sel) {
                            weekdays.add(value);
                          } else {
                            weekdays.remove(value);
                          }
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.music_note_outlined, size: 20),
                    const SizedBox(width: 6),
                    Expanded(child: Text('音：${alarmSoundById(soundId).name}')),
                    OutlinedButton(
                      onPressed: () async {
                        final picked = await pickAlarmSound(
                          ctx,
                          current: soundId,
                        );
                        if (picked != null) setLocal(() => soundId = picked);
                      },
                      child: const Text('選ぶ・試聴'),
                    ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('有効にする'),
                  value: enabled,
                  onChanged: (v) => setLocal(() => enabled = v),
                ),
              ],
            ),
          ),
          actions: [
            if (existing != null)
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx, false);
                  notifier.mutate(
                    (lib) => lib.alarms.removeWhere((a) => a.id == existing.id),
                  );
                },
                child: const Text('削除', style: TextStyle(color: Colors.red)),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('キャンセル'),
            ),
            FilledButton(
              onPressed: weekdays.isEmpty
                  ? null
                  : () => Navigator.pop(ctx, true),
              child: Text(existing == null ? '追加' : '保存'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    notifier.mutate((lib) {
      if (existing == null) {
        lib.alarms.add(
          AlarmItem(
            label: labelCtrl.text.trim().isEmpty
                ? 'アラーム'
                : labelCtrl.text.trim(),
            hour: time.hour,
            minute: time.minute,
            enabled: enabled,
            soundId: soundId,
            weekdays: weekdays.toList()..sort(),
          ),
        );
      } else {
        existing
          ..label = labelCtrl.text.trim().isEmpty
              ? 'アラーム'
              : labelCtrl.text.trim()
          ..hour = time.hour
          ..minute = time.minute
          ..enabled = enabled
          ..soundId = soundId
          ..weekdays = (weekdays.toList()..sort());
      }
    });
  }
}
