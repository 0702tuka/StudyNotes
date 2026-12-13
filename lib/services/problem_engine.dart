import 'dart:math' as math;

import '../models/models.dart';

/// Grading / filtering / statistics for problem objects. Pure Dart.
class ProblemEngine {
  static String normalize(String s) => s
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[\s　]'), '')
      .replaceAll('，', ',')
      .replaceAll('．', '.')
      .replaceAll('−', '-')
      .replaceAll('×', '*')
      .replaceAll('÷', '/')
      .replaceAll('＝', '=')
      .replaceAll(RegExp(r'^[a-z]=', caseSensitive: false), '');

  /// Evaluate a simple arithmetic expression (fractions, roots, powers).
  static double? evalMath(String raw) {
    var s = normalize(raw)
        .replaceAll('√', 'sqrt')
        .replaceAll('π', 'pi')
        .replaceAll('^', '**');
    if (s.isEmpty || RegExp(r'[^0-9a-z\.\+\-\*/\(\)]').hasMatch(s)) {
      return null;
    }
    try {
      final p = _Parser(s);
      final v = p.parseExpr();
      if (!p.atEnd || v.isNaN || v.isInfinite) return null;
      return v;
    } catch (_) {
      return null;
    }
  }

  static bool mathEquivalent(String a, String b) {
    final va = evalMath(a), vb = evalMath(b);
    if (va == null || vb == null) return false;
    return (va - vb).abs() <= 1e-6 * math.max(1, vb.abs());
  }

  /// Auto-grade. Returns score 0..points, or null when it cannot judge
  /// (free text with no model answer -> manual grading).
  static double? grade(ProblemObject p, String answer) {
    final candidates = [
      p.modelAnswer,
      ...p.acceptedAnswers,
    ].where((e) => e.trim().isNotEmpty).toList();
    if (candidates.isEmpty) return null;
    final na = normalize(answer);
    for (final c in candidates) {
      if (na == normalize(c) || mathEquivalent(answer, c)) return p.points;
    }
    // Partial credit: multi-part answers separated by commas/semicolons.
    for (final c in candidates) {
      final parts = c.split(RegExp(r'[,;、]')).map(normalize).toList();
      if (parts.length > 1) {
        final mine = answer.split(RegExp(r'[,;、]')).map(normalize).toSet();
        final hit = parts.where(mine.contains).length;
        if (hit > 0) return p.points * hit / parts.length;
      }
    }
    return 0;
  }

  static List<ProblemObject> filter(
    List<ProblemObject> all, {
    String? subject,
    String? unit,
    int? difficulty,
    bool weakOnly = false,
    bool mistakesOnly = false,
    String query = '',
  }) => all.where((p) {
    if (subject != null && p.subject != subject) return false;
    if (unit != null && unit.isNotEmpty && p.unit != unit) return false;
    if (difficulty != null && p.difficulty != difficulty) return false;
    if (weakOnly && !p.isWeak) return false;
    if (mistakesOnly && p.mistakeCount == 0) return false;
    if (query.isNotEmpty &&
        !'${p.question}${p.subject}${p.unit}${p.tags.join()}'.contains(query)) {
      return false;
    }
    return true;
  }).toList();

  static List<ProblemObject> shuffled(List<ProblemObject> list, {int? seed}) {
    final copy = [...list]..shuffle(seed == null ? null : math.Random(seed));
    return copy;
  }

  static ({double earned, double total, double accuracy, int answered}) stats(
    List<ProblemObject> list,
  ) {
    var earned = 0.0, total = 0.0, answered = 0, correct = 0;
    for (final p in list) {
      if (p.attempts.isEmpty) continue;
      answered++;
      total += p.points;
      earned += p.attempts.last.score ?? 0;
      if (p.attempts.last.correct == true) correct++;
    }
    return (
      earned: earned,
      total: total,
      accuracy: answered == 0 ? 0 : correct / answered,
      answered: answered,
    );
  }
}

class _Parser {
  _Parser(this.s);
  final String s;
  int i = 0;
  bool get atEnd => i >= s.length;
  String get _peek => atEnd ? '' : s[i];

  double parseExpr() {
    var v = _term();
    while (_peek == '+' || _peek == '-') {
      final op = s[i++];
      final r = _term();
      v = op == '+' ? v + r : v - r;
    }
    return v;
  }

  double _term() {
    var v = _factor();
    while (true) {
      if (s.startsWith('**', i)) {
        i += 2;
        v = math.pow(v, _factor()).toDouble();
      } else if (_peek == '*' || _peek == '/') {
        final op = s[i++];
        final r = _factor();
        v = op == '*' ? v * r : v / r;
      } else {
        return v;
      }
    }
  }

  double _factor() {
    if (_peek == '-') {
      i++;
      return -_factor();
    }
    if (_peek == '+') {
      i++;
      return _factor();
    }
    if (s.startsWith('sqrt', i)) {
      i += 4;
      return math.sqrt(_factor());
    }
    if (s.startsWith('pi', i)) {
      i += 2;
      return math.pi;
    }
    if (_peek == '(') {
      i++;
      final v = parseExpr();
      if (_peek != ')') throw const FormatException();
      i++;
      return v;
    }
    final start = i;
    while (!atEnd && RegExp(r'[0-9.]').hasMatch(_peek)) {
      i++;
    }
    if (start == i) throw const FormatException();
    return double.parse(s.substring(start, i));
  }
}
