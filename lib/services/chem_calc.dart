/// Chemistry calculations: formula parsing (parentheses, hydrates),
/// molar mass, amount/mass/particle/gas-volume/concentration
/// conversions, reaction balancing by exact rational linear algebra,
/// and unit conversion. Every result carries its formula and the
/// working steps (途中式) for study use. Fully offline.
library;

import '../data/elements.dart';

class ChemResult {
  const ChemResult(this.title, this.value, this.unit, this.steps);
  final String title;
  final double value;
  final String unit;
  final List<String> steps;
  String get display => '${_fmt(value)} $unit';
}

String _fmt(double v) {
  if (v == 0) return '0';
  final a = v.abs();
  if (a >= 1e7 || a < 1e-4) {
    final exp = (a.log10floor());
    final mantissa = v / _pow10(exp);
    return '${mantissa.toStringAsFixed(3)}×10${_sup(exp)}';
  }
  var s = v.toStringAsFixed(4);
  s = s.replaceAll(RegExp(r'\.?0+$'), '');
  return s;
}

extension on double {
  int log10floor() {
    var e = 0;
    var v = this;
    while (v >= 10) {
      v /= 10;
      e++;
    }
    while (v < 1) {
      v *= 10;
      e--;
    }
    return e;
  }
}

double _pow10(int e) {
  var r = 1.0;
  for (var i = 0; i < e.abs(); i++) {
    r *= 10;
  }
  return e >= 0 ? r : 1 / r;
}

String _sup(int n) {
  const digits = '⁰¹²³⁴⁵⁶⁷⁸⁹';
  final sign = n < 0 ? '⁻' : '';
  return sign + '${n.abs()}'.split('').map((c) => digits[int.parse(c)]).join();
}

String _sub(int n) {
  const digits = '₀₁₂₃₄₅₆₇₈₉';
  return '$n'.split('').map((c) => digits[int.parse(c)]).join();
}

// ---- Formula parsing ---------------------------------------------------

/// Parse a chemical formula into element -> atom count.
/// Supports nested parentheses/brackets and hydrates:
/// 'Ca(OH)2', 'CuSO4·5H2O' (also 'CuSO4.5H2O', 'CuSO4*5H2O'),
/// leading coefficients ('2H2O'), and subscript digits ('H₂O').
/// Throws [FormatException] with a Japanese message on bad input.
Map<String, int> parseFormula(String input) {
  var s = input.trim().replaceAll(' ', '').replaceAll('　', '');
  if (s.isEmpty) throw const FormatException('化学式を入力してください');
  // Normalise subscript digits to plain digits.
  const subs = '₀₁₂₃₄₅₆₇₈₉';
  s = s.split('').map((c) {
    final i = subs.indexOf(c);
    return i >= 0 ? '$i' : c;
  }).join();

  final total = <String, int>{};
  // Hydrate parts separated by · . * (dot not inside a number).
  final parts = s.split(RegExp(r'[·・\*]'));
  for (var part in parts) {
    if (part.isEmpty) throw FormatException('化学式の書き方が正しくありません: $input');
    // A '.' separator only when followed by a digit+element, e.g. CuSO4.5H2O.
    // Handled by re-splitting below if present.
    final subParts = _splitDotHydrate(part);
    for (final sp in subParts) {
      _parsePart(sp, total, input);
    }
  }
  if (total.isEmpty) throw FormatException('元素が見つかりません: $input');
  return total;
}

List<String> _splitDotHydrate(String part) {
  // Split on '.' that is preceded by a digit/letter/')' and followed
  // by a digit then an uppercase letter (hydrate coefficient).
  final out = <String>[];
  var start = 0;
  for (var i = 1; i < part.length - 2; i++) {
    if (part[i] == '.' && _isDigit(part[i + 1]) && _isUpper(part[i + 2])) {
      out.add(part.substring(start, i));
      start = i + 1;
    }
  }
  out.add(part.substring(start));
  return out;
}

bool _isDigit(String c) => c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57;
bool _isUpper(String c) => c.codeUnitAt(0) >= 65 && c.codeUnitAt(0) <= 90;
bool _isLower(String c) => c.codeUnitAt(0) >= 97 && c.codeUnitAt(0) <= 122;

void _parsePart(String part, Map<String, int> total, String original) {
  var i = 0;
  var coefficient = 1;
  final coeffStart = i;
  while (i < part.length && _isDigit(part[i])) {
    i++;
  }
  if (i > coeffStart) {
    coefficient = int.parse(part.substring(coeffStart, i));
    if (coefficient <= 0) {
      throw FormatException('係数は1以上にしてください: $original');
    }
  }
  final counts = <String, int>{};
  i = _parseGroup(part, i, counts, original);
  if (i != part.length) {
    throw FormatException('化学式の書き方が正しくありません: $original');
  }
  counts.forEach((sym, n) {
    total[sym] = (total[sym] ?? 0) + n * coefficient;
  });
}

/// Parse a sequence of elements/groups until ')' ']' or end.
/// Returns the index of the terminator (or end).
int _parseGroup(String s, int i, Map<String, int> counts, String original) {
  var sawAny = false;
  while (i < s.length) {
    final c = s[i];
    if (c == ')' || c == ']') break;
    if (c == '(' || c == '[') {
      final close = c == '(' ? ')' : ']';
      final inner = <String, int>{};
      final end = _parseGroup(s, i + 1, inner, original);
      if (end >= s.length || s[end] != close) {
        throw FormatException('括弧が閉じていません: $original');
      }
      var j = end + 1;
      final numStart = j;
      while (j < s.length && _isDigit(s[j])) {
        j++;
      }
      final mult = j > numStart ? int.parse(s.substring(numStart, j)) : 1;
      inner.forEach((sym, n) {
        counts[sym] = (counts[sym] ?? 0) + n * mult;
      });
      i = j;
      sawAny = true;
    } else if (_isUpper(c)) {
      var sym = c;
      if (i + 1 < s.length && _isLower(s[i + 1])) {
        sym += s[i + 1];
      }
      if (!elementBySymbol.containsKey(sym)) {
        // Try single letter (e.g. 'CO' is C + O, not cobalt).
        if (sym.length == 2 && elementBySymbol.containsKey(c)) {
          sym = c;
        } else {
          throw FormatException('元素記号「$sym」が見つかりません');
        }
      }
      var j = i + sym.length;
      final numStart = j;
      while (j < s.length && _isDigit(s[j])) {
        j++;
      }
      final n = j > numStart ? int.parse(s.substring(numStart, j)) : 1;
      counts[sym] = (counts[sym] ?? 0) + n;
      i = j;
      sawAny = true;
    } else {
      throw FormatException('化学式の書き方が正しくありません: $original');
    }
  }
  if (!sawAny) throw FormatException('化学式が空です: $original');
  return i;
}

/// 'H2O' -> 'H₂O' for display.
String formulaWithSubscripts(String input) {
  return input.split('').map((c) {
    return _isDigit(c) ? _sub(int.parse(c)) : c;
  }).join();
}

/// Molar mass (分子量・式量) in g/mol, with the breakdown steps.
ChemResult molarMass(String formula) {
  final counts = parseFormula(formula);
  var total = 0.0;
  final terms = <String>[];
  // Keep first-appearance order of the formula.
  for (final entry in counts.entries) {
    final e = elementBySymbol[entry.key]!;
    final sub = e.atomicWeight * entry.value;
    total += sub;
    terms.add(
      entry.value == 1
          ? '${entry.key} ${_fmt(e.atomicWeight)}'
          : '${entry.key} ${_fmt(e.atomicWeight)}×${entry.value}',
    );
  }
  return ChemResult('分子量・式量（モル質量）', total, 'g/mol', [
    '各元素の原子量 × 原子数の合計',
    terms.join(' + '),
    '= ${_fmt(total)} g/mol',
  ]);
}

const double avogadro = 6.02214076e23;

/// Standard molar volume of an ideal gas at STP (0℃, 1 atm): 22.4 L/mol.
const double molarVolumeStp = 22.4;

ChemResult amountFromMass(String formula, double massG) {
  final m = molarMass(formula).value;
  final n = massG / m;
  return ChemResult('物質量', n, 'mol', [
    '物質量 n = 質量 m ÷ モル質量 M',
    'M = ${_fmt(m)} g/mol',
    'n = ${_fmt(massG)} ÷ ${_fmt(m)} = ${_fmt(n)} mol',
  ]);
}

ChemResult massFromAmount(String formula, double amountMol) {
  final m = molarMass(formula).value;
  final mass = amountMol * m;
  return ChemResult('質量', mass, 'g', [
    '質量 m = 物質量 n × モル質量 M',
    'M = ${_fmt(m)} g/mol',
    'm = ${_fmt(amountMol)} × ${_fmt(m)} = ${_fmt(mass)} g',
  ]);
}

ChemResult particlesFromAmount(double amountMol) {
  final n = amountMol * avogadro;
  return ChemResult('粒子数', n, '個', [
    '粒子数 N = 物質量 n × アボガドロ定数 N_A',
    'N = ${_fmt(amountMol)} × 6.022×10²³ = ${_fmt(n)} 個',
  ]);
}

ChemResult amountFromParticles(double particles) {
  final n = particles / avogadro;
  return ChemResult('物質量', n, 'mol', [
    '物質量 n = 粒子数 N ÷ アボガドロ定数 N_A',
    'n = ${_fmt(particles)} ÷ 6.022×10²³ = ${_fmt(n)} mol',
  ]);
}

ChemResult gasVolumeStp(double amountMol) {
  final v = amountMol * molarVolumeStp;
  return ChemResult('気体の体積（標準状態）', v, 'L', [
    '標準状態（0℃, 1.013×10⁵ Pa）では気体1 mol = 22.4 L',
    'V = ${_fmt(amountMol)} × 22.4 = ${_fmt(v)} L',
  ]);
}

ChemResult amountFromGasVolumeStp(double volumeL) {
  final n = volumeL / molarVolumeStp;
  return ChemResult('物質量', n, 'mol', [
    '標準状態（0℃, 1.013×10⁵ Pa）では気体1 mol = 22.4 L',
    'n = ${_fmt(volumeL)} ÷ 22.4 = ${_fmt(n)} mol',
  ]);
}

/// Molar concentration c = n / V. Volume given in mL.
ChemResult molarConcentration(double amountMol, double volumeMl) {
  if (volumeMl <= 0) throw const FormatException('体積は0より大きくしてください');
  final vL = volumeMl / 1000;
  final c = amountMol / vL;
  return ChemResult('モル濃度', c, 'mol/L', [
    'モル濃度 c = 物質量 n ÷ 溶液の体積 V',
    'V = ${_fmt(volumeMl)} mL = ${_fmt(vL)} L',
    'c = ${_fmt(amountMol)} ÷ ${_fmt(vL)} = ${_fmt(c)} mol/L',
  ]);
}

/// Amount needed to make [volumeMl] of [concentration] mol/L solution.
ChemResult amountForSolution(double concentration, double volumeMl) {
  final vL = volumeMl / 1000;
  final n = concentration * vL;
  return ChemResult('必要な物質量', n, 'mol', [
    '物質量 n = モル濃度 c × 体積 V',
    'n = ${_fmt(concentration)} × ${_fmt(vL)} = ${_fmt(n)} mol',
  ]);
}

// ---- Reaction balancing ------------------------------------------------

class BalancedEquation {
  const BalancedEquation(
    this.reactants,
    this.products,
    this.coefficients,
    this.steps,
  );
  final List<String> reactants;
  final List<String> products;

  /// Coefficients aligned with reactants + products.
  final List<int> coefficients;
  final List<String> steps;

  String get display {
    String side(List<String> formulas, int offset) {
      final parts = <String>[];
      for (var i = 0; i < formulas.length; i++) {
        final c = coefficients[offset + i];
        parts.add('${c == 1 ? '' : c}${formulaWithSubscripts(formulas[i])}');
      }
      return parts.join(' + ');
    }

    return '${side(reactants, 0)} → ${side(products, reactants.length)}';
  }
}

/// Balance 'CH4 + O2 -> CO2 + H2O' (also '=' or '→') to smallest
/// positive integer coefficients, by exact rational Gaussian
/// elimination on the element-count matrix.
BalancedEquation balanceEquation(String input) {
  final normalized = input.replaceAll('→', '->').replaceAll('＝', '=');
  final sides = normalized.split(RegExp(r'->|='));
  if (sides.length != 2) {
    throw const FormatException('「反応物 -> 生成物」の形で入力してください');
  }
  List<String> splitSide(String s) => s
      .split('+')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .map(_stripCoefficient)
      .toList();
  final reactants = splitSide(sides[0]);
  final products = splitSide(sides[1]);
  if (reactants.isEmpty || products.isEmpty) {
    throw const FormatException('反応物と生成物の両方を入力してください');
  }
  final formulas = [...reactants, ...products];
  final parsed = formulas.map(parseFormula).toList();
  final elements = <String>{};
  for (final p in parsed) {
    elements.addAll(p.keys);
  }
  final elementList = elements.toList();
  // Matrix rows = elements, cols = species; products negated.
  final rows = elementList.length;
  final cols = formulas.length;
  final matrix = List.generate(rows, (r) {
    return List.generate(cols, (c) {
      final count = parsed[c][elementList[r]] ?? 0;
      return _Fraction.fromInt(c < reactants.length ? count : -count);
    });
  });

  final solution = _nullSpaceVector(matrix, rows, cols);
  if (solution == null) {
    throw const FormatException('係数を決められませんでした。化学式を確認してください');
  }
  // Scale fractions to smallest positive integers.
  var lcm = 1;
  for (final f in solution) {
    lcm = _lcm(lcm, f.denominator);
  }
  var ints = solution.map((f) => f.numerator * (lcm ~/ f.denominator)).toList();
  if (ints.every((v) => v <= 0)) {
    ints = ints.map((v) => -v).toList();
  }
  if (ints.any((v) => v <= 0)) {
    throw const FormatException('正の係数で釣り合いません。反応式を確認してください');
  }
  var g = 0;
  for (final v in ints) {
    g = _gcd(g, v);
  }
  if (g > 1) ints = ints.map((v) => v ~/ g).toList();

  final steps = <String>[
    '各元素の原子数が両辺で等しくなる係数を連立方程式で解く',
    for (final el in elementList)
      '$el: 左 ${_sideCount(parsed, reactants.length, el, ints, true)} 個 = 右 ${_sideCount(parsed, reactants.length, el, ints, false)} 個',
  ];
  return BalancedEquation(reactants, products, ints, steps);
}

int _sideCount(
  List<Map<String, int>> parsed,
  int reactantCount,
  String element,
  List<int> coefficients,
  bool left,
) {
  var sum = 0;
  for (var i = 0; i < parsed.length; i++) {
    if ((i < reactantCount) == left) {
      sum += (parsed[i][element] ?? 0) * coefficients[i];
    }
  }
  return sum;
}

String _stripCoefficient(String formula) {
  var i = 0;
  while (i < formula.length && _isDigit(formula[i])) {
    i++;
  }
  return formula.substring(i);
}

int _gcd(int a, int b) {
  a = a.abs();
  b = b.abs();
  while (b != 0) {
    final t = a % b;
    a = b;
    b = t;
  }
  return a;
}

int _lcm(int a, int b) => a ~/ _gcd(a, b) * b;

class _Fraction {
  const _Fraction(this.numerator, this.denominator);
  factory _Fraction.fromInt(int v) => _Fraction(v, 1);
  final int numerator;
  final int denominator;
  bool get isZero => numerator == 0;
  _Fraction operator +(_Fraction o) => _reduce(
    numerator * o.denominator + o.numerator * denominator,
    denominator * o.denominator,
  );
  _Fraction operator -(_Fraction o) => _reduce(
    numerator * o.denominator - o.numerator * denominator,
    denominator * o.denominator,
  );
  _Fraction operator *(_Fraction o) =>
      _reduce(numerator * o.numerator, denominator * o.denominator);
  _Fraction operator /(_Fraction o) =>
      _reduce(numerator * o.denominator, denominator * o.numerator);
  static _Fraction _reduce(int n, int d) {
    if (n == 0) return const _Fraction(0, 1);
    if (d < 0) {
      n = -n;
      d = -d;
    }
    final g = _gcd(n, d);
    return _Fraction(n ~/ g, d ~/ g);
  }
}

/// One non-trivial solution of A x = 0 with exactly one free variable,
/// or null when the system is under/over-determined for balancing.
List<_Fraction>? _nullSpaceVector(List<List<_Fraction>> a, int rows, int cols) {
  final m = a.map((r) => List<_Fraction>.from(r)).toList();
  final pivotColOfRow = <int>[];
  var row = 0;
  for (var col = 0; col < cols && row < rows; col++) {
    var pivot = -1;
    for (var r = row; r < rows; r++) {
      if (!m[r][col].isZero) {
        pivot = r;
        break;
      }
    }
    if (pivot < 0) continue;
    final tmp = m[row];
    m[row] = m[pivot];
    m[pivot] = tmp;
    final pivotValue = m[row][col];
    for (var c = col; c < cols; c++) {
      m[row][c] = m[row][c] / pivotValue;
    }
    for (var r = 0; r < rows; r++) {
      if (r != row && !m[r][col].isZero) {
        final factor = m[r][col];
        for (var c = col; c < cols; c++) {
          m[r][c] = m[r][c] - factor * m[row][c];
        }
      }
    }
    pivotColOfRow.add(col);
    row++;
  }
  final pivotCols = pivotColOfRow.toSet();
  final freeCols = [
    for (var c = 0; c < cols; c++)
      if (!pivotCols.contains(c)) c,
  ];
  if (freeCols.length != 1) return null;
  final free = freeCols.single;
  final x = List<_Fraction>.filled(cols, const _Fraction(0, 1));
  x[free] = const _Fraction(1, 1);
  for (var r = 0; r < pivotColOfRow.length; r++) {
    final col = pivotColOfRow[r];
    x[col] = const _Fraction(0, 1) - m[r][free];
  }
  return x;
}

// ---- Unit conversion ----------------------------------------------------

/// Supported unit groups: factor to the base unit of each group.
const Map<String, Map<String, double>> unitGroups = {
  '質量': {'mg': 0.001, 'g': 1, 'kg': 1000, 't': 1e6},
  '体積': {'mL': 0.001, 'cm³': 0.001, 'L': 1, 'm³': 1000},
  '長さ': {'mm': 0.001, 'cm': 0.01, 'm': 1, 'km': 1000},
  '物質量': {'mmol': 0.001, 'mol': 1, 'kmol': 1000},
  '濃度': {'mmol/L': 0.001, 'mol/L': 1},
  '圧力': {'Pa': 1, 'hPa': 100, 'kPa': 1000, 'atm': 101325},
};

ChemResult convertUnit(double value, String from, String to) {
  for (final group in unitGroups.values) {
    if (group.containsKey(from) && group.containsKey(to)) {
      final result = value * group[from]! / group[to]!;
      return ChemResult('単位換算', result, to, [
        '1 $from = ${_fmt(group[from]! / group[to]!)} $to',
        '${_fmt(value)} $from = ${_fmt(result)} $to',
      ]);
    }
  }
  throw FormatException('「$from」から「$to」へは換算できません');
}

// ---- Ions ---------------------------------------------------------------

class IonInfo {
  const IonInfo(this.formula, this.nameJa, this.charge);
  final String formula;
  final String nameJa;
  final int charge;

  /// Display form with superscript charge, e.g. Ca²⁺, SO₄²⁻.
  String get display {
    final base = formulaWithSubscripts(formula);
    final magnitude = charge.abs() == 1 ? '' : _sup(charge.abs());
    return '$base$magnitude${charge > 0 ? '⁺' : '⁻'}';
  }
}

const List<IonInfo> commonIons = [
  IonInfo('H', '水素イオン', 1),
  IonInfo('Na', 'ナトリウムイオン', 1),
  IonInfo('K', 'カリウムイオン', 1),
  IonInfo('Ag', '銀イオン', 1),
  IonInfo('NH4', 'アンモニウムイオン', 1),
  IonInfo('Mg', 'マグネシウムイオン', 2),
  IonInfo('Ca', 'カルシウムイオン', 2),
  IonInfo('Ba', 'バリウムイオン', 2),
  IonInfo('Zn', '亜鉛イオン', 2),
  IonInfo('Cu', '銅(II)イオン', 2),
  IonInfo('Fe', '鉄(II)イオン', 2),
  IonInfo('Fe', '鉄(III)イオン', 3),
  IonInfo('Al', 'アルミニウムイオン', 3),
  IonInfo('Cl', '塩化物イオン', -1),
  IonInfo('Br', '臭化物イオン', -1),
  IonInfo('I', 'ヨウ化物イオン', -1),
  IonInfo('OH', '水酸化物イオン', -1),
  IonInfo('NO3', '硝酸イオン', -1),
  IonInfo('CH3COO', '酢酸イオン', -1),
  IonInfo('O', '酸化物イオン', -2),
  IonInfo('S', '硫化物イオン', -2),
  IonInfo('SO4', '硫酸イオン', -2),
  IonInfo('CO3', '炭酸イオン', -2),
  IonInfo('PO4', 'リン酸イオン', -3),
];
