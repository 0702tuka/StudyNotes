import 'dart:async';
import 'theme.dart';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:record/record.dart';

import '../models/models.dart';
import '../services/library_provider.dart';
import 'recording_actions.dart';

/// Class recording. Recording only starts on explicit user action and the
/// recording state is always visible (school rules / permission premise).
class RecordingScreen extends ConsumerStatefulWidget {
  const RecordingScreen({super.key});
  @override
  ConsumerState<RecordingScreen> createState() => _RecordingScreenState();
}

class _RecordingScreenState extends ConsumerState<RecordingScreen> {
  static const _rates = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

  final _recorder = AudioRecorder();
  final _player = AudioPlayer();
  final _searchController = TextEditingController();

  // Recording state.
  bool _recording = false;
  bool _recordPaused = false;
  int _elapsed = 0;
  Timer? _timer;
  DateTime? _startedAt;

  // Playback state. [_playingId] is the recording loaded in the player
  // (playing, paused, or finished); [_isPlaying] says whether it is
  // actually sounding right now.
  String? _playingId;
  bool _isPlaying = false;
  bool _finished = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  double? _seekingMs;
  double _rate = 1.0;
  final List<StreamSubscription<dynamic>> _playerSubs = [];

  String _query = '';

  @override
  void initState() {
    super.initState();
    _playerSubs.add(
      _player.onPositionChanged.listen((pos) {
        if (mounted && _seekingMs == null) {
          setState(() => _position = pos);
        }
      }),
    );
    _playerSubs.add(
      _player.onDurationChanged.listen((dur) {
        if (mounted) setState(() => _duration = dur);
      }),
    );
    _playerSubs.add(
      _player.onPlayerComplete.listen((_) {
        if (mounted) {
          setState(() {
            _isPlaying = false;
            _finished = true;
            _position = _duration;
          });
        }
      }),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final sub in _playerSubs) {
      sub.cancel();
    }
    _searchController.dispose();
    _recorder.dispose();
    _player.dispose();
    super.dispose();
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  // ---------------------------------------------------------------- recording

  Future<void> _toggleRecord() async {
    if (_recording) {
      final path = await _recorder.stop();
      _timer?.cancel();
      setState(() {
        _recording = false;
        _recordPaused = false;
      });
      if (path != null) {
        final now = _startedAt ?? DateTime.now();
        saveRecording(
          ref,
          title: '録音 ${fmtClock(now)}',
          path: path,
          startedAt: now,
          seconds: _elapsed,
        );
      }
      return;
    }
    final path = await beginRecording(context, ref, _recorder);
    if (path == null) return;
    _startedAt = DateTime.now();
    setState(() {
      _recording = true;
      _recordPaused = false;
      _elapsed = 0;
    });
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      // Elapsed time must not advance while paused.
      if (mounted && !_recordPaused) setState(() => _elapsed++);
    });
  }

  Future<void> _toggleRecordPause() async {
    if (!_recording) return;
    try {
      if (_recordPaused) {
        await _recorder.resume();
      } else {
        await _recorder.pause();
      }
      if (mounted) setState(() => _recordPaused = !_recordPaused);
    } catch (e) {
      _snack(_recordPaused ? '録音を再開できませんでした: $e' : '録音を一時停止できませんでした: $e');
    }
  }

  // ----------------------------------------------------------------- playback

  Future<void> _togglePlay(Recording r) async {
    try {
      if (_playingId == r.id && !_finished) {
        if (_isPlaying) {
          await _player.pause();
          if (mounted) setState(() => _isPlaying = false);
        } else {
          await _player.resume();
          if (_player.state != PlayerState.playing) {
            // Resume did not take (e.g. after seeking past the end on some
            // platforms); restart from the current position instead.
            await _player.play(DeviceFileSource(r.path));
            if (_position > Duration.zero) await _player.seek(_position);
            await _player.setPlaybackRate(_rate);
          }
          if (mounted) setState(() => _isPlaying = true);
        }
        return;
      }
      // New recording, or replaying a finished one from the start.
      setState(() {
        _playingId = r.id;
        _isPlaying = true;
        _finished = false;
        _position = Duration.zero;
        _duration = Duration(seconds: r.seconds);
        _seekingMs = null;
      });
      await _player.play(DeviceFileSource(r.path));
      await _player.setPlaybackRate(_rate);
      final dur = await _player.getDuration();
      if (dur != null && mounted && _playingId == r.id) {
        setState(() => _duration = dur);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _playingId = null;
          _isPlaying = false;
        });
      }
      _snack('再生できませんでした: $e');
    }
  }

  Future<void> _stopPlayback() async {
    await _player.stop();
    if (!mounted) return;
    setState(() {
      _playingId = null;
      _isPlaying = false;
      _finished = false;
      _position = Duration.zero;
      _duration = Duration.zero;
      _seekingMs = null;
    });
  }

  Future<void> _seekTo(double ms) async {
    final target = Duration(milliseconds: ms.round());
    setState(() {
      _seekingMs = null;
      _position = target;
      if (target < _duration) _finished = false;
    });
    try {
      await _player.seek(target);
    } catch (e) {
      _snack('シークできませんでした: $e');
    }
  }

  Future<void> _setRate(double rate) async {
    setState(() => _rate = rate);
    if (_playingId == null) return;
    try {
      await _player.setPlaybackRate(rate);
    } catch (e) {
      _snack('再生速度を変更できませんでした: $e');
    }
  }

  // ------------------------------------------------------------------- search

  bool _matches(Recording r, String query) =>
      r.title.toLowerCase().contains(query.toLowerCase());

  String _fmt(int sec) =>
      '${sec ~/ 60}:${(sec % 60).toString().padLeft(2, '0')}';

  String _fmtDuration(Duration d) => _fmt(d.inSeconds);

  String _rateLabel(double rate) =>
      rate == rate.roundToDouble() ? '${rate.toInt()}.0倍' : '$rate倍';

  // ----------------------------------------------------------------------- UI

  Widget _recordCard(BuildContext context) {
    final paused = _recording && _recordPaused;
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _recording
            ? (paused ? Colors.orange : Colors.red).withValues(alpha: 0.12)
            : Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (_recording) ...[
                Icon(
                  paused ? Icons.pause_circle : Icons.fiber_manual_record,
                  color: paused ? Colors.orange : Colors.red,
                ),
                const SizedBox(width: 8),
              ],
              Text(
                !_recording
                    ? '録音していません'
                    : paused
                    ? '一時停止中 ${_fmt(_elapsed)}'
                    : '録音中 ${_fmt(_elapsed)}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            '録音は学校のルールと先生の許可を確認してから行ってください',
            style: TextStyle(color: Colors.grey, fontSize: 12),
          ),
          const SizedBox(height: 16),
          if (!_recording)
            FilledButton.icon(
              onPressed: _toggleRecord,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 14,
                ),
              ),
              icon: const Icon(Icons.mic),
              label: const Text('録音を開始'),
            )
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: _toggleRecordPause,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 14,
                    ),
                  ),
                  icon: Icon(paused ? Icons.play_arrow : Icons.pause),
                  label: Text(paused ? '再開' : '一時停止'),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  onPressed: _toggleRecord,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.red,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 14,
                    ),
                  ),
                  icon: const Icon(Icons.stop),
                  label: const Text('停止して保存'),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _playerBar(BuildContext context, Recording r) {
    final totalMs = _duration.inMilliseconds.toDouble();
    final shownMs = (_seekingMs ?? _position.inMilliseconds.toDouble()).clamp(
      0.0,
      totalMs > 0 ? totalMs : 0.0,
    );
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: _isPlaying ? '一時停止' : '再生',
                icon: Icon(
                  _isPlaying ? Icons.pause_circle : Icons.play_circle,
                  size: 36,
                ),
                onPressed: () => _togglePlay(r),
              ),
              Expanded(
                child: Text(
                  r.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                tooltip: '再生を終了',
                icon: const Icon(Icons.stop_circle_outlined),
                onPressed: _stopPlayback,
              ),
            ],
          ),
          Row(
            children: [
              Text(
                _fmtDuration(Duration(milliseconds: shownMs.round())),
                style: const TextStyle(fontSize: 12),
              ),
              Expanded(
                child: Slider(
                  value: shownMs,
                  max: totalMs > 0 ? totalMs : 1,
                  onChanged: totalMs > 0
                      ? (v) => setState(() => _seekingMs = v)
                      : null,
                  onChangeEnd: totalMs > 0 ? _seekTo : null,
                ),
              ),
              Text(
                _fmtDuration(_duration),
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('再生速度', style: TextStyle(fontSize: 12)),
              for (final rate in _rates)
                ChoiceChip(
                  label: Text(_rateLabel(rate)),
                  selected: _rate == rate,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => _setRate(rate),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _searchField() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: TextField(
        controller: _searchController,
        onChanged: (v) => setState(() => _query = v.trim()),
        decoration: InputDecoration(
          hintText: 'タイトルを検索',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: _query.isEmpty
              ? null
              : IconButton(
                  tooltip: '検索をクリア',
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _query = '');
                  },
                ),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          isDense: true,
        ),
      ),
    );
  }

  Widget _recordingTile(Recording r) {
    final isLoaded = _playingId == r.id;
    return Card(
      child: ListTile(
        leading: IconButton(
          tooltip: isLoaded && _isPlaying ? '一時停止' : '再生',
          icon: Icon(
            isLoaded && _isPlaying ? Icons.pause_circle : Icons.play_circle,
            size: 34,
          ),
          onPressed: () => _togglePlay(r),
        ),
        title: Text(r.title),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${r.createdAt.month}/${r.createdAt.day} ・ ${_fmt(r.seconds)}',
            ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: '削除',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (_playingId == r.id) await _stopPlayback();
                ref.read(libraryProvider.notifier).mutate((lib) {
                  lib.recordings.removeWhere((x) => x.id == r.id);
                });
                File(r.path).delete().ignore();
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lib = ref.watch(libraryProvider);
    if (lib == null) return const Center(child: CircularProgressIndicator());
    final filtered = _query.isEmpty
        ? lib.recordings
        : lib.recordings.where((r) => _matches(r, _query)).toList();
    Recording? loaded;
    for (final r in lib.recordings) {
      if (r.id == _playingId) loaded = r;
    }
    return Scaffold(
      appBar: AppBar(title: const Text('授業の録音')),
      body: Column(
        children: [
          _recordCard(context),
          if (loaded != null) _playerBar(context, loaded),
          if (lib.recordings.isNotEmpty) _searchField(),
          Expanded(
            child: lib.recordings.isEmpty
                ? const StudyEmptyState(
                    icon: Icons.mic_outlined,
                    title: '録音はまだありません',
                    message: '上のボタンから録音を開始できます',
                  )
                : filtered.isEmpty
                ? Center(
                    child: Text(
                      '「$_query」に一致する録音はありません',
                      style: const TextStyle(color: Colors.grey),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: filtered.length,
                    itemBuilder: (ctx, i) => _recordingTile(filtered[i]),
                  ),
          ),
        ],
      ),
    );
  }
}
