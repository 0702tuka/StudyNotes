/// Parsing for flashcard CSV/TSV text pasted from elsewhere
/// (e.g. ChatGPT output) or read from a file.
///
/// Each returned row is `[front, back]` plus any extra columns
/// (typically `[front, back, subject, deck, kind]` from this app's
/// own CSV export). Quoted fields may contain the delimiter and
/// newlines; `""` inside a quoted field is an escaped quote.
/// Markdown tables and ``` code fences (common in ChatGPT output)
/// are also understood.
List<List<String>> parseCardRows(String text) {
  final cleaned = text
      .split('\n')
      .where((line) => !line.trim().startsWith('```'))
      .join('\n')
      .trim();
  if (cleaned.isEmpty) return const [];

  final lines = cleaned
      .split('\n')
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList();
  final isMarkdownTable =
      lines.isNotEmpty && lines.every((l) => l.startsWith('|'));
  final rawRows = isMarkdownTable
      ? _parseMarkdownTable(lines)
      : _parseDelimited(cleaned);

  final rows = <List<String>>[];
  for (final raw in rawRows) {
    final cells = raw.map((c) => c.trim()).toList();
    if (cells.length < 2) continue;
    if (cells[0].isEmpty && cells[1].isEmpty) continue;
    if (_isHeaderRow(cells)) continue;
    if (cells[0].isEmpty) continue;
    rows.add(cells);
  }
  return rows;
}

bool _isHeaderRow(List<String> cells) {
  const fronts = {'front', 'question', '表面', '表', '問題', '用語', '単語'};
  const backs = {'back', 'answer', '裏面', '裏', '答え', '解答', '意味', '訳'};
  return fronts.contains(cells[0].toLowerCase()) &&
      backs.contains(cells[1].toLowerCase());
}

List<List<String>> _parseMarkdownTable(List<String> lines) {
  final rows = <List<String>>[];
  for (final line in lines) {
    var body = line;
    if (body.startsWith('|')) body = body.substring(1);
    if (body.endsWith('|')) body = body.substring(0, body.length - 1);
    final cells = body.split('|').map((c) => c.trim()).toList();
    // Separator row like |---|:---:|.
    if (cells.every((c) => RegExp(r'^:?-+:?$').hasMatch(c))) continue;
    rows.add(cells);
  }
  return rows;
}

List<List<String>> _parseDelimited(String text) {
  final delimiter = _detectDelimiter(text);
  final rows = <List<String>>[];
  var row = <String>[];
  var field = StringBuffer();
  var inQuotes = false;
  var fieldStarted = false;

  void endField() {
    row.add(field.toString());
    field = StringBuffer();
    fieldStarted = false;
  }

  void endRow() {
    endField();
    rows.add(row);
    row = <String>[];
  }

  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (inQuotes) {
      if (ch == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        field.write(ch);
      }
      continue;
    }
    if (ch == '"' && !fieldStarted) {
      inQuotes = true;
      fieldStarted = true;
    } else if (ch == delimiter) {
      endField();
    } else if (ch == '\n' || ch == '\r') {
      if (ch == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      endRow();
    } else {
      field.write(ch);
      if (ch.trim().isNotEmpty) fieldStarted = true;
    }
  }
  if (field.isNotEmpty || row.isNotEmpty) endRow();
  return rows;
}

/// Tab if the first non-empty line contains a tab outside quotes,
/// otherwise comma.
String _detectDelimiter(String text) {
  for (final line in text.split('\n')) {
    if (line.trim().isEmpty) continue;
    var inQuotes = false;
    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == '"') inQuotes = !inQuotes;
      if (!inQuotes && ch == '\t') return '\t';
    }
    return ',';
  }
  return ',';
}
