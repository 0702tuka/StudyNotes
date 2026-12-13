/// Simple TeX-like math notation rendered as readable Unicode text,
/// fully offline (no packages). Supports \frac{a}{b}, \sqrt{x}, x^2,
/// x_{n+1}, greek letters and common symbols.
library;

const _greek = <String, String>{
  'alpha': 'α',
  'beta': 'β',
  'gamma': 'γ',
  'delta': 'δ',
  'epsilon': 'ε',
  'theta': 'θ',
  'lambda': 'λ',
  'mu': 'μ',
  'pi': 'π',
  'rho': 'ρ',
  'sigma': 'σ',
  'tau': 'τ',
  'phi': 'φ',
  'omega': 'ω',
  'Delta': 'Δ',
  'Sigma': 'Σ',
  'Omega': 'Ω',
  'infty': '∞',
  'times': '×',
  'div': '÷',
  'pm': '±',
  'leq': '≤',
  'geq': '≥',
  'neq': '≠',
  'approx': '≈',
  'rightarrow': '→',
  'leftarrow': '←',
  'cdot': '·',
  'degree': '°',
  'angle': '∠',
  'triangle': '△',
  'perp': '⊥',
  'parallel': '∥',
  'sum': 'Σ',
  'prod': 'Π',
  'int': '∫',
  'partial': '∂',
  'nabla': '∇',
  'in': '∈',
  'notin': '∉',
  'cup': '∪',
  'cap': '∩',
  'emptyset': '∅',
  'therefore': '∴',
  'because': '∵',
  'propto': '∝',
  'sim': '∼',
  'forall': '∀',
  'exists': '∃',
  'Rightarrow': '⇒',
  'Leftrightarrow': '⇔',
  'implies': '⇒',
  'equiv': '≡',
  'cong': '≅',
  'le': '≤',
  'ge': '≥',
  'ne': '≠',
  'to': '→',
  'gets': '←',
  'mapsto': '↦',
  'ldots': '…',
  'cdots': '⋯',
  'prime': '′',
  'circ': '∘',
  'bullet': '•',
  'star': '★',
  'nparallel': '∦',
  'measuredangle': '∡',
  'sphericalangle': '∢',
  'Gamma': 'Γ',
  'Theta': 'Θ',
  'Lambda': 'Λ',
  'Xi': 'Ξ',
  'Pi': 'Π',
  'Phi': 'Φ',
  'Psi': 'Ψ',
  'psi': 'ψ',
  'xi': 'ξ',
  'zeta': 'ζ',
  'eta': 'η',
  'kappa': 'κ',
  'nu': 'ν',
  'omicron': 'ο',
  'upsilon': 'υ',
  'chi': 'χ',
  'varepsilon': 'ε',
  'varphi': 'φ',
  'varnothing': '∅',
  'subset': '⊂',
  'supset': '⊃',
  'subseteq': '⊆',
  'supseteq': '⊇',
  'setminus': '∖',
  'land': '∧',
  'lor': '∨',
  'neg': '¬',
  'oplus': '⊕',
  'otimes': '⊗',
  'odot': '⊙',
};

const _super = <String, String>{
  '0': '⁰',
  '1': '¹',
  '2': '²',
  '3': '³',
  '4': '⁴',
  '5': '⁵',
  '6': '⁶',
  '7': '⁷',
  '8': '⁸',
  '9': '⁹',
  '+': '⁺',
  '-': '⁻',
  '=': '⁼',
  '(': '⁽',
  ')': '⁾',
  'n': 'ⁿ',
  'x': 'ˣ',
  'i': 'ⁱ',
};
const _sub = <String, String>{
  '0': '₀',
  '1': '₁',
  '2': '₂',
  '3': '₃',
  '4': '₄',
  '5': '₅',
  '6': '₆',
  '7': '₇',
  '8': '₈',
  '9': '₉',
  '+': '₊',
  '-': '₋',
  '=': '₌',
  '(': '₍',
  ')': '₎',
  'n': 'ₙ',
  'x': 'ₓ',
  'i': 'ᵢ',
  'a': 'ₐ',
  'e': 'ₑ',
  'o': 'ₒ',
};

String _mapScript(String s, Map<String, String> table) =>
    s.split('').map((c) => table[c] ?? c).join();

/// Read a {...} group or a single character starting at [i].
(String, int) _group(String s, int i) {
  if (i >= s.length) return ('', i);
  if (s[i] != '{') return (s[i], i + 1);
  var depth = 0;
  for (var j = i; j < s.length; j++) {
    if (s[j] == '{') depth++;
    if (s[j] == '}') {
      depth--;
      if (depth == 0) return (s.substring(i + 1, j), j + 1);
    }
  }
  return (s.substring(i + 1), s.length);
}

/// Convert TeX-like input to a readable Unicode string.
/// e.g. `\frac{-b \pm \sqrt{b^2-4ac}}{2a}` -> `(-b ± √(b²-4ac))⁄(2a)`.
const _functions = {
  'sin',
  'cos',
  'tan',
  'sec',
  'csc',
  'cot',
  'arcsin',
  'arccos',
  'arctan',
  'sinh',
  'cosh',
  'tanh',
  'log',
  'ln',
  'exp',
  'lim',
  'max',
  'min',
  'det',
  'gcd',
  'lcm',
  'deg',
  'arg',
  'dim',
  'ker',
  'sup',
  'inf',
  'mod',
};

String formatMath(String input) {
  final out = StringBuffer();
  var i = 0;
  while (i < input.length) {
    final c = input[i];
    if (c == r'\') {
      final m = RegExp(r'\\([A-Za-z]+)').matchAsPrefix(input, i);
      if (m == null) {
        i++;
        continue;
      }
      final cmd = m.group(1)!;
      i = m.end;
      if (cmd == 'frac' || cmd == 'dfrac' || cmd == 'tfrac') {
        final (num, ni) = _group(input, i);
        final (den, di) = _group(input, ni);
        i = di;
        out.write('(${formatMath(num)})⁄(${formatMath(den)})');
      } else if (cmd == 'sqrt') {
        var root = '';
        if (i < input.length && input[i] == '[') {
          final end = input.indexOf(']', i);
          if (end > i) {
            root = _mapScript(input.substring(i + 1, end), _super);
            i = end + 1;
          }
        }
        final (body, ni) = _group(input, i);
        i = ni;
        out.write('$root√(${formatMath(body)})');
      } else if (cmd == 'binom') {
        final (n, ni) = _group(input, i);
        final (k, ki) = _group(input, ni);
        i = ki;
        out.write('C(${formatMath(n)}, ${formatMath(k)})');
      } else if (cmd == 'vec' || cmd == 'overrightarrow') {
        final (body, ni) = _group(input, i);
        i = ni;
        out.write('${formatMath(body)}\u20D7');
      } else if (cmd == 'hat') {
        final (body, ni) = _group(input, i);
        i = ni;
        out.write('${formatMath(body)}\u0302');
      } else if (cmd == 'bar' || cmd == 'overline') {
        final (body, ni) = _group(input, i);
        i = ni;
        out.write(formatMath(body).split('').map((c) => '$c\u0305').join());
      } else if (cmd == 'underline') {
        final (body, ni) = _group(input, i);
        i = ni;
        out.write(formatMath(body).split('').map((c) => '$c\u0332').join());
      } else if (cmd == 'abs') {
        final (body, ni) = _group(input, i);
        i = ni;
        out.write('|${formatMath(body)}|');
      } else if (cmd == 'begin') {
        final (env, ni) = _group(input, i);
        final endTag = '\\end{$env}';
        final end = input.indexOf(endTag, ni);
        final body = end < 0 ? input.substring(ni) : input.substring(ni, end);
        i = end < 0 ? input.length : end + endTag.length;
        out.write(_formatEnvironment(env, body));
      } else if (cmd == 'left' || cmd == 'right') {
        // \left( \right) etc: emit the delimiter itself.
        if (i < input.length) {
          final d = input[i];
          i++;
          out.write(d == '.' ? '' : d);
        }
      } else if (_functions.contains(cmd)) {
        out.write(cmd);
      } else if (cmd == 'text' ||
          cmd == 'mathrm' ||
          cmd == 'mathbf' ||
          cmd == 'mathbb' ||
          cmd == 'mathcal') {
        final (body, ni) = _group(input, i);
        i = ni;
        out.write(body);
      } else {
        out.write(_greek[cmd] ?? cmd);
      }
    } else if (c == '^' || c == '_') {
      final (body, ni) = _group(input, i + 1);
      i = ni;
      out.write(_mapScript(formatMath(body), c == '^' ? _super : _sub));
    } else if (c == '{' || c == '}') {
      i++;
    } else if (c == '*') {
      out.write('×');
      i++;
    } else {
      out.write(c);
      i++;
    }
  }
  return out.toString();
}

/// \begin{matrix|pmatrix|bmatrix|cases|array} ... \end{...}
/// Rows separated by \\, cells by &. Rendered as bracketed multi-line
/// text so it stays editable as plain TeX-like source.
String _formatEnvironment(String env, String body) {
  final rows = body
      .split(r'\\')
      .map((row) => row.split('&').map((c) => formatMath(c.trim())).toList())
      .where((row) => row.any((c) => c.isNotEmpty))
      .toList();
  if (rows.isEmpty) return '';
  final lines = [for (final row in rows) row.join('  ')];
  if (env == 'cases') {
    return lines.map((l) => '⎧ $l').join('\n');
  }
  final (open, close) = switch (env) {
    'pmatrix' => ('(', ')'),
    'bmatrix' => ('[', ']'),
    'Bmatrix' => ('{', '}'),
    'vmatrix' => ('|', '|'),
    _ => ('', ''),
  };
  if (open.isEmpty) return lines.join('\n');
  if (lines.length == 1) return '$open${lines.first}$close';
  return [
    for (var i = 0; i < lines.length; i++)
      '${i == 0
              ? '⎡'
              : i == lines.length - 1
              ? '⎣'
              : '⎢'} ${lines[i]} '
          '${i == 0
              ? '⎤'
              : i == lines.length - 1
              ? '⎦'
              : '⎥'}',
  ].join('\n');
}
