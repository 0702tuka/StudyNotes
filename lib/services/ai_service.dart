import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/models.dart';

/// AI study support via an OpenAI-compatible chat API using the user's own
/// API key. The key is stored only in local settings, never bundled.
/// Callers must get explicit consent before sending note content.
class AiService {
  static Future<String> ask(AppSettings s, String prompt) async {
    if (!s.aiEnabled) throw StateError('AI機能が無効です（設定で有効化してください）');
    if (s.aiApiKey.trim().isEmpty) {
      throw StateError('APIキーが未設定です（設定 → AI学習支援）');
    }
    final base = s.aiBaseUrl.trim().replaceAll(RegExp(r'/$'), '');
    final res = await http
        .post(
          Uri.parse('$base/chat/completions'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer ${s.aiApiKey.trim()}',
          },
          body: jsonEncode({
            'model': s.aiModel.trim().isEmpty
                ? 'gpt-4o-mini'
                : s.aiModel.trim(),
            'messages': [
              {
                'role': 'system',
                'content': 'あなたは中高生の学習を支援する先生です。分かりやすく、正確に答えてください。分からないことは分からないと言ってください。',
              },
              {'role': 'user', 'content': prompt},
            ],
          }),
        )
        .timeout(const Duration(seconds: 60));
    if (res.statusCode != 200) {
      throw StateError('AI APIエラー (${res.statusCode})。キー・モデル名・残高を確認してください');
    }
    final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    final choices = j['choices'] as List?;
    if (choices == null || choices.isEmpty) throw StateError('AIの応答が空でした');
    final msg = (choices.first as Map)['message'] as Map?;
    return (msg?['content'] as String? ?? '').trim();
  }

  /// Vision request: send an image plus prompt (OpenAI-compatible format).
  static Future<String> askImage(
    AppSettings s,
    File image,
    String prompt,
  ) async {
    if (!s.aiEnabled) throw StateError('AI機能が無効です（設定で有効化してください）');
    if (s.aiApiKey.trim().isEmpty) {
      throw StateError('APIキーが未設定です（設定 → AI学習支援）');
    }
    final ext = image.path.split('.').last.toLowerCase();
    final mime = ext == 'png' ? 'image/png' : 'image/jpeg';
    final b64 = base64Encode(await image.readAsBytes());
    final base = s.aiBaseUrl.trim().replaceAll(RegExp(r'/$'), '');
    final res = await http
        .post(
          Uri.parse('$base/chat/completions'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer ${s.aiApiKey.trim()}',
          },
          body: jsonEncode({
            'model': s.aiModel.trim().isEmpty
                ? 'gpt-4o-mini'
                : s.aiModel.trim(),
            'messages': [
              {
                'role': 'user',
                'content': [
                  {'type': 'text', 'text': prompt},
                  {
                    'type': 'image_url',
                    'image_url': {'url': 'data:$mime;base64,$b64'},
                  },
                ],
              },
            ],
          }),
        )
        .timeout(const Duration(seconds: 120));
    if (res.statusCode != 200) {
      throw StateError('AI APIエラー (${res.statusCode})。画像対応モデルか、キー・残高を確認してください');
    }
    final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    final choices = j['choices'] as List?;
    if (choices == null || choices.isEmpty) throw StateError('AIの応答が空でした');
    final msg = (choices.first as Map)['message'] as Map?;
    return (msg?['content'] as String? ?? '').trim();
  }

  /// Speech-to-text via an OpenAI-compatible /audio/transcriptions
  /// endpoint (multipart upload). Callers must get explicit consent first.
  static Future<String> transcribe(AppSettings s, File audio) async {
    if (!s.aiEnabled) throw StateError('AI機能が無効です（設定で有効化してください）');
    if (s.aiApiKey.trim().isEmpty) {
      throw StateError('APIキーが未設定です（設定 → AI学習支援）');
    }
    if (!await audio.exists()) throw StateError('録音ファイルが見つかりません');
    final base = s.aiBaseUrl.trim().replaceAll(RegExp(r'/$'), '');
    final req = http.MultipartRequest(
      'POST',
      Uri.parse('$base/audio/transcriptions'),
    );
    req.headers['Authorization'] = 'Bearer ${s.aiApiKey.trim()}';
    req.fields['model'] = s.aiTranscribeModel.trim().isEmpty
        ? 'whisper-1'
        : s.aiTranscribeModel.trim();
    req.fields['language'] = 'ja';
    req.files.add(await http.MultipartFile.fromPath('file', audio.path));
    final streamed = await req.send().timeout(const Duration(seconds: 180));
    final res = await http.Response.fromStream(streamed);
    if (res.statusCode != 200) {
      throw StateError('文字起こしAPIエラー (${res.statusCode})。キー・モデル名・残高を確認してください');
    }
    final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    final text = (j['text'] as String? ?? '').trim();
    if (text.isEmpty) throw StateError('文字起こし結果が空でした');
    return text;
  }

  /// Parse CSV-ish text (from AI) into [front, back] rows.
  static List<List<String>> parseRows(String text) {
    final rows = <List<String>>[];
    for (var line in const LineSplitter().convert(text)) {
      line = line.trim();
      if (line.isEmpty || line.startsWith('```')) continue;
      final sep = line.contains('\t') ? '\t' : ',';
      final parts = line.split(sep);
      if (parts.length < 2) continue;
      final front = parts[0].trim().replaceAll('"', '');
      final back = parts.sublist(1).join(sep).trim().replaceAll('"', '');
      if (front.isEmpty || front == 'front' || front == '表面') continue;
      rows.add([front, back]);
    }
    return rows;
  }

  static String rowsToCsv(List<List<String>> rows) {
    String esc(String v) => '"${v.replaceAll('"', '""')}"';
    return rows.map((r) => '${esc(r[0])},${esc(r[1])}').join('\n');
  }
}
