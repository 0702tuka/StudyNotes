import 'package:flutter/material.dart';

import '../services/mlkit_service.dart';

/// ML Kit language-model management: download state, download and
/// delete for the handwriting-recognition models (ja / en-US).
/// OCR models ship with the app (Android Japanese via Gradle
/// dependency), so they need no download; that is explained here too.
///
/// On Windows / desktop this screen explains the limitation and the
/// alternatives instead of touching the plugin.
class MlKitModelsScreen extends StatefulWidget {
  const MlKitModelsScreen({super.key});
  @override
  State<MlKitModelsScreen> createState() => _MlKitModelsScreenState();
}

class _MlKitModelsScreenState extends State<MlKitModelsScreen> {
  final Map<String, bool?> _downloaded = {};
  final Set<String> _busy = {};
  bool _wifiOnly = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (MlKit.isSupported) _refresh();
  }

  Future<void> _refresh() async {
    for (final (tag, _) in InkLanguage.models) {
      try {
        final ok = await MlKit.isInkModelDownloaded(tag);
        if (mounted) setState(() => _downloaded[tag] = ok);
      } catch (e) {
        if (mounted) setState(() => _error = '状態を確認できませんでした: $e');
      }
    }
  }

  Future<void> _toggle(String tag, bool download) async {
    setState(() {
      _busy.add(tag);
      _error = null;
    });
    try {
      final ok = download
          ? await MlKit.downloadInkModel(tag, wifiOnly: _wifiOnly)
          : await MlKit.deleteInkModel(tag);
      if (!ok && mounted) {
        setState(() => _error = download ? 'ダウンロードに失敗しました' : '削除に失敗しました');
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _error =
              '失敗しました: $e\n通信環境を確認して、もう一度試してください。'
              '${_wifiOnly ? '（Wi-Fi接続時のみダウンロードする設定になっています）' : ''}',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy.remove(tag));
        await _refresh();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('文字認識モデル')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            '手書き文字認識は端末内のML Kit（無料・オフライン）で行います。'
            '言語ごとにモデルを一度だけダウンロードしてください。'
            '認識した文字や画像が外部に送信されることはありません。',
          ),
          const SizedBox(height: 16),
          if (!MlKit.isSupported) ...[
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: const ListTile(
                leading: Icon(Icons.desktop_windows_outlined),
                title: Text('この端末では使えません'),
                subtitle: Text(
                  '手書き認識・OCRはAndroid / iPhone / iPadのみ対応です。\n'
                  'この端末では代わりに、テキスト入力・スペルチェック・'
                  'ローマ字変換・美文字補正（筆跡の整形）・テキスト貼り付けからの'
                  '暗記カード作成・PDFのテキスト抽出が使えます。',
                ),
              ),
            ),
          ] else ...[
            SwitchListTile(
              title: const Text('Wi-Fi接続時のみダウンロード'),
              subtitle: const Text('Androidのみ有効。オフならモバイル通信でも取得します'),
              value: _wifiOnly,
              onChanged: (v) => setState(() => _wifiOnly = v),
            ),
            for (final (tag, label) in InkLanguage.models)
              Card(
                child: ListTile(
                  leading: Icon(
                    _downloaded[tag] == true
                        ? Icons.check_circle_outline
                        : Icons.download_outlined,
                  ),
                  title: Text(label),
                  subtitle: Text(
                    _busy.contains(tag)
                        ? '処理中…'
                        : switch (_downloaded[tag]) {
                            true => 'ダウンロード済み（オフラインで認識できます）',
                            false => '未取得（認識前にダウンロードが必要です）',
                            null => '確認中…',
                          },
                  ),
                  trailing: _busy.contains(tag)
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : _downloaded[tag] == true
                      ? OutlinedButton(
                          onPressed: () => _toggle(tag, false),
                          child: const Text('削除'),
                        )
                      : FilledButton(
                          onPressed: () => _toggle(tag, true),
                          child: const Text('ダウンロード'),
                        ),
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            const SizedBox(height: 16),
            const Text(
              '写真・プリントのOCR（文字読み取り）はモデル不要で使えます。',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            Text(
              MlKit.ocrJapaneseSupported
                  ? 'この端末では日本語・英語のOCRに対応しています。'
                  : 'この端末（iOS）では現在のプラグイン仕様で英語（ラテン文字）のOCRのみ対応し、'
                        '日本語OCRは使えません。日本語プリントはAndroid端末で読み取るか、'
                        'テキスト貼り付け・PDFテキスト抽出をご利用ください。',
            ),
          ],
        ],
      ),
    );
  }
}
