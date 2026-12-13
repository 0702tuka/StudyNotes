import 'package:flutter/material.dart';

import '../data/kanji_data.dart';
import '../services/romaji.dart';
import '../services/spellcheck.dart';

/// Text correction toolbox: English spell-check suggestions,
/// romaji <-> hiragana, katakana <-> hiragana, case conversion and
/// kanji reading lookup (built-in dictionary). Pure on-device logic,
/// works on every platform including Windows.
///
/// Returns the edited text, or null when cancelled.
Future<String?> showTextToolsDialog(
  BuildContext context, {
  required String initialText,
  String title = 'テキスト変換・チェック',
}) {
  return showDialog<String>(
    context: context,
    builder: (ctx) => _TextToolsDialog(initialText: initialText, title: title),
  );
}

String hiraganaToKatakana(String s) => String.fromCharCodes(
  s.runes.map((r) => (r >= 0x3041 && r <= 0x3096) ? r + 0x60 : r),
);

class _TextToolsDialog extends StatefulWidget {
  const _TextToolsDialog({required this.initialText, required this.title});
  final String initialText;
  final String title;
  @override
  State<_TextToolsDialog> createState() => _TextToolsDialogState();
}

class _TextToolsDialogState extends State<_TextToolsDialog> {
  late final _controller = TextEditingController(text: widget.initialText);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _apply(String Function(String) fn) {
    final sel = _controller.selection;
    final text = _controller.text;
    if (sel.isValid && !sel.isCollapsed) {
      final replaced = fn(text.substring(sel.start, sel.end));
      _controller.text =
          text.substring(0, sel.start) + replaced + text.substring(sel.end);
      _controller.selection = TextSelection(
        baseOffset: sel.start,
        extentOffset: sel.start + replaced.length,
      );
    } else {
      _controller.text = fn(text);
      _controller.selection = TextSelection.collapsed(
        offset: _controller.text.length,
      );
    }
    setState(() {});
  }

  void _fixIssue(SpellIssue issue, String suggestion) {
    final text = _controller.text;
    if (issue.offset + issue.word.length > text.length) return;
    _controller.text =
        text.substring(0, issue.offset) +
        suggestion +
        text.substring(issue.offset + issue.word.length);
    setState(() {});
  }

  List<KanjiEntry> get _kanjiInText {
    final seen = <String>{};
    final out = <KanjiEntry>[];
    for (final ch in _controller.text.split('')) {
      final entry = kanjiByChar[ch];
      if (entry != null && seen.add(ch)) out.add(entry);
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final issues = SpellCheck.checkText(_controller.text);
    final kanji = _kanjiInText;
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _controller,
                maxLines: 4,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: 'テキスト（範囲選択するとその部分だけ変換します）',
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              const Text(
                '英語スペルチェック',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              if (issues.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 4),
                  child: Text('辞書にない英単語は見つかりませんでした'),
                )
              else
                for (final issue in issues)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Wrap(
                      spacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          issue.word,
                          style: const TextStyle(
                            decoration: TextDecoration.underline,
                            decorationColor: Colors.red,
                            decorationStyle: TextDecorationStyle.wavy,
                          ),
                        ),
                        const Icon(Icons.arrow_forward, size: 14),
                        if (issue.suggestions.isEmpty)
                          const Text('候補なし（固有名詞などはそのままでOK）')
                        else
                          for (final s in issue.suggestions)
                            ActionChip(
                              label: Text(s),
                              onPressed: () => _fixIssue(issue, s),
                            ),
                      ],
                    ),
                  ),
              const SizedBox(height: 12),
              const Text(
                'ローマ字・かな変換',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ActionChip(
                    label: const Text('ローマ字→ひらがな'),
                    onPressed: () => _apply(Romaji.toHiragana),
                  ),
                  ActionChip(
                    label: const Text('ひらがな→ローマ字（ヘボン式）'),
                    onPressed: () => _apply((t) => Romaji.toRomaji(t)),
                  ),
                  ActionChip(
                    label: const Text('ひらがな→ローマ字（訓令式）'),
                    onPressed: () => _apply(
                      (t) => Romaji.toRomaji(t, system: RomajiSystem.kunrei),
                    ),
                  ),
                  ActionChip(
                    label: const Text('カタカナ→ひらがな'),
                    onPressed: () => _apply(Romaji.katakanaToHiragana),
                  ),
                  ActionChip(
                    label: const Text('ひらがな→カタカナ'),
                    onPressed: () => _apply(hiraganaToKatakana),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                '大文字・小文字',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final (label, style) in const [
                    ('すべて小文字', CaseStyle.lower),
                    ('すべて大文字', CaseStyle.upper),
                    ('先頭だけ大文字', CaseStyle.capitalized),
                    ('単語ごとに大文字', CaseStyle.title),
                    ('文頭を大文字', CaseStyle.sentence),
                    ('大小反転', CaseStyle.toggle),
                  ])
                    ActionChip(
                      label: Text(label),
                      onPressed: () =>
                          _apply((t) => SpellCheck.convertCase(t, style)),
                    ),
                ],
              ),
              if (kanji.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text(
                  '漢字の読み（内蔵辞書・小学1〜4年中心）',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                for (final entry in kanji)
                  ListTile(
                    dense: true,
                    title: Text('${entry.kanji}　${entry.readingsLabel}'),
                    subtitle: Text(
                      '${entry.strokeCount}画・${entry.radical}・${entry.meaning}'
                      '${entry.compounds.isEmpty ? '' : '・${entry.compounds.first}'}',
                    ),
                    trailing: TextButton(
                      onPressed: () {
                        final reading = entry.kunReadings.isNotEmpty
                            ? entry.kunReadings.first
                            : (entry.onReadings.isNotEmpty
                                  ? Romaji.katakanaToHiragana(
                                      entry.onReadings.first,
                                    )
                                  : '');
                        if (reading.isEmpty) return;
                        _apply(
                          (t) => t.replaceFirst(
                            entry.kanji,
                            '${entry.kanji}（$reading）',
                          ),
                        );
                      },
                      child: const Text('読みを付ける'),
                    ),
                  ),
                const Text(
                  '読みは辞書の代表読みです。送り仮名や熟語での読みは文脈で確認してください。',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('キャンセル'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: const Text('このテキストを使う'),
        ),
      ],
    );
  }
}
