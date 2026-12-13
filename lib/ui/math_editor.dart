import 'package:flutter/material.dart';

import 'math_text.dart';

/// Math editor: TeX-like input with a dedicated symbol keyboard and a
/// live Unicode preview. The stored value is the TeX-like source, so
/// the placed math object stays re-editable.
Future<String?> showMathEditor(BuildContext context, {String initial = ''}) {
  return showDialog<String>(
    context: context,
    builder: (ctx) => _MathEditorDialog(initial: initial),
  );
}

class _Key {
  const _Key(this.label, this.insert);
  final String label;

  /// Text inserted at the cursor; '□' marks where the cursor lands
  /// (the placeholder itself is not inserted).
  final String insert;
}

const _categories = <String, List<_Key>>{
  '基本': [
    _Key('＋', '+'),
    _Key('－', '-'),
    _Key('×', r'\times '),
    _Key('÷', r'\div '),
    _Key('＝', '='),
    _Key('≠', r'\neq '),
    _Key('≤', r'\leq '),
    _Key('≥', r'\geq '),
    _Key('±', r'\pm '),
    _Key('（ ）', r'\left(□\right)'),
    _Key('| |', r'\abs{□}'),
    _Key('x²', '^{2}'),
    _Key('xⁿ', '^{□}'),
    _Key('xₙ', '_{□}'),
    _Key('→', r'\to '),
    _Key('⇒', r'\Rightarrow '),
    _Key('∞', r'\infty '),
    _Key('°', r'^{\circ}'),
    _Key('∠', r'\angle '),
    _Key('△', r'\triangle '),
    _Key('⊥', r'\perp '),
    _Key('∥', r'\parallel '),
    _Key('≅', r'\cong '),
    _Key('∼', r'\sim '),
    _Key('∴', r'\therefore '),
    _Key('∵', r'\because '),
  ],
  '分数・根号': [
    _Key('分数', r'\frac{□}{}'),
    _Key('帯分数', r'1\frac{□}{}'),
    _Key('√', r'\sqrt{□}'),
    _Key('ⁿ√', r'\sqrt[□]{}'),
    _Key('二項係数', r'\binom{□}{}'),
    _Key('絶対値', r'\abs{□}'),
    _Key('上線', r'\overline{□}'),
    _Key('ベクトル', r'\vec{□}'),
    _Key('ハット', r'\hat{□}'),
    _Key('バー', r'\bar{□}'),
  ],
  '関数・解析': [
    _Key('sin', r'\sin '),
    _Key('cos', r'\cos '),
    _Key('tan', r'\tan '),
    _Key('log', r'\log_{□} '),
    _Key('ln', r'\ln '),
    _Key('exp', r'\exp '),
    _Key('lim', r'\lim_{x \to □} '),
    _Key('微分', r'\frac{d}{dx}'),
    _Key('偏微分', r'\partial '),
    _Key('∫', r'\int_{□}^{} '),
    _Key('Σ', r'\sum_{□}^{} '),
    _Key('Π', r'\prod_{□}^{} '),
    _Key('max', r'\max '),
    _Key('min', r'\min '),
  ],
  '行列・連立': [
    _Key('行列', '\\begin{pmatrix} □ &  \\\\  &  \\end{pmatrix}'),
    _Key('[行列]', '\\begin{bmatrix} □ &  \\\\  &  \\end{bmatrix}'),
    _Key('連立方程式', '\\begin{cases} □ \\\\  \\end{cases}'),
    _Key('行列式', '\\begin{vmatrix} □ &  \\\\  &  \\end{vmatrix}'),
  ],
  'ギリシャ': [
    _Key('α', r'\alpha '),
    _Key('β', r'\beta '),
    _Key('γ', r'\gamma '),
    _Key('δ', r'\delta '),
    _Key('ε', r'\epsilon '),
    _Key('θ', r'\theta '),
    _Key('λ', r'\lambda '),
    _Key('μ', r'\mu '),
    _Key('π', r'\pi '),
    _Key('ρ', r'\rho '),
    _Key('σ', r'\sigma '),
    _Key('τ', r'\tau '),
    _Key('φ', r'\phi '),
    _Key('ω', r'\omega '),
    _Key('Δ', r'\Delta '),
    _Key('Σ', r'\Sigma '),
    _Key('Ω', r'\Omega '),
    _Key('Φ', r'\Phi '),
  ],
  '集合・論理': [
    _Key('∈', r'\in '),
    _Key('∉', r'\notin '),
    _Key('⊂', r'\subset '),
    _Key('⊆', r'\subseteq '),
    _Key('∪', r'\cup '),
    _Key('∩', r'\cap '),
    _Key('∅', r'\emptyset '),
    _Key('∀', r'\forall '),
    _Key('∃', r'\exists '),
    _Key('∧', r'\land '),
    _Key('∨', r'\lor '),
    _Key('¬', r'\neg '),
    _Key('⇔', r'\Leftrightarrow '),
    _Key('≡', r'\equiv '),
  ],
};

class _MathEditorDialog extends StatefulWidget {
  const _MathEditorDialog({required this.initial});
  final String initial;
  @override
  State<_MathEditorDialog> createState() => _MathEditorDialogState();
}

class _MathEditorDialogState extends State<_MathEditorDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );
  String _category = '基本';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _insert(String template) {
    final sel = _controller.selection;
    final text = _controller.text;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final marker = template.indexOf('□');
    final insert = template.replaceAll('□', '');
    final newText = text.replaceRange(start, end, insert);
    final cursor = marker >= 0 ? start + marker : start + insert.length;
    setState(() {
      _controller.value = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(offset: cursor),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final preview = formatMath(_controller.text);
    return AlertDialog(
      title: const Text('数式エディター'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer
                      .withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  preview.isEmpty ? 'プレビュー' : preview,
                  style: TextStyle(
                    fontSize: 22,
                    color: preview.isEmpty ? Theme.of(context).hintColor : null,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _controller,
                autofocus: true,
                minLines: 1,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'LaTeX風入力（例: \\frac{-b \\pm \\sqrt{b^2-4ac}}{2a}）',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                children: [
                  for (final cat in _categories.keys)
                    ChoiceChip(
                      label: Text(cat),
                      selected: _category == cat,
                      onSelected: (_) => setState(() => _category = cat),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final key in _categories[_category]!)
                    OutlinedButton(
                      onPressed: () => _insert(key.insert),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(key.label),
                    ),
                ],
              ),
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
          onPressed: () => Navigator.pop(context, _controller.text.trim()),
          child: const Text('配置'),
        ),
      ],
    );
  }
}
