import 'package:flutter/material.dart';

/// Evaluate an arithmetic expression: + - * / , parentheses, decimals,
/// unary minus, and postfix % (50% = 0.5). × ÷ − are accepted too.
/// Throws [FormatException] with a Japanese message on bad input.
double evaluateExpression(String input) {
  final src = input
      .replaceAll('×', '*')
      .replaceAll('÷', '/')
      .replaceAll('−', '-')
      .replaceAll(',', '')
      .replaceAll(' ', '');
  if (src.isEmpty) throw const FormatException('式が空です');
  final parser = _Parser(src);
  final value = parser.parseExpr();
  if (!parser.atEnd) throw const FormatException('式が正しくありません');
  if (value.isNaN || value.isInfinite) {
    throw const FormatException('計算できませんでした');
  }
  return value;
}

class _Parser {
  _Parser(this.src);
  final String src;
  int pos = 0;

  bool get atEnd => pos >= src.length;
  String? get _peek => atEnd ? null : src[pos];

  double parseExpr() {
    var v = _parseTerm();
    while (_peek == '+' || _peek == '-') {
      final op = src[pos++];
      final rhs = _parseTerm();
      v = op == '+' ? v + rhs : v - rhs;
    }
    return v;
  }

  double _parseTerm() {
    var v = _parseFactor();
    while (_peek == '*' || _peek == '/') {
      final op = src[pos++];
      final rhs = _parseFactor();
      if (op == '/') {
        if (rhs == 0) throw const FormatException('0で割れません');
        v /= rhs;
      } else {
        v *= rhs;
      }
    }
    return v;
  }

  double _parseFactor() {
    if (_peek == '-') {
      pos++;
      return -_parseFactor();
    }
    if (_peek == '+') {
      pos++;
      return _parseFactor();
    }
    var v = _parsePrimary();
    while (_peek == '%') {
      pos++;
      v /= 100;
    }
    return v;
  }

  double _parsePrimary() {
    if (_peek == '(') {
      pos++;
      final v = parseExpr();
      if (_peek != ')') throw const FormatException('括弧が閉じていません');
      pos++;
      return v;
    }
    final start = pos;
    var dot = false;
    while (!atEnd) {
      final c = src[pos];
      if (c == '.') {
        if (dot) break;
        dot = true;
        pos++;
      } else if (c.codeUnitAt(0) >= 0x30 && c.codeUnitAt(0) <= 0x39) {
        pos++;
      } else {
        break;
      }
    }
    if (start == pos) throw const FormatException('数字がありません');
    final v = double.tryParse(src.substring(start, pos));
    if (v == null) throw const FormatException('数字が正しくありません');
    return v;
  }
}

/// Human-friendly result: 3.0 -> "3", 0.30000000004 -> "0.3".
String formatCalcResult(double v) {
  if (v == 0) return '0';
  var s = v.toStringAsFixed(10);
  if (s.contains('.')) {
    s = s.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
  }
  if (s.length > 16) s = v.toStringAsPrecision(12);
  return s;
}

/// Calculator dialog. Returns "式 = 答え" when the user chooses to paste
/// the result onto the page, otherwise null.
Future<String?> showCalculatorDialog(BuildContext context) {
  return showDialog<String>(
    context: context,
    builder: (_) => const _CalculatorDialog(),
  );
}

class _CalculatorDialog extends StatelessWidget {
  const _CalculatorDialog();
  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('計算機'),
      content: SizedBox(
        width: 340,
        child: CalculatorView(onPaste: (text) => Navigator.pop(context, text)),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('閉じる'),
        ),
      ],
    );
  }
}

/// Calculator body without a dialog, so it can live inside a floating
/// tool window on the note screen. [onPaste] receives "式 = 答え".
class CalculatorView extends StatefulWidget {
  const CalculatorView({super.key, this.onPaste});
  final ValueChanged<String>? onPaste;
  @override
  State<CalculatorView> createState() => _CalculatorViewState();
}

class _CalculatorViewState extends State<CalculatorView> {
  String _expr = '';
  String? _result;
  String? _error;
  final List<String> _history = [];

  void _press(String key) {
    setState(() {
      _error = null;
      switch (key) {
        case 'C':
          _expr = '';
          _result = null;
        case '⌫':
          if (_expr.isNotEmpty) _expr = _expr.substring(0, _expr.length - 1);
          _result = null;
        case '=':
          _calculate();
        default:
          // After a result, typing a digit starts fresh; an operator
          // continues from the answer.
          if (_result != null && RegExp(r'[0-9.（(]').hasMatch(key)) {
            _expr = key;
          } else if (_result != null) {
            _expr = '$_result$key';
          } else {
            _expr += key;
          }
          _result = null;
      }
    });
  }

  void _calculate() {
    if (_expr.trim().isEmpty) return;
    try {
      final value = evaluateExpression(_expr);
      final answer = formatCalcResult(value);
      _history.insert(0, '$_expr = $answer');
      _result = answer;
    } on FormatException catch (e) {
      _error = e.message;
      _result = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget btn(String label, {bool accent = false, bool wide = false}) {
      return Expanded(
        flex: wide ? 2 : 1,
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: FilledButton.tonal(
            style: FilledButton.styleFrom(
              backgroundColor: accent ? scheme.primary : null,
              foregroundColor: accent ? scheme.onPrimary : null,
              padding: const EdgeInsets.symmetric(vertical: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: () => _press(label),
            child: Text(label, style: const TextStyle(fontSize: 17)),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  _expr.isEmpty ? '0' : _expr,
                  style: const TextStyle(fontSize: 24),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (_error != null)
                  Text(
                    _error!,
                    style: TextStyle(color: scheme.error, fontSize: 13),
                  )
                else if (_result != null)
                  Text(
                    '= $_result',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: scheme.primary,
                    ),
                  ),
              ],
            ),
          ),
          if (_history.isNotEmpty) ...[
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 84),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final h in _history.take(6))
                    InkWell(
                      onTap: () => setState(() {
                        _expr = h.split(' = ').first;
                        _result = null;
                        _error = null;
                      }),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text(
                          h,
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(children: [btn('C'), btn('('), btn(')'), btn('%'), btn('⌫')]),
          Row(children: [btn('7'), btn('8'), btn('9'), btn('÷')]),
          Row(children: [btn('4'), btn('5'), btn('6'), btn('×')]),
          Row(children: [btn('1'), btn('2'), btn('3'), btn('-')]),
          Row(children: [btn('0', wide: true), btn('.'), btn('+')]),
          Row(children: [btn('=', accent: true)]),
          if (widget.onPaste != null) ...[
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _result == null
                  ? null
                  : () => widget.onPaste!('$_expr = $_result'),
              icon: const Icon(Icons.content_paste, size: 18),
              label: const Text('ページに貼る'),
            ),
          ],
        ],
      ),
    );
  }
}
