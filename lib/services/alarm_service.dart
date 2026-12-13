import 'package:audioplayers/audioplayers.dart';

/// One selectable alarm sound. The WAV files in assets/alarms/ are
/// synthesized locally (no external audio), a few seconds each and
/// loop-friendly.
class AlarmSound {
  const AlarmSound(this.id, this.name);
  final String id;
  final String name;
  String get asset => 'alarms/$id.wav';
}

const alarmSounds = <AlarmSound>[
  AlarmSound('chime', 'チャイム'),
  AlarmSound('bell', 'ベル'),
  AlarmSound('music_box', 'オルゴール'),
  AlarmSound('marimba', 'マリンバ'),
  AlarmSound('piano', 'ピアノアルペジオ'),
  AlarmSound('xylophone', '木琴'),
  AlarmSound('beep', 'デジタルビープ'),
  AlarmSound('alarm_clock', '目覚まし時計'),
  AlarmSound('fanfare', 'ファンファーレ'),
  AlarmSound('birds', '鳥のさえずり'),
  AlarmSound('waves', '波の音'),
  AlarmSound('synth', 'シンセウェーブ'),
];

AlarmSound alarmSoundById(String? id) =>
    alarmSounds.firstWhere((s) => s.id == id, orElse: () => alarmSounds.first);

/// Next time the daily alarm at [hour]:[minute] fires after [now].
/// If that time today has already passed (or is exactly now), it is
/// tomorrow.
DateTime nextAlarmTime(DateTime now, int hour, int minute) {
  var t = DateTime(now.year, now.month, now.day, hour, minute);
  if (!t.isAfter(now)) t = t.add(const Duration(days: 1));
  return t;
}

/// Human-readable remaining time until the alarm, e.g. 「あと 7時間30分」.
String alarmRemainingLabel(DateTime now, int hour, int minute) {
  final diff = nextAlarmTime(now, hour, minute).difference(now);
  final h = diff.inHours;
  final m = diff.inMinutes % 60;
  if (h == 0 && m == 0) return 'まもなく鳴ります';
  if (h == 0) return 'あと $m分';
  if (m == 0) return 'あと $h時間';
  return 'あと $h時間$m分';
}

/// Plays alarm sounds. One shared player so previews and the real alarm
/// never overlap.
class AlarmPlayer {
  AlarmPlayer._();
  static final instance = AlarmPlayer._();

  final AudioPlayer _player = AudioPlayer();
  bool _playing = false;
  bool get isPlaying => _playing;

  Future<void> play(String soundId, {bool loop = true}) async {
    try {
      await _player.stop();
      await _player.setReleaseMode(loop ? ReleaseMode.loop : ReleaseMode.stop);
      await _player.play(AssetSource(alarmSoundById(soundId).asset));
      _playing = true;
    } catch (_) {
      _playing = false;
    }
  }

  Future<void> stop() async {
    try {
      await _player.stop();
    } catch (_) {}
    _playing = false;
  }
}
