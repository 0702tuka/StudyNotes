/// Automatic linking between dynamic objects (Phase 5 integration).
///
/// Objects sharing `data['linkId']` form a sync group across every page
/// of a note:
/// - same kind: data is mirrored (page-to-page sync),
/// - math -> graph: the expression becomes the graph's first function,
/// - table/sheet -> stats: numeric cells become chart labels/values,
/// - any object with `data['formula']`: molar mass is recomputed.
///
/// Propagation is one pass with a visited set, so cyclic link groups
/// (A->B->A) can never loop.
library;

import '../models/models.dart';
import 'chem_calc.dart';

/// Creates/returns the sync-group id for [o].
String ensureLinkId(DynamicObject o) {
  final existing = o.data['linkId'] as String?;
  if (existing != null && existing.isNotEmpty) return existing;
  final id = newId();
  o.data['linkId'] = id;
  return id;
}

void unlinkObject(DynamicObject o) => o.data.remove('linkId');

/// Propagates [source]'s data to its link group inside [note].
/// Returns how many objects were updated.
int propagateObjectLinks(Note note, DynamicObject source) {
  final linkId = source.data['linkId'] as String?;
  // Derived value on the source itself (chemical formula -> molar mass).
  _deriveSelf(source);
  if (linkId == null || linkId.isEmpty) return 0;
  final visited = <String>{source.id};
  var updated = 0;
  for (final page in note.pages) {
    for (final o in page.objects) {
      if (o.data['linkId'] != linkId || !visited.add(o.id)) continue;
      if (_applyTo(source, o)) updated++;
      _deriveSelf(o);
    }
  }
  return updated;
}

bool _applyTo(DynamicObject source, DynamicObject target) {
  if (source.kind == target.kind) {
    final keepTitle = target.data['title'];
    target.data = Map<String, dynamic>.from(source.data);
    if (keepTitle != null) target.data['title'] = keepTitle;
    return true;
  }
  if (source.kind == 'math' && target.kind == 'graph') {
    final expr = _mathExpr(source.data['body']?.toString() ?? '');
    if (expr.isEmpty) return false;
    final fns = target.data['functions'];
    final first = (fns is List && fns.isNotEmpty && fns.first is Map)
        ? Map<String, dynamic>.from(fns.first as Map)
        : <String, dynamic>{};
    first['expr'] = expr;
    target.data['functions'] = [first];
    return true;
  }
  if ((source.kind == 'table' || source.kind == 'sheet') &&
      target.kind == 'stats') {
    final (labels, values) = _tableNumbers(source);
    if (values.isEmpty) return false;
    target.data['labels'] = labels;
    target.data['values'] = values;
    return true;
  }
  if (source.kind == 'graph' && target.kind == 'math') {
    final fns = source.data['functions'];
    if (fns is List && fns.isNotEmpty && fns.first is Map) {
      final expr = (fns.first as Map)['expr']?.toString() ?? '';
      if (expr.isEmpty) return false;
      target.data['body'] = 'y = $expr';
      return true;
    }
  }
  return false;
}

void _deriveSelf(DynamicObject o) {
  final formula = o.data['formula']?.toString().trim() ?? '';
  if (formula.isEmpty) return;
  try {
    final r = molarMass(formula);
    o.data['molarMass'] = r.value;
    o.data['molarMassText'] = '${r.value.toStringAsFixed(2)} g/mol';
  } catch (_) {
    o.data.remove('molarMass');
    o.data['molarMassText'] = '化学式を確認してください';
  }
}

/// Strips TeX-ish decoration so `y = x^2`, `\(x^2\)` become `x^2`.
String _mathExpr(String body) {
  var s = body.trim();
  s = s.replaceAll(r'\(', '').replaceAll(r'\)', '').replaceAll('\$', '');
  final eq = s.indexOf('=');
  if (eq >= 0 && s.substring(0, eq).trim().length <= 3) {
    s = s.substring(eq + 1);
  }
  return s.trim();
}

(List<String>, List<double>) _tableNumbers(DynamicObject o) {
  final labels = <String>[];
  final values = <double>[];
  final rows = o.data['rows'] ?? o.data['cells'];
  if (rows is! List) return (labels, values);
  for (final r in rows) {
    if (r is! List || r.isEmpty) continue;
    // Last numeric cell in the row is the value; first cell is the label.
    double? value;
    for (final c in r.reversed) {
      value = double.tryParse(c.toString().replaceAll(',', ''));
      if (value != null) break;
    }
    if (value == null) continue;
    labels.add(r.first.toString());
    values.add(value);
  }
  return (labels, values);
}
