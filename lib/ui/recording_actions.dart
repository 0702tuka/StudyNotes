import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:record/record.dart';

import '../models/models.dart';
import '../services/ai_service.dart';
import '../services/library_provider.dart';

/// Shared recording start/save helpers used by both the recording tab
/// and the note editor, so editor recordings land in the same list.

/// Check mic permission and start recording to a new file.
/// Returns the file path, or null (with a snackbar) if not permitted.
/// Recording only ever starts from an explicit user action.
Future<String?> beginRecording(
  BuildContext context,
  WidgetRef ref,
  AudioRecorder recorder,
) async {
  if (!await recorder.hasPermission()) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('マイクの許可が必要です。端末の設定で許可してください')),
      );
    }
    return null;
  }
  final root = await ref.read(storageProvider).root();
  final dir = Directory('${root.path}/recordings');
  await dir.create(recursive: true);
  final path = '${dir.path}/rec_${DateTime.now().millisecondsSinceEpoch}.m4a';
  await recorder.start(const RecordConfig(), path: path);
  return path;
}

/// Insert a finished recording at the top of the library list.
Recording saveRecording(
  WidgetRef ref, {
  required String title,
  required String path,
  required DateTime startedAt,
  required int seconds,
}) {
  final rec = Recording(
    title: title,
    path: path,
    createdAt: startedAt,
    seconds: seconds,
  );
  ref.read(libraryProvider.notifier).mutate((lib) {
    lib.recordings.insert(0, rec);
  });
  return rec;
}

String fmtClock(DateTime t) =>
    '${t.month}/${t.day} ${t.hour}:${t.minute.toString().padLeft(2, '0')}';

Future<void> _aiUnavailable(BuildContext context) => showDialog<void>(
  context: context,
  builder: (ctx) => AlertDialog(
    title: const Text('AIが使えません'),
    content: const Text(
      'AI機能が無効か、APIキーが未設定です。\n'
      '設定 → AI学習支援 で有効化して、自分のAPIキーを入力してください。',
    ),
    actions: [
      FilledButton(
        onPressed: () => Navigator.pop(ctx),
        child: const Text('わかった'),
      ),
    ],
  ),
);

/// Transcribe [r] (or reuse its transcript) and format it as 議事録
/// (meeting minutes) with the AI, then save and show it.
/// Consent is always asked before anything is sent.
Future<void> makeMinutes(
  BuildContext context,
  WidgetRef ref,
  Recording r,
) async {
  final settings = ref.read(libraryProvider)?.settings ?? AppSettings();
  if (!settings.aiEnabled || settings.aiApiKey.trim().isEmpty) {
    await _aiUnavailable(context);
    return;
  }
  var reuseTranscript = false;
  if (r.transcript.trim().isNotEmpty) {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('議事録にする'),
        content: const Text(
          'この録音は文字起こし済みです。文字起こしを再利用して議事録に整形しますか？'
          'それとも音声から文字起こしをやり直しますか？',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('キャンセル'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'redo'),
            child: const Text('音声からやり直す'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'reuse'),
            child: const Text('再利用して整形'),
          ),
        ],
      ),
    );
    if (choice == null || !context.mounted) return;
    reuseTranscript = choice == 'reuse';
  }
  final consent = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('AIに送信しますか？'),
      content: Text(
        reuseTranscript
            ? '「${r.title}」の文字起こし（${r.transcript.length}文字）を設定したAIサービスへ送信して、'
                  '議事録形式に整形します。結果は間違うことがあるので、保存後に確認してください。'
            : '「${r.title}」の音声を設定したAIサービスへ送信して文字起こしし、'
                  '議事録形式に整形します。結果は間違うことがあるので、保存後に確認してください。',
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
  if (consent != true || !context.mounted) return;
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const AlertDialog(
      content: Row(
        children: [
          CircularProgressIndicator(),
          SizedBox(width: 16),
          Text('議事録を作成中...'),
        ],
      ),
    ),
  );
  try {
    var transcript = r.transcript;
    if (!reuseTranscript) {
      transcript = await AiService.transcribe(settings, File(r.path));
      ref.read(libraryProvider.notifier).mutate((_) {
        r.transcript = transcript;
      });
    }
    if (transcript.trim().isEmpty) {
      throw StateError('文字起こしの結果が空でした。音声を確認してください');
    }
    final minutes = await AiService.ask(
      settings,
      '次の文字起こしを議事録形式に整形してください。文字起こしに無い内容は'
      '推測で補わず、不明な欄は「（未記入）」としてください。議事録本文だけを'
      '出力し、前置きやコードブロックは付けないでください。\n\n'
      '形式:\n'
      '# 議事録「${r.title}」\n'
      '- 日時: ${r.createdAt.year}年${r.createdAt.month}月${r.createdAt.day}日 '
      '${r.createdAt.hour}:${r.createdAt.minute.toString().padLeft(2, '0')}\n'
      '- 参加者: （未記入）\n\n'
      '## 要点\n（話し合われた内容を箇条書きで）\n\n'
      '## 決定事項\n（決まったことを箇条書きで。無ければ「なし」）\n\n'
      '## やること\n（「- 内容（担当: ○○ / 期限: ○○）」の形で。'
      '担当・期限が不明なら（未記入）。無ければ「なし」）\n\n'
      '## メモ\n（その他の補足）\n\n'
      '\n$transcript',
    );
    if (minutes.trim().isEmpty) throw StateError('AIの応答が空でした');
    ref.read(libraryProvider.notifier).mutate((_) {
      r.minutes = minutes.trim();
    });
    if (!context.mounted) return;
    Navigator.pop(context);
    await showMinutes(context, ref, r);
  } catch (e) {
    if (!context.mounted) return;
    Navigator.pop(context);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('$e'.replaceAll('Bad state: ', ''))));
  }
}

/// Show saved minutes with edit / copy / save-as-note / regenerate.
Future<void> showMinutes(
  BuildContext context,
  WidgetRef ref,
  Recording r,
) async {
  final controller = TextEditingController(text: r.minutes);
  var editing = false;
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        title: Text('${r.title} の議事録'),
        content: SizedBox(
          width: 560,
          child: editing
              ? TextField(
                  controller: controller,
                  maxLines: 16,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                  ),
                )
              : SingleChildScrollView(child: SelectableText(r.minutes)),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: r.minutes));
              if (ctx.mounted) {
                ScaffoldMessenger.of(ctx)
                    .showSnackBar(const SnackBar(content: Text('コピーしました')));
              }
            },
            child: const Text('コピー'),
          ),
          TextButton(
            onPressed: () {
              if (editing) {
                ref.read(libraryProvider.notifier).mutate((_) {
                  r.minutes = controller.text;
                });
              }
              setLocal(() => editing = !editing);
            },
            child: Text(editing ? '保存' : '編集'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              makeMinutes(context, ref, r);
            },
            child: const Text('再生成'),
          ),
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
                    text: r.minutes,
                    size: 18,
                    colorValue: 0xFF1A1A2E,
                  ),
                );
                lib.notes.insert(
                  0,
                  Note(title: '${r.title} 議事録', pages: [page]),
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
    ),
  );
  controller.dispose();
}
