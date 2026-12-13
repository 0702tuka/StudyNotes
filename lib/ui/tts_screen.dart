/// English text-to-speech screen using the OS voice via flutter_tts
/// (supported on Windows / iOS / Android / macOS / Web). When no
/// voice engine is available the screen says so explicitly instead
/// of pretending to speak. Also provides [speakEnglish] for
/// flashcard playback and a listening / dictation exercise.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Shared TTS engine wrapper. All calls fail soft (return false)
/// when the platform has no usable voice.
class EnglishTts {
  EnglishTts._();
  static final EnglishTts instance = EnglishTts._();

  FlutterTts? _tts;
  bool? _available;

  FlutterTts get _engine => _tts ??= FlutterTts();

  /// True when a speech engine answered. Cached after first check.
  Future<bool> get available async {
    if (_available != null) return _available!;
    try {
      final languages = await _engine.getLanguages;
      _available = languages is List && languages.isNotEmpty;
    } on MissingPluginException {
      _available = false;
    } catch (_) {
      _available = false;
    }
    return _available!;
  }

  /// Speak [text] in US (en-US) or UK (en-GB) English.
  /// [rate] 0.0..1.0 (0.5 is a typical normal speed on most
  /// platforms), [volume] 0.0..1.0. Returns false when unavailable.
  Future<bool> speak(
    String text, {
    bool us = true,
    double rate = 0.45,
    double volume = 1.0,
  }) async {
    if (text.trim().isEmpty) return false;
    if (!await available) return false;
    try {
      await _engine.setLanguage(us ? 'en-US' : 'en-GB');
      await _engine.setSpeechRate(rate.clamp(0.05, 1.0));
      await _engine.setVolume(volume.clamp(0.0, 1.0));
      await _engine.setPitch(1.0);
      await _engine.awaitSpeakCompletion(true);
      final result = await _engine.speak(text);
      return result == 1 || result == true;
    } on MissingPluginException {
      _available = false;
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<void> stop() async {
    try {
      await _engine.stop();
    } catch (_) {
      // No engine to stop; nothing to do.
    }
  }
}

/// Public entry point for flashcard / other screens:
/// `await speakEnglish(card.front)` — returns false when the device
/// has no usable English voice so callers can show a fallback.
Future<bool> speakEnglish(
  String text, {
  bool us = true,
  double rate = 0.45,
  double volume = 1.0,
}) => EnglishTts.instance.speak(text, us: us, rate: rate, volume: volume);

/// Built-in word list for continuous playback and dictation
/// (common school vocabulary, meanings written for this app).
const List<(String, String)> ttsWordList = [
  ('apple', 'りんご'),
  ('book', '本'),
  ('school', '学校'),
  ('friend', '友達'),
  ('teacher', '先生'),
  ('water', '水'),
  ('music', '音楽'),
  ('happy', '幸せな'),
  ('morning', '朝'),
  ('evening', '夕方'),
  ('library', '図書館'),
  ('question', '質問'),
  ('answer', '答え'),
  ('language', '言語'),
  ('science', '科学'),
  ('history', '歴史'),
  ('future', '未来'),
  ('important', '重要な'),
  ('beautiful', '美しい'),
  ('difficult', '難しい'),
  ('easy', '簡単な'),
  ('because', 'なぜなら'),
  ('together', '一緒に'),
  ('remember', '覚えている'),
  ('practice', '練習する'),
  ('dictionary', '辞書'),
  ('notebook', 'ノート'),
  ('homework', '宿題'),
  ('weather', '天気'),
  ('season', '季節'),
  ('spring', '春'),
  ('summer', '夏'),
  ('autumn', '秋'),
  ('winter', '冬'),
  ('travel', '旅行する'),
  ('picture', '絵・写真'),
  ('story', '物語'),
  ('letter', '手紙・文字'),
  ('number', '数・番号'),
  ('people', '人々'),
];

class TtsScreen extends StatefulWidget {
  const TtsScreen({super.key});

  @override
  State<TtsScreen> createState() => _TtsScreenState();
}

class _TtsScreenState extends State<TtsScreen> {
  final _input = TextEditingController(text: 'Hello, how are you today?');
  final _dictationInput = TextEditingController();
  bool _us = true;
  double _rate = 0.45;
  double _volume = 1.0;
  int _repeat = 1;
  bool? _available;
  bool _playingList = false;
  bool _stopRequested = false;
  int _listIndex = -1;

  // Dictation state.
  (String, String)? _dictationWord;
  String? _dictationResult;
  int _dictationScore = 0;
  int _dictationTotal = 0;
  final _rng = math.Random();

  @override
  void initState() {
    super.initState();
    EnglishTts.instance.available.then((v) {
      if (mounted) setState(() => _available = v);
    });
  }

  @override
  void dispose() {
    _stopRequested = true;
    EnglishTts.instance.stop();
    _input.dispose();
    _dictationInput.dispose();
    super.dispose();
  }

  Future<void> _speakInput() async {
    for (var i = 0; i < _repeat; i++) {
      final ok = await speakEnglish(
        _input.text,
        us: _us,
        rate: _rate,
        volume: _volume,
      );
      if (!ok) {
        _showUnavailable();
        return;
      }
    }
  }

  void _showUnavailable() {
    if (!mounted) return;
    setState(() => _available = false);
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('この端末では音声合成を利用できませんでした')));
  }

  Future<void> _playWordList() async {
    if (_playingList) {
      _stopRequested = true;
      await EnglishTts.instance.stop();
      return;
    }
    setState(() {
      _playingList = true;
      _stopRequested = false;
    });
    for (var i = 0; i < ttsWordList.length; i++) {
      if (_stopRequested || !mounted) break;
      setState(() => _listIndex = i);
      for (var r = 0; r < _repeat; r++) {
        if (_stopRequested) break;
        final ok = await speakEnglish(
          ttsWordList[i].$1,
          us: _us,
          rate: _rate,
          volume: _volume,
        );
        if (!ok) {
          _showUnavailable();
          _stopRequested = true;
          break;
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 350));
    }
    if (mounted) {
      setState(() {
        _playingList = false;
        _listIndex = -1;
      });
    }
  }

  Future<void> _newDictation() async {
    final word = ttsWordList[_rng.nextInt(ttsWordList.length)];
    setState(() {
      _dictationWord = word;
      _dictationResult = null;
      _dictationInput.clear();
    });
    final ok = await speakEnglish(
      word.$1,
      us: _us,
      rate: _rate,
      volume: _volume,
    );
    if (!ok) _showUnavailable();
  }

  Future<void> _replayDictation() async {
    final word = _dictationWord;
    if (word == null) return;
    final ok = await speakEnglish(
      word.$1,
      us: _us,
      rate: _rate,
      volume: _volume,
    );
    if (!ok) _showUnavailable();
  }

  void _gradeDictation() {
    final word = _dictationWord;
    if (word == null || _dictationResult != null) return;
    final correct =
        _dictationInput.text.trim().toLowerCase() == word.$1.toLowerCase();
    setState(() {
      _dictationTotal++;
      if (correct) _dictationScore++;
      _dictationResult = correct
          ? '正解！ ${word.$1}（${word.$2}）'
          : '不正解。正解は ${word.$1}（${word.$2}）';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('英単語・英文の読み上げ')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_available == false)
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'この端末では音声合成（TTS）を利用できません。\n'
                  'Windowsでは「設定 > 時刻と言語 > 音声認識」で英語の音声が'
                  '入っているか確認してください。読み上げ以外の練習'
                  '（単語リストの確認）はそのまま使えます。',
                ),
              ),
            ),
          if (_available == null) const LinearProgressIndicator(),
          const SizedBox(height: 8),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: true, label: Text('アメリカ英語')),
              ButtonSegment(value: false, label: Text('イギリス英語')),
            ],
            selected: {_us},
            onSelectionChanged: (s) => setState(() => _us = s.first),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _input,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: '読み上げる単語・英文',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const SizedBox(width: 72, child: Text('速度')),
              Expanded(
                child: Slider(
                  value: _rate,
                  min: 0.1,
                  max: 1.0,
                  divisions: 18,
                  label: _rate.toStringAsFixed(2),
                  onChanged: (v) => setState(() => _rate = v),
                ),
              ),
              Text(_rate.toStringAsFixed(2)),
            ],
          ),
          Row(
            children: [
              const SizedBox(width: 72, child: Text('音量')),
              Expanded(
                child: Slider(
                  value: _volume,
                  min: 0,
                  max: 1,
                  divisions: 10,
                  label: _volume.toStringAsFixed(1),
                  onChanged: (v) => setState(() => _volume = v),
                ),
              ),
              Text(_volume.toStringAsFixed(1)),
            ],
          ),
          Row(
            children: [
              const SizedBox(width: 72, child: Text('繰り返し')),
              for (var n = 1; n <= 3; n++)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text('$n回'),
                    selected: _repeat == n,
                    onSelected: (_) => setState(() => _repeat = n),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _available == false ? null : _speakInput,
                  icon: const Icon(Icons.volume_up),
                  label: const Text('読み上げる'),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => EnglishTts.instance.stop(),
                icon: const Icon(Icons.stop),
                label: const Text('停止'),
              ),
            ],
          ),
          const Divider(height: 36),
          Text(
            '単語リスト連続再生（${ttsWordList.length}語）',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _available == false ? null : _playWordList,
            icon: Icon(_playingList ? Icons.stop : Icons.playlist_play),
            label: Text(_playingList ? '連続再生を止める' : '単語リストを連続再生'),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var i = 0; i < ttsWordList.length; i++)
                ActionChip(
                  label: Text(
                    '${ttsWordList[i].$1}（${ttsWordList[i].$2}）',
                    style: TextStyle(
                      fontWeight: i == _listIndex
                          ? FontWeight.bold
                          : FontWeight.normal,
                    ),
                  ),
                  backgroundColor: i == _listIndex
                      ? Theme.of(context).colorScheme.primaryContainer
                      : null,
                  onPressed: _available == false
                      ? null
                      : () => speakEnglish(
                          ttsWordList[i].$1,
                          us: _us,
                          rate: _rate,
                          volume: _volume,
                        ),
                ),
            ],
          ),
          const Divider(height: 36),
          Text(
            'リスニング・ディクテーション練習',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const Text('読み上げられた英単語を聞いて、スペルを入力してください。'),
          if (_dictationTotal > 0)
            Text('成績: $_dictationScore / $_dictationTotal 問正解'),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _available == false ? null : _newDictation,
                  icon: const Icon(Icons.hearing),
                  label: const Text('問題を読み上げる'),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _dictationWord == null || _available == false
                    ? null
                    : _replayDictation,
                icon: const Icon(Icons.replay),
                label: const Text('もう一度聞く'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _dictationInput,
            enabled: _dictationWord != null && _dictationResult == null,
            decoration: const InputDecoration(
              labelText: '聞こえた英単語を入力',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _gradeDictation(),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _dictationWord == null || _dictationResult != null
                ? null
                : _gradeDictation,
            child: const Text('採点する'),
          ),
          if (_dictationResult != null) ...[
            const SizedBox(height: 12),
            Text(
              _dictationResult!,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: _dictationResult!.startsWith('正解')
                    ? Colors.green
                    : Colors.red,
              ),
            ),
          ],
          if (kDebugMode) ...[
            const SizedBox(height: 24),
            const Text(
              '（開発用メモ: flutter_tts は Windows 対応。実機の音声は未検証）',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ],
      ),
    );
  }
}
