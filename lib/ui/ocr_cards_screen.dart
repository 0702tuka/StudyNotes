import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../models/models.dart';
import '../services/library_provider.dart';
import '../services/mlkit_service.dart';
import '../services/ocr_card_parser.dart';
import '../services/pdf_service.dart';
import 'image_warp_screen.dart';

/// OCR -> flashcard creation. Sources: photo/gallery OCR (ML Kit,
/// Android/iOS), PDF embedded-text extraction, or pasted text (the
/// Windows fallback — same parser). Candidates are always previewed
/// and editable before registration; nothing is invented.
class OcrCardsScreen extends ConsumerStatefulWidget {
  const OcrCardsScreen({super.key, this.initialSubject, this.initialDeck});
  final String? initialSubject;
  final String? initialDeck;
  @override
  ConsumerState<OcrCardsScreen> createState() => _OcrCardsScreenState();
}

class _EditableCandidate {
  _EditableCandidate(this.front, this.back, {this.duplicateOfExisting = false})
    : include = !duplicateOfExisting;
  String front;
  String back;
  bool include;
  bool duplicateOfExisting;
}

const _modeLabels = <OcrCardMode, (String, String)>{
  OcrCardMode.englishWord: ('英単語', 'apple りんご / apple - りんご'),
  OcrCardMode.termDefinition: ('用語', '光合成：植物が光を使って養分を作る働き'),
  OcrCardMode.qa: ('一問一答', '問 … 答 … / 番号付き問題と次の行の答え'),
  OcrCardMode.kanjiReading: ('漢字', '漢字（かんじ） / 漢字 かんじ'),
  OcrCardMode.columns: ('指定列', '区切り文字で分けた表の列を指定'),
  OcrCardMode.redText: ('赤文字', '赤い部分が答え（赤シート式）。写真OCRの色判定を使用'),
};

class _OcrCardsScreenState extends ConsumerState<OcrCardsScreen> {
  OcrCardMode _mode = OcrCardMode.englishWord;
  final _pasteController = TextEditingController();
  late final _subjectController = TextEditingController(
    text: widget.initialSubject ?? '',
  );
  late final _deckController = TextEditingController(
    text: widget.initialDeck ?? '',
  );
  String _delimiter = '\t';
  int _frontColumn = 0;
  int _backColumn = 1;
  bool _busy = false;
  String? _status;
  List<OcrLine> _lines = [];
  String _sourceLabel = '';
  List<_EditableCandidate> _candidates = [];
  List<SkippedLine> _skipped = [];
  List<CardCandidate> _duplicates = [];

  @override
  void dispose() {
    _pasteController.dispose();
    _subjectController.dispose();
    _deckController.dispose();
    super.dispose();
  }

  void _snack(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _parse() {
    if (_lines.isEmpty) {
      _snack('先に画像・PDF・テキストを取り込んでください');
      return;
    }
    final result = OcrCardParser.parse(
      _lines,
      mode: _mode,
      delimiter: _delimiter,
      frontColumn: _frontColumn,
      backColumn: _backColumn,
    );
    final existing = {
      for (final c in ref.read(libraryProvider.notifier).library.cards)
        '${c.front.trim().toLowerCase()}\u0000${c.back.trim().toLowerCase()}',
    };
    setState(() {
      _candidates = [
        for (final c in result.candidates)
          _EditableCandidate(
            c.front,
            c.back,
            duplicateOfExisting: existing.contains(
              '${c.front.trim().toLowerCase()}\u0000${c.back.trim().toLowerCase()}',
            ),
          ),
      ];
      _skipped = result.skipped;
      _duplicates = result.duplicates;
      _status =
          '候補 ${_candidates.length}件 / 除外 ${_skipped.length}行 / '
          '重複 ${_duplicates.length}件';
    });
  }

  Future<void> _ocrImage(String path, String label) async {
    if (!MlKit.isSupported) {
      _snack(MlKit.unsupportedMessage);
      return;
    }
    setState(() {
      _busy = true;
      _status = 'OCR中…';
    });
    try {
      final lines = await MlKit.ocrImageFile(path);
      setState(() {
        _lines = [for (final l in lines) l.line];
        _sourceLabel = label;
        _status = lines.isEmpty
            ? '文字が読み取れませんでした。明るい場所で正面から撮り直してください。'
                  '${MlKit.isIos ? '（iOSは英語OCRのみ対応です）' : ''}'
            : '${lines.length}行を読み取りました';
      });
      if (lines.isNotEmpty) _parse();
    } catch (e) {
      _snack('OCRに失敗しました: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickImage({required bool camera}) async {
    try {
      String? path;
      if (MlKit.isSupported) {
        final picked = await ImagePicker().pickImage(
          source: camera ? ImageSource.camera : ImageSource.gallery,
        );
        path = picked?.path;
      } else {
        final files = await FilePicker.pickFiles(type: FileType.image);
        path = files.isEmpty ? null : files.first.path;
      }
      if (path == null) return;
      if (!MlKit.isSupported) {
        // Desktop: offer trapezoid correction / save as print image,
        // and explain OCR itself is mobile-only.
        if (!mounted) return;
        final corrected = await Navigator.push<String>(
          context,
          MaterialPageRoute(builder: (_) => ImageWarpScreen(imagePath: path!)),
        );
        _snack(
          corrected == null
              ? MlKit.unsupportedMessage
              : '補正画像を保存しました。OCRはスマホ／タブレットで同じ画像を開いてください。'
                    'この端末ではテキスト貼り付け解析が使えます。',
        );
        return;
      }
      await _ocrImage(path, camera ? '撮影画像' : '選択画像');
    } catch (e) {
      _snack('画像を開けませんでした: $e');
    }
  }

  Future<void> _pickPdf() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );
      final path = files.isEmpty ? null : files.first.path;
      if (path == null) return;
      setState(() {
        _busy = true;
        _status = 'PDFのテキストを抽出中…';
      });
      final lines = await PdfService.extractTextLines(path);
      setState(() {
        _lines = [for (final l in lines) OcrLine(l)];
        _sourceLabel = 'PDF: ${path.split(Platform.pathSeparator).last}';
        _status = lines.isEmpty
            ? 'このPDFには埋め込みテキストがありません（スキャン画像PDF）。'
                  'スマホ／タブレットでページを撮影してOCRするか、テキストを貼り付けてください。'
            : '${lines.length}行を抽出しました';
      });
      if (lines.isNotEmpty) _parse();
    } catch (e) {
      _snack('PDFを開けませんでした: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _usePastedText() {
    final text = _pasteController.text;
    if (text.trim().isEmpty) {
      _snack('テキストを貼り付けてください');
      return;
    }
    setState(() {
      _lines = [
        for (final l in text.split('\n'))
          if (l.trim().isNotEmpty) OcrLine(l.trim()),
      ];
      _sourceLabel = '貼り付けテキスト';
    });
    _parse();
  }

  Future<void> _splitCandidate(int index) async {
    final c = _candidates[index];
    final controller = TextEditingController(text: '、');
    final separator = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('候補を分割'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('裏面を指定の区切りで分け、表面はそのまま複製します。'),
            TextField(
              controller: controller,
              decoration: const InputDecoration(labelText: '区切り文字'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('分割する'),
          ),
        ],
      ),
    );
    if (separator == null || separator.isEmpty) return;
    final parts = c.back
        .split(separator)
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (parts.length < 2) {
      _snack('裏面に「$separator」が見つかりません');
      return;
    }
    setState(() {
      _candidates.replaceRange(index, index + 1, [
        for (final part in parts)
          _EditableCandidate(c.front, part)..include = c.include,
      ]);
    });
  }

  void _register() {
    final subject = _subjectController.text.trim().isEmpty
        ? 'その他'
        : _subjectController.text.trim();
    final deck = _deckController.text.trim().isEmpty
        ? 'デフォルト'
        : _deckController.text.trim();
    final chosen = _candidates
        .where(
          (c) =>
              c.include &&
              c.front.trim().isNotEmpty &&
              c.back.trim().isNotEmpty,
        )
        .toList();
    if (chosen.isEmpty) {
      _snack('登録する候補にチェックを入れてください');
      return;
    }
    ref.read(libraryProvider.notifier).mutate((lib) {
      if (!lib.cardSubjects.contains(subject)) lib.cardSubjects.add(subject);
      if (!lib.cardUnits.any((u) => u.subject == subject && u.name == deck)) {
        lib.cardUnits.add(CardUnit(subject: subject, name: deck));
      }
      lib.cards.addAll([
        for (final c in chosen)
          Flashcard(
            front: c.front.trim(),
            back: c.back.trim(),
            subject: subject,
            deck: deck,
          ),
      ]);
    });
    _snack('${chosen.length}枚を「$subject / $deck」に登録しました');
    Navigator.pop(context, chosen.length);
  }

  @override
  Widget build(BuildContext context) {
    final lib = ref.watch(libraryProvider);
    final subjects = <String>{
      ...?lib?.cardSubjects,
      ...?lib?.cards.map((c) => c.subject),
    }.toList()..sort();
    return Scaffold(
      appBar: AppBar(title: const Text('OCR・テキストから暗記カード')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (!MlKit.isSupported)
            Card(
              color: Theme.of(context).colorScheme.secondaryContainer,
              child: const ListTile(
                leading: Icon(Icons.desktop_windows_outlined),
                title: Text('この端末ではOCRは使えません'),
                subtitle: Text(
                  '画像OCRはAndroid / iPhone / iPadのみ対応です。'
                  'この端末ではPDFテキスト抽出と、下のテキスト貼り付け解析（同じパーサー）が使えます。',
                ),
              ),
            )
          else if (MlKit.isIos)
            const Card(
              child: ListTile(
                leading: Icon(Icons.info_outline),
                title: Text('iOSでは英語OCRのみ対応'),
                subtitle: Text(
                  '現在のプラグイン仕様で日本語OCRは使えません。'
                  '日本語プリントはAndroid端末、PDF抽出、テキスト貼り付けをご利用ください。',
                ),
              ),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: _busy ? null : () => _pickImage(camera: false),
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(MlKit.isSupported ? '画像を選んでOCR' : '画像を選ぶ（台形補正）'),
              ),
              if (MlKit.isSupported)
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _pickImage(camera: true),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('撮影してOCR'),
                ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _pickPdf,
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('PDFテキスト抽出'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _pasteController,
            maxLines: 5,
            decoration: const InputDecoration(
              labelText: 'テキスト貼り付け（1行に1件）',
              hintText: 'apple りんご\nbanana バナナ',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: _busy ? null : _usePastedText,
              icon: const Icon(Icons.content_paste_outlined),
              label: const Text('貼り付けテキストを解析'),
            ),
          ),
          const Divider(height: 32),
          const Text('解析モード', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final mode in OcrCardMode.values)
                ChoiceChip(
                  label: Text(_modeLabels[mode]!.$1),
                  selected: _mode == mode,
                  onSelected: (_) {
                    setState(() => _mode = mode);
                    if (_lines.isNotEmpty) _parse();
                  },
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '例: ${_modeLabels[_mode]!.$2}',
              style: const TextStyle(color: Colors.grey),
            ),
          ),
          if (_mode == OcrCardMode.columns) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('区切り:'),
                for (final (value, label) in const [
                  ('\t', 'タブ'),
                  (',', 'カンマ'),
                  (' ', 'スペース'),
                  (':', 'コロン'),
                  ('|', '縦棒'),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: _delimiter == value,
                    onSelected: (_) {
                      setState(() => _delimiter = value);
                      if (_lines.isNotEmpty) _parse();
                    },
                  ),
              ],
            ),
            Row(
              children: [
                const Text('表面の列'),
                IconButton(
                  icon: const Icon(Icons.remove),
                  onPressed: _frontColumn > 0
                      ? () {
                          setState(() => _frontColumn--);
                          if (_lines.isNotEmpty) _parse();
                        }
                      : null,
                ),
                Text('${_frontColumn + 1}列目'),
                IconButton(
                  icon: const Icon(Icons.add),
                  onPressed: () {
                    setState(() => _frontColumn++);
                    if (_lines.isNotEmpty) _parse();
                  },
                ),
                const SizedBox(width: 16),
                const Text('裏面の列'),
                IconButton(
                  icon: const Icon(Icons.remove),
                  onPressed: _backColumn > 0
                      ? () {
                          setState(() => _backColumn--);
                          if (_lines.isNotEmpty) _parse();
                        }
                      : null,
                ),
                Text('${_backColumn + 1}列目'),
                IconButton(
                  icon: const Icon(Icons.add),
                  onPressed: () {
                    setState(() => _backColumn++);
                    if (_lines.isNotEmpty) _parse();
                  },
                ),
              ],
            ),
          ],
          if (_status != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                '${_sourceLabel.isEmpty ? '' : '$_sourceLabel: '}$_status',
              ),
            ),
          if (_busy) const LinearProgressIndicator(),
          if (_candidates.isNotEmpty) ...[
            const Divider(height: 32),
            Row(
              children: [
                Text(
                  'プレビュー（${_candidates.where((c) => c.include).length}'
                  ' / ${_candidates.length}件を登録）',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => setState(() {
                    for (final c in _candidates) {
                      c.include = true;
                    }
                  }),
                  child: const Text('全て選択'),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    for (final c in _candidates) {
                      c.include = false;
                    }
                  }),
                  child: const Text('全て外す'),
                ),
              ],
            ),
            for (var i = 0; i < _candidates.length; i++) _candidateTile(i),
          ],
          if (_duplicates.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              '重複のため除外（${_duplicates.length}件）',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            for (final d in _duplicates)
              ListTile(
                dense: true,
                leading: const Icon(Icons.copy_outlined),
                title: Text('${d.front} → ${d.back}'),
              ),
          ],
          if (_skipped.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              '解析できなかった行（${_skipped.length}行）',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            for (final s in _skipped.take(20))
              ListTile(
                dense: true,
                leading: const Icon(Icons.warning_amber_outlined),
                title: Text(
                  s.text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(s.reason),
              ),
          ],
          const Divider(height: 32),
          const Text('登録先', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (subjects.isNotEmpty)
            Wrap(
              spacing: 6,
              children: [
                for (final s in subjects)
                  ActionChip(
                    label: Text(s),
                    onPressed: () =>
                        setState(() => _subjectController.text = s),
                  ),
              ],
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _subjectController,
                  decoration: const InputDecoration(
                    labelText: '教科',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _deckController,
                  decoration: const InputDecoration(
                    labelText: '単元（デッキ）',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _candidates.isEmpty ? null : _register,
            icon: const Icon(Icons.style_outlined),
            label: Text(
              '選択した${_candidates.where((c) => c.include).length}枚を一括登録',
            ),
          ),
        ],
      ),
    );
  }

  Widget _candidateTile(int i) {
    final c = _candidates[i];
    return Card(
      key: ValueKey('cand-$i-${c.front}-${c.back}'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 8, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(
              value: c.include,
              onChanged: (v) => setState(() => c.include = v ?? false),
            ),
            Expanded(
              child: Column(
                children: [
                  TextFormField(
                    initialValue: c.front,
                    decoration: const InputDecoration(
                      labelText: '表面',
                      isDense: true,
                    ),
                    onChanged: (v) => c.front = v,
                  ),
                  TextFormField(
                    initialValue: c.back,
                    decoration: const InputDecoration(
                      labelText: '裏面',
                      isDense: true,
                    ),
                    onChanged: (v) => c.back = v,
                  ),
                  if (c.duplicateOfExisting)
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Chip(
                        label: Text('既存カードと重複', style: TextStyle(fontSize: 11)),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                ],
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: '表裏入替',
                  icon: const Icon(Icons.swap_vert_outlined),
                  onPressed: () => setState(() {
                    final tmp = c.front;
                    c.front = c.back;
                    c.back = tmp;
                  }),
                ),
                IconButton(
                  tooltip: '分割',
                  icon: const Icon(Icons.call_split_outlined),
                  onPressed: () => _splitCandidate(i),
                ),
                IconButton(
                  tooltip: '次と結合',
                  icon: const Icon(Icons.merge_outlined),
                  onPressed: i + 1 < _candidates.length
                      ? () => setState(() {
                          final next = _candidates[i + 1];
                          c.front = '${c.front} ${next.front}'.trim();
                          c.back = '${c.back} ${next.back}'.trim();
                          _candidates.removeAt(i + 1);
                        })
                      : null,
                ),
                IconButton(
                  tooltip: '削除',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => setState(() => _candidates.removeAt(i)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
