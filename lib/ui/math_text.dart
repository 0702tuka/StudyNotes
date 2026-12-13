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
        final (body, ni) = _group(input, i);
        i = ni;
        out.write('√(${formatMath(body)})');
      } else if (cmd == 'text' || cmd == 'mathrm') {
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
