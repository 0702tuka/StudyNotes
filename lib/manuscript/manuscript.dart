import 'dart:math' as math;

/// 原稿用紙 (manuscript paper) engine: settings, vertical-writing layout
/// with kinsoku (禁則) rules, and grid geometry. Pure Dart so it can be
/// unit-tested without widgets.
///
/// Standard sheet: 20 cells per line × 20 lines = 400 cells. Both the
/// cells-per-line and the total cells per sheet are configurable; the
/// line count is derived. Text flows right-to-left, top-to-bottom,
/// across as many sheets as needed.

class ManuscriptSettings {
  ManuscriptSettings({
    this.cellsPerLine = 20,
    this.totalCells = 400,
    this.inputMode = 'text',
  });

  /// マス数 per vertical line (縦1行).
  int cellsPerLine;

  /// Total cells on one sheet (1枚あたりの総マス数).
  int totalCells;

  /// 'text' = keyboard input auto-placed into cells,
  /// 'hand' = handwriting directly on the grid.
  String inputMode;

  bool get isTextMode => inputMode != 'hand';

  /// Lines (columns) per sheet, derived from the two settings.
  int get lines =>
      (totalCells / math.max(1, cellsPerLine)).ceil().clamp(1, 200);

  /// Cells available on [line] (the last line may be partial when the
  /// total is not a multiple of cells-per-line).
  int cellsInLine(int line) {
    if (line < 0 || line >= lines) return 0;
    final rest = totalCells - line * cellsPerLine;
    return rest.clamp(0, cellsPerLine);
  }

  ManuscriptSettings copy() => ManuscriptSettings(
    cellsPerLine: cellsPerLine,
    totalCells: totalCells,
    inputMode: inputMode,
  );

  Map<String, dynamic> toJson() => {
    'cellsPerLine': cellsPerLine,
    'totalCells': totalCells,
    'inputMode': inputMode,
  };

  factory ManuscriptSettings.fromJson(Map<String, dynamic> j) =>
      ManuscriptSettings(
        cellsPerLine: ((j['cellsPerLine'] as num?)?.toInt() ?? 20).clamp(
          1,
          100,
        ),
        totalCells: ((j['totalCells'] as num?)?.toInt() ?? 400).clamp(1, 10000),
        inputMode: j['inputMode'] == 'hand' ? 'hand' : 'text',
      );

  @override
  bool operator ==(Object other) =>
      other is ManuscriptSettings &&
      other.cellsPerLine == cellsPerLine &&
      other.totalCells == totalCells &&
      other.inputMode == inputMode;

  @override
  int get hashCode => Object.hash(cellsPerLine, totalCells, inputMode);
}

/// One occupied cell. [text] may hold two half-width alphanumerics
/// (縦中横), or a character plus a kinsoku-pushed punctuation mark.
class ManuscriptPlacement {
  ManuscriptPlacement({
    required this.text,
    required this.page,
    required this.line,
    required this.index,
    required this.sourceOffset,
    this.isIndent = false,
  });

  String text;
  final int page;

  /// Column number, 0 = rightmost.
  final int line;

  /// Position within the column, 0 = top.
  final int index;

  /// Offset (UTF-16 code units) into the source text.
  final int sourceOffset;

  /// Paragraph-head blank cell (段落頭の1マス空け).
  final bool isIndent;
}

class ManuscriptLayout {
  ManuscriptLayout(this.pages, this.charCount, this.settings);

  /// Placements grouped by sheet.
  final List<List<ManuscriptPlacement>> pages;

  /// Characters excluding newlines and spaces.
  final int charCount;
  final ManuscriptSettings settings;

  int get pageCount => math.max(1, pages.length);

  /// Cells occupied across all sheets (indents included).
  int get usedCells => pages.fold(0, (a, p) => a + p.length);

  int usedOnPage(int page) =>
      page >= 0 && page < pages.length ? pages[page].length : 0;

  /// Free cells left on [page].
  int remainingOnPage(int page) =>
      math.max(0, settings.totalCells - usedOnPage(page));

  /// Sheet that contains source [offset] (for auto page-follow while
  /// typing). Offsets past the end map to the last sheet.
  int pageForSourceOffset(int offset) {
    var page = 0;
    for (final sheet in pages) {
      for (final p in sheet) {
        if (p.sourceOffset <= offset) {
          page = p.page;
        } else {
          return page;
        }
      }
    }
    return page;
  }
}

/// Characters that must not start a line (行頭禁則).
const _lineHeadProhibited = {
  '、', '。', '．', '，', '！', '？', '：', '；', '・', 'ー', '…', '‥',
  '）', '」', '』', '】', '〉', '》', '〕', '”', '’', 'ゝ', 'ゞ', 'ヽ', 'ヾ',
  '々', '％', '℃', '°',
  // Small kana.
  'ぁ', 'ぃ', 'ぅ', 'ぇ', 'ぉ', 'っ', 'ゃ', 'ゅ', 'ょ', 'ゎ',
  'ァ', 'ィ', 'ゥ', 'ェ', 'ォ', 'ッ', 'ャ', 'ュ', 'ョ', 'ヮ', 'ヵ', 'ヶ',
  // Half-width equivalents.
  '!', '?', ')', ']', '}', ':', ';', ',', '.', '%',
};

/// Characters that must not end a line (行末禁則): opening brackets.
const _lineEndProhibited = {
  '「',
  '『',
  '（',
  '【',
  '〈',
  '《',
  '〔',
  '“',
  '‘',
  '(',
  '[',
  '{',
};

bool _isAsciiAlnum(int rune) =>
    (rune >= 0x30 && rune <= 0x39) ||
    (rune >= 0x41 && rune <= 0x5A) ||
    (rune >= 0x61 && rune <= 0x7A);

class _Token {
  _Token(this.text, this.offset, {this.isNewline = false});
  final String text;
  final int offset;
  final bool isNewline;
}

List<_Token> _tokenize(String text) {
  final tokens = <_Token>[];
  final runes = text.runes.toList();
  var offset = 0; // UTF-16 code-unit offset
  var i = 0;
  while (i < runes.length) {
    final rune = runes[i];
    final ch = String.fromCharCode(rune);
    final len = ch.length;
    if (ch == '\n') {
      tokens.add(_Token(ch, offset, isNewline: true));
      i++;
      offset += len;
      continue;
    }
    if (_isAsciiAlnum(rune)) {
      // 縦中横: two half-width alphanumerics share one cell.
      if (i + 1 < runes.length && _isAsciiAlnum(runes[i + 1])) {
        final pair = ch + String.fromCharCode(runes[i + 1]);
        tokens.add(_Token(pair, offset));
        offset += pair.length;
        i += 2;
      } else {
        tokens.add(_Token(ch, offset));
        offset += len;
        i++;
      }
      continue;
    }
    tokens.add(_Token(ch, offset));
    offset += len;
    i++;
  }
  return tokens;
}

/// Lay [text] out on manuscript sheets under [settings], applying the
/// standard rules: one character per cell, paragraph-head indent
/// (except dialogue starting with 「/『), kinsoku push-in for
/// punctuation/small kana at a line head, opening brackets never left
/// at a line end, and two half-width alphanumerics per cell.
ManuscriptLayout layoutManuscript(String text, ManuscriptSettings settings) {
  final pages = <List<ManuscriptPlacement>>[<ManuscriptPlacement>[]];
  if (text.isEmpty) return ManuscriptLayout(pages, 0, settings);

  var page = 0;
  var ordinal = 0; // cell position within the sheet
  var charCount = 0;
  final perLine = math.max(1, settings.cellsPerLine);
  final total = math.max(1, settings.totalCells);

  int lineOf(int ord) => ord ~/ perLine;
  int indexOf(int ord) => ord % perLine;

  void ensurePage() {
    while (pages.length <= page) {
      pages.add(<ManuscriptPlacement>[]);
    }
  }

  void advance() {
    ordinal++;
    if (ordinal >= total) {
      ordinal = 0;
      page++;
      ensurePage();
    }
  }

  void place(String cellText, int offset, {bool indent = false}) {
    ensurePage();
    pages[page].add(
      ManuscriptPlacement(
        text: cellText,
        page: page,
        line: lineOf(ordinal),
        index: indexOf(ordinal),
        sourceOffset: offset,
        isIndent: indent,
      ),
    );
    advance();
  }

  ManuscriptPlacement? lastPlacement() {
    for (var p = pages.length - 1; p >= 0; p--) {
      if (pages[p].isNotEmpty) return pages[p].last;
    }
    return null;
  }

  final tokens = _tokenize(text);
  var atParagraphHead = true;
  // True while the current column is still completely empty because a
  // newline (or the start of the text) put us at its head. Distinguishes
  // "column head reached by filling the previous column exactly"
  // (newline is a no-op) from an empty paragraph (newline skips it).
  var freshColumn = true;

  for (var ti = 0; ti < tokens.length; ti++) {
    final token = tokens[ti];
    if (token.isNewline) {
      if (indexOf(ordinal) == 0 && !freshColumn) {
        // Previous column filled exactly; already at the next head.
      } else {
        final nextLineStart = (lineOf(ordinal) + 1) * perLine;
        if (nextLineStart >= total) {
          page++;
          ordinal = 0;
          ensurePage();
        } else {
          ordinal = nextLineStart;
        }
      }
      freshColumn = true;
      atParagraphHead = true;
      continue;
    }
    freshColumn = false;

    if (atParagraphHead) {
      atParagraphHead = false;
      // 段落頭は1マス空ける。ただし会話文（「『で始まる）は空けない。
      if (!_lineEndProhibited.contains(token.text)) {
        place('', token.offset, indent: true);
      }
    }

    final isSpace = token.text == ' ' || token.text == '　';
    if (!isSpace) charCount += token.text.runes.length;

    // 行頭禁則: punctuation / small kana never start a column; push
    // them into the previous cell instead.
    if (indexOf(ordinal) == 0 &&
        _lineHeadProhibited.contains(token.text) &&
        lastPlacement() != null &&
        !lastPlacement()!.isIndent) {
      lastPlacement()!.text += token.text;
      continue;
    }

    // 行末禁則: an opening bracket must not be the last cell of a
    // column when more text follows; leave the cell blank and start
    // the next column with the bracket.
    final cellsHere = settings.cellsInLine(lineOf(ordinal));
    final hasMore = ti + 1 < tokens.length && !tokens[ti + 1].isNewline;
    if (_lineEndProhibited.contains(token.text) &&
        hasMore &&
        indexOf(ordinal) == cellsHere - 1 &&
        cellsHere > 1) {
      place('', token.offset);
    }

    place(isSpace ? '' : token.text, token.offset);
  }

  // Drop a trailing empty sheet created by an exact fill + indent,
  // unless it is the only sheet. (Auto page-add in the editor relies
  // on pageCount matching the sheets that actually hold cells; a
  // trailing indent-only sheet still counts, since the cursor is
  // there.)
  while (pages.length > 1 && pages.last.isEmpty) {
    pages.removeLast();
  }
  return ManuscriptLayout(pages, charCount, settings);
}

/// Grid geometry for one sheet inside a page of [width]×[height].
/// The grid is centered; column 0 is the rightmost (vertical writing).
class ManuscriptGeometry {
  ManuscriptGeometry._(this.cell, this.originX, this.originY, this.settings);

  final double cell;
  final double originX;
  final double originY;
  final ManuscriptSettings settings;

  int get lines => settings.lines;
  int get cellsPerLine => settings.cellsPerLine;
  double get gridWidth => cell * lines;
  double get gridHeight => cell * cellsPerLine;

  factory ManuscriptGeometry.fit(
    double width,
    double height,
    ManuscriptSettings settings, {
    double inset = 0,
  }) {
    final padX = math.max(28.0, inset);
    final padY = math.max(36.0, inset);
    final availW = math.max(40.0, width - padX * 2);
    final availH = math.max(40.0, height - padY * 2);
    final cell = math.min(
      availW / math.max(1, settings.lines),
      availH / math.max(1, settings.cellsPerLine),
    );
    final gridW = cell * settings.lines;
    final gridH = cell * settings.cellsPerLine;
    return ManuscriptGeometry._(
      cell,
      (width - gridW) / 2,
      (height - gridH) / 2,
      settings,
    );
  }

  /// Cell rectangle as (left, top, size). Column 0 is rightmost.
  (double, double, double) cellRect(int line, int index) {
    final x = originX + (lines - 1 - line) * cell;
    final y = originY + index * cell;
    return (x, y, cell);
  }

  /// Which cell contains point ([x], [y]), or null outside the grid.
  (int, int)? cellAt(double x, double y) {
    final colFromLeft = ((x - originX) / cell).floor();
    final index = ((y - originY) / cell).floor();
    final line = lines - 1 - colFromLeft;
    if (line < 0 || line >= lines) return null;
    if (index < 0 || index >= settings.cellsInLine(line)) return null;
    return (line, index);
  }
}

/// Glyphs drawn rotated 90° in vertical writing.
const manuscriptRotatedGlyphs = {'ー', '―', '—', '…', '‥', '〜', '~', '＝', '='};

/// Punctuation placed at the top-right of its cell in vertical writing.
const manuscriptCornerGlyphs = {'、', '。', '．', '，', ',', '.'};
