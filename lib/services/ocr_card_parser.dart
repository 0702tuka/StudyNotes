/// Extract flashcard candidates from OCR result text. Pure Dart.
///
/// This only *parses* what is in the material: a line without a
/// recognisable answer is skipped with a reason, never completed by
/// guessing. The caller shows candidates for confirmation before
/// turning them into cards.
enum OcrCardMode {
  /// `apple りんご` / `apple - りんご`: English word -> Japanese meaning.
  englishWord,

  /// `光合成：植物が光を使って養分を作る働き`: term -> definition.
  termDefinition,

  /// Q/A pairs, `問 … 答 …`, or numbered question + answer line.
  qa,

  /// `漢字（かんじ）` / `漢字 かんじ`: kanji -> reading.
  kanjiReading,

  /// Caller-specified delimiter and column indexes.
  columns,

  /// Red-sheet style: the red part of a line is the answer.
  redText,
}

/// A run of OCR text with optional colour (for red-sheet material).
class OcrSegment {
  const OcrSegment(this.text, {this.colorValue, this.isRed = false});
  final String text;

  /// ARGB colour if the OCR engine reported one.
  final int? colorValue;
  final bool isRed;

  bool get looksRed {
    if (isRed) return true;
    final c = colorValue;
    if (c == null) return false;
    final r = (c >> 16) & 0xFF, g = (c >> 8) & 0xFF, b = c & 0xFF;
    return r > 120 && r > g * 1.6 && r > b * 1.6;
  }
}

class OcrLine {
  const OcrLine(this.text, {this.segments, this.confidence});
  factory OcrLine.fromSegments(
    List<OcrSegment> segments, {
    double? confidence,
  }) => OcrLine(
    segments.map((s) => s.text).join(),
    segments: segments,
    confidence: confidence,
  );

  final String text;
  final List<OcrSegment>? segments;

  /// OCR confidence 0..1 if reported.
  final double? confidence;
}

class CardCandidate {
  const CardCandidate({
    required this.front,
    required this.back,
    required this.sourceLine,
    this.questionNumber,
    this.confidence,
  });
  final String front;
  final String back;

  /// 0-based index of the source line (first line for multi-line Q/A).
  final int sourceLine;
  final int? questionNumber;
  final double? confidence;

  @override
  String toString() => 'CardCandidate($front -> $back)';
}

class SkippedLine {
  const SkippedLine(this.lineIndex, this.text, this.reason);
  final int lineIndex;
  final String text;
  final String reason;
}

class OcrParseResult {
  const OcrParseResult({
    required this.candidates,
    required this.skipped,
    required this.duplicates,
  });

  /// Unique candidates, in source order.
  final List<CardCandidate> candidates;
  final List<SkippedLine> skipped;

  /// Candidates dropped because an identical front+back already appeared.
  final List<CardCandidate> duplicates;
}

class OcrCardParser {
  OcrCardParser._();

  static final _numberPrefix = RegExp(
    r'^\s*(?:問|問題|No\.?|Q)?\s*[（(]?(\d{1,3})[)）.．:：、]\s*',
    caseSensitive: false,
  );
  static final _japanese = RegExp(r'[ぁ-んァ-ヶ一-龠々]');
  static final _kanji = RegExp(r'[一-龠々]');
  static final _kana = RegExp(r'^[ぁ-んァ-ヶー]+$');

  /// Parse [lines] in [mode]. For [OcrCardMode.columns], [delimiter]
  /// splits each line and [frontColumn]/[backColumn] pick the fields.
  static OcrParseResult parse(
    List<OcrLine> lines, {
    required OcrCardMode mode,
    String delimiter = '\t',
    int frontColumn = 0,
    int backColumn = 1,
  }) {
    final raw = <CardCandidate>[];
    final skipped = <SkippedLine>[];
    switch (mode) {
      case OcrCardMode.qa:
        _parseQa(lines, raw, skipped);
      case OcrCardMode.redText:
        _parseRed(lines, raw, skipped);
      case OcrCardMode.englishWord:
      case OcrCardMode.termDefinition:
      case OcrCardMode.kanjiReading:
      case OcrCardMode.columns:
        for (var i = 0; i < lines.length; i++) {
          final line = lines[i];
          final text = line.text.trim();
          if (text.isEmpty) continue;
          final (number, body) = _stripNumber(text);
          final pair = switch (mode) {
            OcrCardMode.englishWord => _englishPair(body),
            OcrCardMode.termDefinition => _termPair(body),
            OcrCardMode.kanjiReading => _kanjiPair(body),
            _ => _columnPair(body, delimiter, frontColumn, backColumn),
          };
          if (pair == null) {
            skipped.add(SkippedLine(i, text, '区切り・解答が見つかりません'));
          } else {
            raw.add(
              CardCandidate(
                front: pair.$1,
                back: pair.$2,
                sourceLine: i,
                questionNumber: number,
                confidence: line.confidence,
              ),
            );
          }
        }
    }
    // De-duplicate identical front+back (normalised whitespace/case).
    final seen = <String>{};
    final candidates = <CardCandidate>[];
    final duplicates = <CardCandidate>[];
    for (final c in raw) {
      final key = '${_norm(c.front)}\u0000${_norm(c.back)}';
      if (seen.add(key)) {
        candidates.add(c);
      } else {
        duplicates.add(c);
      }
    }
    return OcrParseResult(
      candidates: candidates,
      skipped: skipped,
      duplicates: duplicates,
    );
  }

  /// Convenience for plain OCR text (one line per row).
  static OcrParseResult parseText(
    String text, {
    required OcrCardMode mode,
    String delimiter = '\t',
    int frontColumn = 0,
    int backColumn = 1,
  }) => parse(
    text.split('\n').map(OcrLine.new).toList(),
    mode: mode,
    delimiter: delimiter,
    frontColumn: frontColumn,
    backColumn: backColumn,
  );

  static String _norm(String s) =>
      s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  /// Strip a leading question number; returns (number, rest).
  static (int?, String) _stripNumber(String text) {
    final m = _numberPrefix.firstMatch(text);
    if (m == null) return (null, text);
    // Don't strip a bare year-like or decimal start without separator:
    // the regex already requires a separator or bracket.
    return (int.tryParse(m.group(1)!), text.substring(m.end).trim());
  }

  static (String, String)? _englishPair(String body) {
    // Explicit separators first: apple - りんご / apple: りんご / apple＝りんご
    final sep = RegExp(
      r"^([A-Za-z][A-Za-z'\- ]*?)\s*(?:[-–—:：=＝|｜/／]|\t)\s*(.+)$",
    ).firstMatch(body);
    if (sep != null && _japanese.hasMatch(sep.group(2)!)) {
      return (sep.group(1)!.trim(), sep.group(2)!.trim());
    }
    // Space separated: leading English word(s), then Japanese.
    final m = RegExp(
      r"^([A-Za-z][A-Za-z'\-]*(?: [A-Za-z][A-Za-z'\-]*)*)\s+(.+)$",
    ).firstMatch(body);
    if (m != null && _japanese.hasMatch(m.group(2)!)) {
      // The greedy English part may swallow nothing Japanese; but if the
      // tail starts with more English, the regex already took it.
      return (m.group(1)!.trim(), m.group(2)!.trim());
    }
    return null;
  }

  static (String, String)? _termPair(String body) {
    // term：definition / term - definition / term…definition
    final sep = RegExp(r'^(.+?)\s*(?:[:：=＝|｜\t]|…+|・・・|―+|--+|\s-\s)\s*(.+)$')
        .firstMatch(body);
    if (sep != null) {
      final front = sep.group(1)!.trim();
      final back = sep.group(2)!.trim();
      if (front.isNotEmpty && back.isNotEmpty && front.length <= 40) {
        return (front, back);
      }
    }
    // 「用語とは、説明」 / 「用語は説明」
    final towa = RegExp(r'^(.{1,30}?)(?:とは|は)[、,]?\s*(.+)$').firstMatch(body);
    if (towa != null && towa.group(2)!.length >= 4) {
      return (towa.group(1)!.trim(), towa.group(2)!.trim());
    }
    return null;
  }

  static (String, String)? _kanjiPair(String body) {
    // 漢字（かんじ）with optional meaning after the bracket.
    final bracket = RegExp(
      r'^([一-龠々]+)\s*(?:（|\(|\[)\s*([ぁ-んァ-ヶー]+)\s*(?:）|\)|\])\s*(.*)$',
    ).firstMatch(body);
    if (bracket != null) {
      final rest = bracket.group(3)!.trim();
      return (
        bracket.group(1)!,
        rest.isEmpty ? bracket.group(2)! : '${bracket.group(2)}（$rest）',
      );
    }
    // 漢字 かんじ / 漢字：かんじ
    final sep = RegExp(r'^([一-龠々]+)\s*(?:[:：\-–—\t]|\s+)\s*([ぁ-んァ-ヶー]+)\s*$')
        .firstMatch(body);
    if (sep != null) return (sep.group(1)!, sep.group(2)!);
    // かんじ 漢字 (reading first): only when unambiguous.
    final rev = RegExp(r'^([ぁ-んァ-ヶー]+)\s+([一-龠々]+)\s*$').firstMatch(body);
    if (rev != null && _kanji.hasMatch(rev.group(2)!)) {
      return (rev.group(2)!, rev.group(1)!);
    }
    return null;
  }

  static (String, String)? _columnPair(
    String body,
    String delimiter,
    int frontColumn,
    int backColumn,
  ) {
    final parts = delimiter.isEmpty
        ? body.split(RegExp(r'\s{2,}|\t'))
        : body.split(delimiter);
    final maxIndex = frontColumn > backColumn ? frontColumn : backColumn;
    if (parts.length <= maxIndex) return null;
    final front = parts[frontColumn].trim();
    final back = parts[backColumn].trim();
    if (front.isEmpty || back.isEmpty) return null;
    return (front, back);
  }

  static void _parseQa(
    List<OcrLine> lines,
    List<CardCandidate> out,
    List<SkippedLine> skipped,
  ) {
    final qMark = RegExp(
      r'^\s*(?:Q|問|問題)\s*[.．:：]?\s*(.*)$',
      caseSensitive: false,
    );
    final aMark = RegExp(
      r'^\s*(?:A|答|解答|答え)\s*[.．:：]?\s*(.*)$',
      caseSensitive: false,
    );
    String? pendingQ;
    int? pendingLine;
    int? pendingNumber;

    void flushUnanswered() {
      if (pendingQ != null) {
        skipped.add(SkippedLine(pendingLine!, pendingQ!, '解答が見つかりません'));
        pendingQ = null;
      }
    }

    for (var i = 0; i < lines.length; i++) {
      final text = lines[i].text.trim();
      if (text.isEmpty) continue;
      // Inline: 問 … 答 … / Q: … A: …
      final inline = RegExp(
        r'^(?:Q\s*[.．:：]|問|問題)\s*[.．:：]?\s*(.+?)\s*(?:A\s*[.．:：]|答|解答)\s*[.．:：]?\s*(.+)$',
        caseSensitive: false,
      ).firstMatch(text);
      if (inline != null) {
        flushUnanswered();
        out.add(
          CardCandidate(
            front: inline.group(1)!.trim(),
            back: inline.group(2)!.trim(),
            sourceLine: i,
            confidence: lines[i].confidence,
          ),
        );
        continue;
      }
      final a = aMark.firstMatch(text);
      if (a != null && pendingQ != null && a.group(1)!.trim().isNotEmpty) {
        out.add(
          CardCandidate(
            front: pendingQ!,
            back: a.group(1)!.trim(),
            sourceLine: pendingLine!,
            questionNumber: pendingNumber,
            confidence: lines[i].confidence,
          ),
        );
        pendingQ = null;
        continue;
      }
      final q = qMark.firstMatch(text);
      final (number, body) = _stripNumber(text);
      if (q != null && q.group(1)!.trim().isNotEmpty) {
        flushUnanswered();
        pendingQ = q.group(1)!.trim();
        pendingLine = i;
        pendingNumber = number;
      } else if (number != null && body.isNotEmpty) {
        // Numbered question; the following unmarked line is its answer.
        flushUnanswered();
        pendingQ = body;
        pendingLine = i;
        pendingNumber = number;
      } else if (pendingQ != null) {
        // Unmarked answer line for the pending question.
        out.add(
          CardCandidate(
            front: pendingQ!,
            back: text,
            sourceLine: pendingLine!,
            questionNumber: pendingNumber,
            confidence: lines[i].confidence,
          ),
        );
        pendingQ = null;
      } else {
        skipped.add(SkippedLine(i, text, '問題として認識できません'));
      }
    }
    flushUnanswered();
  }

  static void _parseRed(
    List<OcrLine> lines,
    List<CardCandidate> out,
    List<SkippedLine> skipped,
  ) {
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final segments = line.segments;
      if (segments == null || segments.isEmpty) {
        if (line.text.trim().isNotEmpty) {
          skipped.add(SkippedLine(i, line.text.trim(), '色情報がありません'));
        }
        continue;
      }
      final red = segments
          .where((s) => s.looksRed)
          .map((s) => s.text.trim())
          .where((t) => t.isNotEmpty)
          .join(' ');
      if (red.isEmpty) {
        skipped.add(SkippedLine(i, line.text.trim(), '赤文字がありません'));
        continue;
      }
      // Front = the line with the red part blanked out.
      final front = segments
          .map((s) => s.looksRed ? '＿＿' : s.text)
          .join()
          .trim();
      if (front.replaceAll('＿', '').trim().isEmpty) {
        skipped.add(SkippedLine(i, line.text.trim(), '赤文字だけの行です（問題文がありません）'));
        continue;
      }
      final (number, body) = _stripNumber(front);
      out.add(
        CardCandidate(
          front: body,
          back: red,
          sourceLine: i,
          questionNumber: number,
          confidence: line.confidence,
        ),
      );
    }
  }

  /// True when [text] looks like a kana-only reading (helper for UI).
  static bool isKanaReading(String text) => _kana.hasMatch(text.trim());
}
