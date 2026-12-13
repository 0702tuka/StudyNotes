/// Math calculator screen backed by `services/math_calc.dart`:
/// exact fractions, expansion/factorisation, equations, calculus,
/// trig/log and statistics — all with working steps (途中式).
library;

import 'package:flutter/material.dart';

import '../services/math_calc.dart';

enum MathCalcMode {
  exact('分数計算', '1/2+1/3', '分数・小数の正確な計算（約分・通分つき）'),
  decimalFraction('小数⇔分数', '0.(3)', '0.75 / 0.(3) / 3/4 の変換'),
  sqrt('平方根の簡約', '72', '√72 = 6√2 のように簡約'),
  expand('展開', '(x+2)(x-3)', '多項式の展開'),
  factor('因数分解', 'x^2-5x+6', '2次までの因数分解'),
  equation('方程式', 'x^2-5x+6=0', '一次・二次方程式'),
  simultaneous('連立方程式', '2x+3y=7\nx-y=1', '2式を改行で区切る'),
  derivative('微分', 'x^3-2x+1', '多項式の微分'),
  integral('積分', '3x^2+2x', '多項式の積分（下限・上限で定積分）'),
  trigLog('三角・対数', 'sin(pi/6)', 'sin/cos/tan/log/ln（特殊角は正確な値）'),
  stats('統計', '10, 20, 20, 30, 40', '平均・中央値・分散など');

  const MathCalcMode(this.label, this.example, this.hint);
  final String label;
  final String example;
  final String hint;
}

class MathCalcScreen extends StatefulWidget {
  const MathCalcScreen({super.key, this.initialMode = MathCalcMode.exact});
  final MathCalcMode initialMode;

  @override
  State<MathCalcScreen> createState() => _MathCalcScreenState();
}

class _MathCalcScreenState extends State<MathCalcScreen> {
  late MathCalcMode _mode;
  final _input = TextEditingController();
  final _from = TextEditingController();
  final _to = TextEditingController();
  CalcResult? _result;
  String? _error;
  final List<(MathCalcMode, String, String)> _history = [];

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _input.text = _mode.example;
  }

  @override
  void dispose() {
    _input.dispose();
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  void _setMode(MathCalcMode mode) {
    setState(() {
      _mode = mode;
      _input.text = mode.example;
      _result = null;
      _error = null;
    });
  }

  void _run() {
    try {
      final result = switch (_mode) {
        MathCalcMode.exact => calculateExact(_input.text),
        MathCalcMode.decimalFraction => convertDecimalFraction(_input.text),
        MathCalcMode.sqrt => simplifySqrtCalc(_input.text),
        MathCalcMode.expand => expandCalc(_input.text),
        MathCalcMode.factor => factorCalc(_input.text),
        MathCalcMode.equation => solveEquation(_input.text),
        MathCalcMode.simultaneous => solveSimultaneous(_input.text),
        MathCalcMode.derivative => derivativeCalc(_input.text),
        MathCalcMode.integral => integralCalc(
          _input.text,
          from: _from.text,
          to: _to.text,
        ),
        MathCalcMode.trigLog => trigLogCalc(_input.text),
        MathCalcMode.stats => statsCalc(_input.text),
      };
      setState(() {
        _result = result;
        _error = null;
        _history.insert(0, (_mode, _input.text, result.answer));
      });
    } on FormatException catch (e) {
      setState(() {
        _result = null;
        _error = e.message;
      });
    }
  }

  void _insert(String text) {
    final sel = _input.selection;
    final value = _input.text;
    final start = sel.isValid ? sel.start : value.length;
    final end = sel.isValid ? sel.end : value.length;
    _input.text = value.replaceRange(start, end, text);
    _input.selection = TextSelection.collapsed(offset: start + text.length);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('数式計算')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final m in MathCalcMode.values)
                ChoiceChip(
                  label: Text(m.label),
                  selected: _mode == m,
                  onSelected: (_) => _setMode(m),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(_mode.hint, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          TextField(
            controller: _input,
            decoration: InputDecoration(
              labelText: _mode.label,
              border: const OutlineInputBorder(),
              errorText: _error,
            ),
            maxLines: _mode == MathCalcMode.simultaneous ? 3 : 1,
            onSubmitted: (_) => _run(),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 4,
            children: [
              for (final key in [
                'x',
                'y',
                '^2',
                '^',
                '(',
                ')',
                '/',
                'sqrt(',
                'pi',
                'sin(',
                'cos(',
                'tan(',
                'log(',
                'ln(',
                '=',
              ])
                OutlinedButton(
                  onPressed: () => _insert(key),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 36),
                  ),
                  child: Text(key),
                ),
            ],
          ),
          if (_mode == MathCalcMode.integral)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _from,
                      decoration: const InputDecoration(
                        labelText: '下限（定積分）',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _to,
                      decoration: const InputDecoration(
                        labelText: '上限（定積分）',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          FilledButton.icon(
            icon: const Icon(Icons.calculate),
            label: const Text('計算する'),
            onPressed: _run,
          ),
          if (_result != null) ...[
            const SizedBox(height: 16),
            Card(
              color: scheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _result!.title,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    SelectableText(
                      _result!.answer,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ],
                ),
              ),
            ),
            if (_result!.steps.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('途中式', style: Theme.of(context).textTheme.titleSmall),
              for (final step in _result!.steps)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: SelectableText(step),
                ),
            ],
          ],
          if (_history.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text('履歴', style: Theme.of(context).textTheme.titleSmall),
            for (final h in _history.take(10))
              ListTile(
                dense: true,
                title: Text('${h.$1.label}: ${h.$2.replaceAll('\n', ' / ')}'),
                subtitle: Text('= ${h.$3}'),
                onTap: () => setState(() {
                  _mode = h.$1;
                  _input.text = h.$2;
                }),
              ),
          ],
        ],
      ),
    );
  }
}
