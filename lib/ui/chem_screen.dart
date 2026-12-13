/// Chemistry calculator screen backed by `services/chem_calc.dart`:
/// molar mass, amount/mass/particle/gas/concentration conversions,
/// reaction balancing, unit conversion, ion formulas and electron
/// configurations — all with formulas and working steps.
library;

import 'package:flutter/material.dart';

import '../data/elements.dart';
import '../services/chem_calc.dart';

enum ChemMode {
  molarMass('分子量・式量', 'Ca(OH)2'),
  amountMass('物質量⇔質量', 'H2O'),
  particles('粒子数', ''),
  gas('気体体積(STP)', ''),
  concentration('モル濃度', ''),
  balance('反応式の係数', 'CH4 + O2 -> CO2 + H2O'),
  units('単位換算', ''),
  ions('イオン式・電子配置', 'Fe');

  const ChemMode(this.label, this.example);
  final String label;
  final String example;
}

class ChemScreen extends StatefulWidget {
  const ChemScreen({super.key, this.initialMode = ChemMode.molarMass});
  final ChemMode initialMode;

  @override
  State<ChemScreen> createState() => _ChemScreenState();
}

class _ChemScreenState extends State<ChemScreen> {
  late ChemMode _mode;
  final _formula = TextEditingController();
  final _value = TextEditingController(text: '18');
  final _value2 = TextEditingController(text: '500');
  bool _reverse = false;
  String _unitFrom = 'g';
  String _unitTo = 'kg';
  ChemResult? _result;
  BalancedEquation? _balanced;
  String? _error;
  String? _info;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _formula.text = _mode.example;
  }

  @override
  void dispose() {
    _formula.dispose();
    _value.dispose();
    _value2.dispose();
    super.dispose();
  }

  void _setMode(ChemMode mode) {
    setState(() {
      _mode = mode;
      _formula.text = mode.example;
      _result = null;
      _balanced = null;
      _error = null;
      _info = null;
      _reverse = false;
    });
  }

  double _num(TextEditingController c, String label) {
    final v = double.tryParse(c.text.trim());
    if (v == null) throw FormatException('$label に数値を入力してください');
    return v;
  }

  void _run() {
    setState(() {
      _result = null;
      _balanced = null;
      _error = null;
      _info = null;
    });
    try {
      switch (_mode) {
        case ChemMode.molarMass:
          _result = molarMass(_formula.text);
        case ChemMode.amountMass:
          final v = _num(_value, _reverse ? '物質量' : '質量');
          _result = _reverse
              ? massFromAmount(_formula.text, v)
              : amountFromMass(_formula.text, v);
        case ChemMode.particles:
          final v = _num(_value, _reverse ? '粒子数' : '物質量');
          _result = _reverse ? amountFromParticles(v) : particlesFromAmount(v);
        case ChemMode.gas:
          final v = _num(_value, _reverse ? '体積' : '物質量');
          _result = _reverse ? amountFromGasVolumeStp(v) : gasVolumeStp(v);
        case ChemMode.concentration:
          final a = _num(_value, _reverse ? 'モル濃度' : '物質量');
          final vol = _num(_value2, '溶液の体積');
          _result = _reverse
              ? amountForSolution(a, vol)
              : molarConcentration(a, vol);
        case ChemMode.balance:
          _balanced = balanceEquation(_formula.text);
        case ChemMode.units:
          _result = convertUnit(_num(_value, '値'), _unitFrom, _unitTo);
        case ChemMode.ions:
          _info = _ionInfo(_formula.text.trim());
      }
    } on FormatException catch (e) {
      _error = e.message;
    }
    setState(() {});
  }

  String _ionInfo(String input) {
    final bySymbol = elementBySymbol[input];
    final z = int.tryParse(input);
    final element = bySymbol ?? (z != null ? elementByNumber(z) : null);
    final lines = <String>[];
    if (element != null) {
      lines.add(
        '${element.symbol} ${element.nameJa}（原子番号 ${element.atomicNumber}）',
      );
      lines.add('電子配置: ${element.electronConfiguration}');
      lines.add(
        '電子殻（K, L, M…）: ${shellElectrons(element.atomicNumber).join(', ')}',
      );
    }
    final ions = commonIons.where((i) => i.formula == input).toList();
    if (ions.isNotEmpty) {
      lines.add(
        'イオン式: ${ions.map((i) => '${i.display}（${i.nameJa}）').join('、')}',
      );
    }
    if (lines.isEmpty) {
      throw const FormatException('元素記号（例: Fe）か原子番号を入力してください');
    }
    return lines.join('\n');
  }

  void _insert(String text) {
    final sel = _formula.selection;
    final current = _formula.text;
    final start = sel.start >= 0 ? sel.start : current.length;
    final end = sel.end >= 0 ? sel.end : current.length;
    _formula.text = current.replaceRange(start, end, text);
    _formula.selection = TextSelection.collapsed(offset: start + text.length);
    setState(() {});
  }

  Widget _formulaEditor(String label) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _formula,
          decoration: InputDecoration(
            labelText: label,
            hintText: '例: H2O、Ca(OH)2、CuSO4·5H2O',
            border: const OutlineInputBorder(),
          ),
          onChanged: (_) => setState(() {}),
        ),
        if (_formula.text.trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '表示: ${formulaWithSubscripts(_formula.text.trim())}',
              style: const TextStyle(fontSize: 18),
            ),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            for (final token in const [
              'H',
              'C',
              'N',
              'O',
              'Na',
              'Mg',
              'Al',
              'Si',
              'P',
              'S',
              'Cl',
              'K',
              'Ca',
              'Fe',
              'Cu',
              'Zn',
              'Ag',
              '(',
              ')',
              '·',
              '+',
              '->',
              '2',
              '3',
              '4',
            ])
              ActionChip(
                label: Text(token),
                visualDensity: VisualDensity.compact,
                onPressed: () => _insert(token == '->' ? ' -> ' : token),
              ),
          ],
        ),
      ],
    );
  }

  Widget _numberField(TextEditingController c, String label) {
    return TextField(
      controller: c,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
    );
  }

  List<Widget> _inputs() {
    switch (_mode) {
      case ChemMode.molarMass:
        return [_formulaEditor('化学式')];
      case ChemMode.amountMass:
        return [
          _formulaEditor('化学式'),
          const SizedBox(height: 12),
          _numberField(_value, _reverse ? '物質量 [mol]' : '質量 [g]'),
          SwitchListTile(
            title: const Text('物質量 → 質量 に切り替え'),
            value: _reverse,
            onChanged: (v) => setState(() => _reverse = v),
            contentPadding: EdgeInsets.zero,
          ),
        ];
      case ChemMode.particles:
        return [
          _numberField(_value, _reverse ? '粒子数 [個]' : '物質量 [mol]'),
          SwitchListTile(
            title: const Text('粒子数 → 物質量 に切り替え'),
            value: _reverse,
            onChanged: (v) => setState(() => _reverse = v),
            contentPadding: EdgeInsets.zero,
          ),
          const Text('アボガドロ定数 N_A = 6.022×10²³ /mol'),
        ];
      case ChemMode.gas:
        return [
          _numberField(_value, _reverse ? '体積 [L]' : '物質量 [mol]'),
          SwitchListTile(
            title: const Text('体積 → 物質量 に切り替え'),
            value: _reverse,
            onChanged: (v) => setState(() => _reverse = v),
            contentPadding: EdgeInsets.zero,
          ),
          const Text('標準状態（0℃、1.013×10⁵ Pa）で気体 1 mol = 22.4 L'),
        ];
      case ChemMode.concentration:
        return [
          _numberField(_value, _reverse ? 'モル濃度 [mol/L]' : '物質量 [mol]'),
          const SizedBox(height: 12),
          _numberField(_value2, '溶液の体積 [mL]'),
          SwitchListTile(
            title: const Text('濃度と体積 → 必要な物質量 に切り替え'),
            value: _reverse,
            onChanged: (v) => setState(() => _reverse = v),
            contentPadding: EdgeInsets.zero,
          ),
        ];
      case ChemMode.balance:
        return [
          _formulaEditor('反応式（係数は自動で付けます）'),
          const Text('例: CH4 + O2 -> CO2 + H2O、C3H8 + O2 -> CO2 + H2O'),
        ];
      case ChemMode.units:
        final allUnits = [for (final g in unitGroups.values) ...g.keys];
        return [
          _numberField(_value, '値'),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _unitFrom,
                  decoration: const InputDecoration(
                    labelText: '変換元',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final u in allUnits)
                      DropdownMenuItem(value: u, child: Text(u)),
                  ],
                  onChanged: (v) => setState(() => _unitFrom = v!),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Icon(Icons.arrow_forward),
              ),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _unitTo,
                  decoration: const InputDecoration(
                    labelText: '変換先',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final u in allUnits)
                      DropdownMenuItem(value: u, child: Text(u)),
                  ],
                  onChanged: (v) => setState(() => _unitTo = v!),
                ),
              ),
            ],
          ),
          const Text('質量・体積・長さ・物質量・濃度・圧力の同じ種類同士で換算できます'),
        ];
      case ChemMode.ions:
        return [
          _formulaEditor('元素記号または原子番号'),
          const SizedBox(height: 12),
          const Text('主なイオン（タップで表示）'),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final ion in commonIons)
                ActionChip(
                  label: Text(ion.display),
                  onPressed: () => setState(() {
                    _info =
                        '${ion.display}（${ion.nameJa}）電荷 ${ion.charge > 0 ? '+' : ''}${ion.charge}';
                    _error = null;
                  }),
                ),
            ],
          ),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('化学計算')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final mode in ChemMode.values)
                ChoiceChip(
                  label: Text(mode.label),
                  selected: _mode == mode,
                  onSelected: (_) => _setMode(mode),
                ),
            ],
          ),
          const SizedBox(height: 16),
          ..._inputs(),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _run,
            icon: const Icon(Icons.calculate_outlined),
            label: const Text('計算する'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 16),
            Text(_error!, style: const TextStyle(color: Colors.red)),
          ],
          if (_result != null) ...[
            const SizedBox(height: 20),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_result!.title),
                    Text(
                      _result!.display,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const Divider(),
                    const Text('公式と途中式'),
                    for (final step in _result!.steps) Text(step),
                  ],
                ),
              ),
            ),
          ],
          if (_balanced != null) ...[
            const SizedBox(height: 20),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('係数を付けた反応式'),
                    Text(
                      _balanced!.display,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const Divider(),
                    for (final step in _balanced!.steps) Text(step),
                  ],
                ),
              ),
            ),
          ],
          if (_info != null) ...[
            const SizedBox(height: 20),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SelectableText(
                  _info!,
                  style: const TextStyle(fontSize: 16, height: 1.6),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
