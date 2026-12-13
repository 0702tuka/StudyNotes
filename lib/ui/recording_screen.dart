import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:record/record.dart';

import '../models/models.dart';
import '../services/ai_service.dart';
import '../services/library_provider.dart';

/// Class recording. Recording only starts on explicit user action and the
/// recording state is always visible (school rules / permission premise).
class RecordingScreen extends ConsumerStatefulWidget {
  const RecordingScreen({super.key});
  @override
  ConsumerState<RecordingScreen> createState() => _RecordingScreenState();
}

class _RecordingScreenState extends ConsumerState<RecordingScreen> {
  final _recorder = AudioRecorder();
  final _player = AudioPlayer();
  bool _recording = false;
  int _elapsed = 0;
  Timer? _timer;
  String? _playingId;
  String? _transcribingId;
  DateTime? _startedAt;

  @override
  void dispose() {
    _timer?.cancel();
    _recorder.dispose();
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggleRecord() async {
    if (_recording) {
      final path = await _recorder.stop();
      _timer?.cancel();
      setState(() => _recording = false);
      if (path != null) {
        final now = _startedAt ?? DateTime.now();
        ref.read(libraryProvider.notifier).mutate((lib) {
          lib.recordings.insert(
            0,
            Recording(
              title:
                  '録音 ${now.month}/${now.day} ${now.hour}:${now.minute.toString().padLeft(2, '0')}',
              path: path,
              createdAt: now,
              seconds: _elapsed,
            ),
          );
        });
      }
      return;
    }
    if (!await _recorder.hasPermission()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('マイクの許可が必要です。端末の設定で許可してください')),
        );
      }
      return;
    }
    final storage = ref.read(storageProvider);
    final root = await storage.root();
    final dir = Directory('${root.path}/recordings');
    await dir.create(recursive: true);
    final path = '${dir.path}/rec_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(const RecordConfig(), path: path);
    _startedAt = DateTime.now();
    setState(() {
      _recording = true;
      _elapsed = 0;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _elapsed++);
    });
  }

  Future<void> _togglePlay(Recording r) async {
    if (_playingId == r.id) {
      await _player.stop();
      setState(() => _playingId = null);
      return;
    }
    await _player.play(DeviceFileSource(r.path));
    setState(() => _playingId = r.id);
    _player.onPlayerComplete.first.then((_) {
      if (mounted) setState(() => _playingId = null);
    });
  }

  Future<void> _transcribe(Recording r) async {
    final settings = ref.read(libraryProvider)?.settings ?? AppSettings();
    final consent = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('録音をAIに送信しますか？'),
        content: Text(
          '「${r.title}」の音声を設定したAIサービスへ送信して文字起こしします。'
          '結果は間違うことがあります。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('送信する'),
          ),
        ],
      ),
    );
    if (consent != true || !mounted) return;
    setState(() => _transcribingId = r.id);
    try {
      final text = await AiService.transcribe(settings, File(r.path));
      ref.read(libraryProvider.notifier).mutate((_) {
        r.transcript = text;
      });
      if (mounted) _showTranscript(r);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e'.replaceAll('Bad state: ', ''))),
        );
      }
    } finally {
      if (mounted) setState(() => _transcribingId = null);
    }
  }

  void _showTranscript(Recording r) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${r.title} の文字起こし'),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(child: SelectableText(r.transcript)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('閉じる'),
          ),
          FilledButton(
            onPressed: () {
              ref.read(libraryProvider.notifier).mutate((lib) {
                final page = NotePage(paper: PaperTemplate.lined);
                page.texts.add(
                  TextItem(
                    x: 48,
                    y: 48,
                    text: r.transcript,
                    size: 18,
                    colorValue: 0xFF1A1A2E,
                  ),
                );
                lib.notes.insert(
                  0,
                  Note(title: '${r.title} 文字起こし', pages: [page]),
                );
              });
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('ノートとして保存しました')));
            },
            child: const Text('ノートとして保存'),
          ),
        ],
      ),
    );
  }

  String _fmt(int sec) =>
      '${sec ~/ 60}:${(sec % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final lib = ref.watch(libraryProvider);
    if (lib == null) return const Center(child: CircularProgressIndicator());
    return Scaffold(
      appBar: AppBar(title: const Text('授業の録音')),
      body: Column(
        children: [
          Container(
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: _recording
                  ? Colors.red.withValues(alpha: 0.12)
                  : Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (_recording) ...[
                      const Icon(Icons.fiber_manual_record, color: Colors.red),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      _recording ? '録音中 ${_fmt(_elapsed)}' : '録音していません',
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
                FilledButton.icon(
                  onPressed: _toggleRecord,
                  style: FilledButton.styleFrom(
                    backgroundColor: _recording ? Colors.red : null,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 14,
                    ),
                  ),
                  icon: Icon(_recording ? Icons.stop : Icons.mic),
                  label: Text(_recording ? '停止して保存' : '録音を開始'),
                ),
              ],
            ),
          ),
          Expanded(
            child: lib.recordings.isEmpty
                ? const Center(
                    child: Text(
                      '録音はまだありません',
                      style: TextStyle(color: Colors.grey),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: lib.recordings.length,
                    itemBuilder: (ctx, i) {
                      final r = lib.recordings[i];
                      return Card(
                        child: ListTile(
                          leading: IconButton(
                            icon: Icon(
                              _playingId == r.id
                                  ? Icons.stop_circle
                                  : Icons.play_circle,
                              size: 34,
                            ),
                            onPressed: () => _togglePlay(r),
                          ),
                          title: Text(r.title),
                          subtitle: Text(
                            '${r.createdAt.month}/${r.createdAt.day} ・ ${_fmt(r.seconds)}'
                            '${r.transcript.isNotEmpty ? ' ・ 文字起こし済み' : ''}',
                          ),
                          onTap: r.transcript.isEmpty
                              ? null
                              : () => _showTranscript(r),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: '文字起こし',
                                icon: _transcribingId == r.id
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Icons.transcribe_outlined),
                                onPressed: _transcribingId == null
                                    ? () => _transcribe(r)
                                    : null,
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () {
                                  ref.read(libraryProvider.notifier).mutate((
                                    lib,
                                  ) {
                                    lib.recordings.removeWhere(
                                      (x) => x.id == r.id,
                                    );
                                  });
                                  File(r.path).delete().ignore();
                                },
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
