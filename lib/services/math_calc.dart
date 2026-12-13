/// Pure-Dart mathematics engine for StudyNotes (offline, no dependencies).
///
/// Provides:
/// * [Rational] — exact fraction arithmetic on [BigInt].
/// * [ExprNode] / [parseExpr] — expression parser shared by the graph tool
///   and the calculator (x, y, parameters a/b/c/r…, sin/cos/tan/log/ln/
///   sqrt/abs/exp, `^`, constants pi/e, implicit multiplication like `2x`).
/// * [Polynomial] — exact rational-coefficient polynomials (expand, factor
///   up to quadratics, differentiate, integrate).
/// * Equation solvers (linear / quadratic / simultaneous), square-root
///   simplification, decimal⇔fraction conversion and statistics helpers.
/// * [CalcResult] — answer plus human-readable working steps (途中式).
library;

import 'dart:math' as math;

// ---------------------------------------------------------------------------
// Rational numbers (exact fractions)
// ---------------------------------------------------------------------------

BigInt _gcd(BigInt a, BigInt b) {
  a = a.abs();
  b = b.abs();
  while (b != BigInt.zero) {
    final t = a % b;
    a = b;
    b = t;
  }
  return a;
}

/// An exact rational number, always stored reduced with denominator > 0.
class Rational implements Comparable<Rational> {
  Rational(BigInt numerator, [BigInt? denominator])
    : numerator = _norm(numerator, denominator ?? BigInt.one).$1,
      denominator = _norm(numerator, denominator ?? BigInt.one).$2;

  factory Rational.fromInt(int v) => Rational(BigInt.from(v));

  /// Parses `3`, `-2/5`, `1.25`, `0.(3)` (repeating decimal), `1 1/2` is not
  /// supported; use `3/2`.
  factory Rational.parse(String s) {
    var t = s.trim().replaceAll('−', '-').replaceAll(' ', '');
    if (t.isEmpty) throw const FormatException('数が空です');
    final rep = RegExp(r'^(-?)(\d*)\.(\d*)\((\d+)\)$').firstMatch(t);
    if (rep != null) {
      final sign = rep.group(1) == '-' ? -1 : 1;
      final intPart = rep.group(2)!.isEmpty ? '0' : rep.group(2)!;
      final nonRep = rep.group(3)!;
      final repPart = rep.group(4)!;
      // value = intPart.nonRep(rep) = A + (B-A)/ (10^(n+m)-10^n) style formula
      final a = BigInt.parse(intPart + nonRep);
      final b = BigInt.parse(intPart + nonRep + repPart);
      final den =
          BigInt.from(10).pow(nonRep.length + repPart.length) -
          BigInt.from(10).pow(nonRep.length);
      return Rational(BigInt.from(sign) * (b - a), den);
    }
    if (t.contains('/')) {
      final parts = t.split('/');
      if (parts.length != 2) throw FormatException('分数の形式が正しくありません: $s');
      final n = Rational.parse(parts[0]);
      final d = Rational.parse(parts[1]);
      if (d.isZero) throw const FormatException('分母が0です');
      return n / d;
    }
    if (t.contains('.')) {
      final neg = t.startsWith('-');
      if (neg) t = t.substring(1);
      final parts = t.split('.');
      if (parts.length != 2) throw FormatException('小数の形式が正しくありません: $s');
      final intPart = parts[0].isEmpty ? '0' : parts[0];
      final frac = parts[1];
      if (!RegExp(r'^\d+$').hasMatch(intPart) ||
          (frac.isNotEmpty && !RegExp(r'^\d+$').hasMatch(frac))) {
        throw FormatException('数の形式が正しくありません: $s');
      }
      final den = BigInt.from(10).pow(frac.length);
      var num =
          BigInt.parse(intPart) * den +
          (frac.isEmpty ? BigInt.zero : BigInt.parse(frac));
      if (neg) num = -num;
      return Rational(num, den);
    }
    final v = BigInt.tryParse(t);
    if (v == null) throw FormatException('数の形式が正しくありません: $s');
    return Rational(v);
  }

  static (BigInt, BigInt) _norm(BigInt n, BigInt d) {
    if (d == BigInt.zero) throw const FormatException('分母が0です');
    if (d < BigInt.zero) {
      n = -n;
      d = -d;
    }
    if (n == BigInt.zero) return (BigInt.zero, BigInt.one);
    final g = _gcd(n, d);
    return (n ~/ g, d ~/ g);
  }

  final BigInt numerator;
  final BigInt denominator;

  static final Rational zero = Rational.fromInt(0);
  static final Rational one = Rational.fromInt(1);

  bool get isZero => numerator == BigInt.zero;
  bool get isInteger => denominator == BigInt.one;
  int get sign => numerator.sign;
  double toDouble() => numerator.toDouble() / denominator.toDouble();

  Rational operator +(Rational o) => Rational(
    numerator * o.denominator + o.numerator * denominator,
    denominator * o.denominator,
  );
  Rational operator -(Rational o) => Rational(
    numerator * o.denominator - o.numerator * denominator,
    denominator * o.denominator,
  );
  Rational operator *(Rational o) =>
      Rational(numerator * o.numerator, denominator * o.denominator);
  Rational operator /(Rational o) {
    if (o.isZero) throw const FormatException('0で割れません');
    return Rational(numerator * o.denominator, denominator * o.numerator);
  }

  Rational operator -() => Rational(-numerator, denominator);
  Rational abs() => Rational(numerator.abs(), denominator);

  Rational pow(int e) {
    if (e == 0) return Rational.one;
    if (e < 0) {
      if (isZero) throw const FormatException('0の負の累乗は定義されません');
      return Rational(denominator.pow(-e), numerator.pow(-e));
    }
    return Rational(numerator.pow(e), denominator.pow(e));
  }

  @override
  int compareTo(Rational o) =>
      (numerator * o.denominator).compareTo(o.numerator * denominator);

  @override
  bool operator ==(Object other) =>
      other is Rational &&
      numerator == other.numerator &&
      denominator == other.denominator;

  @override
  int get hashCode => Object.hash(numerator, denominator);

  /// `3`, `-2/5`.
  @override
  String toString() => isInteger ? '$numerator' : '$numerator/$denominator';

  /// Decimal expansion; repeating part in parentheses, e.g. `0.(3)`.
  String toDecimalString({int maxDigits = 12}) {
    if (isInteger) return '$numerator';
    final neg = numerator < BigInt.zero;
    var rem = numerator.abs() % denominator;
    final intPart = numerator.abs() ~/ denominator;
    final digits = <int>[];
    final seen = <BigInt, int>{};
    int? repeatStart;
    while (rem != BigInt.zero && digits.length < maxDigits) {
      if (seen.containsKey(rem)) {
        repeatStart = seen[rem];
        break;
      }
      seen[rem] = digits.length;
      rem *= BigInt.from(10);
      digits.add((rem ~/ denominator).toInt());
      rem %= denominator;
    }
    final buf = StringBuffer(neg ? '-' : '')
      ..write(intPart)
      ..write('.');
    for (var i = 0; i < digits.length; i++) {
      if (i == repeatStart) buf.write('(');
      buf.write(digits[i]);
    }
    if (repeatStart != null) buf.write(')');
    if (rem != BigInt.zero && repeatStart == null) buf.write('…');
    return buf.toString();
  }
}

/// Common denominator (通分) of [values] as a positive integer.
BigInt commonDenominator(List<Rational> values) {
  var l = BigInt.one;
  for (final v in values) {
    l = l * v.denominator ~/ _gcd(l, v.denominator);
  }
  return l;
}

// ---------------------------------------------------------------------------
// Expression parser (shared by graph + calculator)
// ---------------------------------------------------------------------------

sealed class ExprNode {
  double eval(Map<String, double> vars);
  Set<String> get variables;
  String describe();
}

class NumNode extends ExprNode {
  NumNode(this.value, [this.rational]);
  final double value;
  final Rational? rational;
  @override
  double eval(Map<String, double> vars) => value;
  @override
  Set<String> get variables => const {};
  @override
  String describe() => rational?.toString() ?? formatNumber(value);
}

class VarNode extends ExprNode {
  VarNode(this.name);
  final String name;
  @override
  double eval(Map<String, double> vars) {
    final v = vars[name];
    if (v == null) throw FormatException('変数 $name の値が決まっていません');
    return v;
  }

  @override
  Set<String> get variables => {name};
  @override
  String describe() => name;
}

class NegNode extends ExprNode {
  NegNode(this.child);
  final ExprNode child;
  @override
  double eval(Map<String, double> vars) => -child.eval(vars);
  @override
  Set<String> get variables => child.variables;
  @override
  String describe() => '-(${child.describe()})';
}

class BinNode extends ExprNode {
  BinNode(this.op, this.left, this.right);
  final String op; // + - * / ^
  final ExprNode left;
  final ExprNode right;
  @override
  double eval(Map<String, double> vars) {
    final a = left.eval(vars);
    final b = right.eval(vars);
    return switch (op) {
      '+' => a + b,
      '-' => a - b,
      '*' => a * b,
      '/' => a / b,
      '^' => math.pow(a, b).toDouble(),
      _ => double.nan,
    };
  }

  @override
  Set<String> get variables => {...left.variables, ...right.variables};
  @override
  String describe() => '(${left.describe()}$op${right.describe()})';
}

class FuncNode extends ExprNode {
  FuncNode(this.name, this.arg);
  final String name;
  final ExprNode arg;
  static const supported = {
    'sin',
    'cos',
    'tan',
    'asin',
    'acos',
    'atan',
    'log',
    'ln',
    'sqrt',
    'abs',
    'exp',
  };
  @override
  double eval(Map<String, double> vars) {
    final v = arg.eval(vars);
    return switch (name) {
      'sin' => math.sin(v),
      'cos' => math.cos(v),
      'tan' => math.tan(v),
      'asin' => math.asin(v),
      'acos' => math.acos(v),
      'atan' => math.atan(v),
      'log' => math.log(v) / math.ln10,
      'ln' => math.log(v),
      'sqrt' => v < 0 ? double.nan : math.sqrt(v),
      'abs' => v.abs(),
      'exp' => math.exp(v),
      _ => double.nan,
    };
  }

  @override
  Set<String> get variables => arg.variables;
  @override
  String describe() => '$name(${arg.describe()})';
}

/// Normalises full-width / typographic symbols in user input.
String normalizeExpr(String input) {
  var s = input.trim();
  const map = {
    '×': '*',
    '÷': '/',
    '−': '-',
    '－': '-',
    '＋': '+',
    '＊': '*',
    '／': '/',
    '（': '(',
    '）': ')',
    'ｘ': 'x',
    'ｙ': 'y',
    'π': 'pi',
    '√': 'sqrt',
    '²': '^2',
    '³': '^3',
    '⁴': '^4',
    '，': ',',
    '　': ' ',
  };
  map.forEach((k, v) => s = s.replaceAll(k, v));
  return s.replaceAll(' ', '').replaceAll('{', '(').replaceAll('}', ')');
}

/// Parses an expression such as `a*x^2+b*x+c`, `2sin(x)`, `1/(x-1)`,
/// `sqrt(x^2+y^2)`. Implicit multiplication is supported (`2x`, `(x+1)(x-1)`,
/// `xy`). Constants: `pi`, `e`. Throws [FormatException] (Japanese message).
ExprNode parseExpr(String input) {
  final src = normalizeExpr(input);
  if (src.isEmpty) throw const FormatException('式が空です');
  final p = _ExprParser(src);
  final node = p.parseAdd();
  if (!p.atEnd) {
    throw FormatException('式の「${src.substring(p.pos)}」の部分が解釈できません');
  }
  return node;
}

class _ExprParser {
  _ExprParser(this.src);
  final String src;
  int pos = 0;
  bool get atEnd => pos >= src.length;
  String? get _peek => atEnd ? null : src[pos];

  ExprNode parseAdd() {
    var v = _parseMul();
    while (_peek == '+' || _peek == '-') {
      final op = src[pos++];
      v = BinNode(op, v, _parseMul());
    }
    return v;
  }

  ExprNode _parseMul() {
    var v = _parseUnary();
    while (true) {
      final c = _peek;
      if (c == '*' || c == '/') {
        pos++;
        v = BinNode(c!, v, _parseUnary());
      } else if (c != null && (c == '(' || _isLetter(c) || _isDigit(c))) {
        // Implicit multiplication: 2x, 2(x+1), (x+1)(x-1), xy, 2sin(x)
        v = BinNode('*', v, _parseUnary());
      } else {
        break;
      }
    }
    return v;
  }

  ExprNode _parseUnary() {
    if (_peek == '-') {
      pos++;
      return NegNode(_parseUnary());
    }
    if (_peek == '+') {
      pos++;
      return _parseUnary();
    }
    return _parsePower();
  }

  ExprNode _parsePower() {
    final base = _parsePrimary();
    if (_peek == '^') {
      pos++;
      return BinNode('^', base, _parseUnary()); // right-associative
    }
    return base;
  }

  ExprNode _parsePrimary() {
    final c = _peek;
    if (c == null) throw const FormatException('式が途中で終わっています');
    if (c == '(') {
      pos++;
      final v = parseAdd();
      if (_peek != ')') throw const FormatException('閉じ括弧 ) がありません');
      pos++;
      return v;
    }
    if (_isDigit(c) || c == '.') {
      final start = pos;
      while (!atEnd && (_isDigit(src[pos]) || src[pos] == '.')) {
        pos++;
      }
      final text = src.substring(start, pos);
      final value = double.tryParse(text);
      if (value == null) throw FormatException('数「$text」が正しくありません');
      Rational? r;
      try {
        r = Rational.parse(text);
      } on FormatException {
        r = null;
      }
      return NumNode(value, r);
    }
    if (_isLetter(c)) {
      final start = pos;
      while (!atEnd && _isLetter(src[pos])) {
        pos++;
      }
      final word = src.substring(start, pos);
      if (FuncNode.supported.contains(word)) {
        if (_peek != '(') throw FormatException('$word の後には ( が必要です');
        pos++;
        final arg = parseAdd();
        if (_peek != ')') throw const FormatException('閉じ括弧 ) がありません');
        pos++;
        return FuncNode(word, arg);
      }
      if (word == 'pi') return NumNode(math.pi);
      if (word == 'e') return NumNode(math.e);
      // sinx / cosx / logx … : function applied to a single variable.
      for (final fn in [
        'asin',
        'acos',
        'atan',
        'sin',
        'cos',
        'tan',
        'log',
        'ln',
        'sqrt',
        'abs',
        'exp',
      ]) {
        if (word.startsWith(fn) && word.length == fn.length + 1) {
          return FuncNode(fn, VarNode(word[word.length - 1]));
        }
      }
      // pix = pi*x, ex = e*x (constants in implicit products).
      if (word.startsWith('pi')) {
        pos = start + 2;
        return NumNode(math.pi);
      }
      if (word.startsWith('e')) {
        pos = start + 1;
        return NumNode(math.e);
      }
      // A run of letters that is not a function is a product of variables,
      // e.g. xy = x*y, abc = a*b*c. Rewind and take one letter at a time so
      // implicit multiplication in _parseMul joins them.
      pos = start + 1;
      return VarNode(src[start]);
    }
    throw FormatException('「$c」は使えません');
  }

  bool _isDigit(String c) => c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57;
  bool _isLetter(String c) {
    final u = c.codeUnitAt(0);
    return (u >= 97 && u <= 122) || (u >= 65 && u <= 90);
  }
}

/// Convenience: evaluate [expr] at x (plus optional parameters).
double evalAt(String expr, double x, [Map<String, double> params = const {}]) =>
    parseExpr(expr).eval({'x': x, ...params});

/// Compact number formatting: integers without `.0`, otherwise trimmed.
String formatNumber(double v, {int digits = 6}) {
  if (v.isNaN) return '定義なし';
  if (v.isInfinite) return v > 0 ? '∞' : '-∞';
  if (v == v.roundToDouble() && v.abs() < 1e15) return '${v.toInt()}';
  var s = v.toStringAsFixed(digits);
  s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  return s;
}

// ---------------------------------------------------------------------------
// Polynomials with exact rational coefficients (ascending order)
// ---------------------------------------------------------------------------

class Polynomial {
  Polynomial(List<Rational> coeffs) : coeffs = _trim(coeffs);
  final List<Rational> coeffs; // coeffs[i] = coefficient of x^i

  static List<Rational> _trim(List<Rational> c) {
    final r = List<Rational>.from(c);
    while (r.length > 1 && r.last.isZero) {
      r.removeLast();
    }
    return r.isEmpty ? [Rational.zero] : r;
  }

  int get degree => coeffs.length - 1;
  bool get isZero => coeffs.every((c) => c.isZero);
  Rational coeff(int i) => i < coeffs.length ? coeffs[i] : Rational.zero;

  Polynomial operator +(Polynomial o) => Polynomial([
    for (var i = 0; i <= math.max(degree, o.degree); i++) coeff(i) + o.coeff(i),
  ]);
  Polynomial operator -(Polynomial o) => Polynomial([
    for (var i = 0; i <= math.max(degree, o.degree); i++) coeff(i) - o.coeff(i),
  ]);
  Polynomial operator -() => Polynomial([for (final c in coeffs) -c]);
  Polynomial operator *(Polynomial o) {
    final r = List<Rational>.filled(degree + o.degree + 1, Rational.zero);
    for (var i = 0; i <= degree; i++) {
      for (var j = 0; j <= o.degree; j++) {
        r[i + j] = r[i + j] + coeffs[i] * o.coeffs[j];
      }
    }
    return Polynomial(r);
  }

  Polynomial scale(Rational k) => Polynomial([for (final c in coeffs) c * k]);

  Polynomial pow(int e) {
    var r = Polynomial([Rational.one]);
    for (var i = 0; i < e; i++) {
      r = r * this;
    }
    return r;
  }

  Rational evalRational(Rational x) {
    var r = Rational.zero;
    for (var i = degree; i >= 0; i--) {
      r = r * x + coeffs[i];
    }
    return r;
  }

  double evalDouble(double x) {
    var r = 0.0;
    for (var i = degree; i >= 0; i--) {
      r = r * x + coeffs[i].toDouble();
    }
    return r;
  }

  Polynomial derivative() => degree == 0
      ? Polynomial([Rational.zero])
      : Polynomial([
          for (var i = 1; i <= degree; i++) coeffs[i] * Rational.fromInt(i),
        ]);

  /// Indefinite integral (constant term 0; callers add +C).
  Polynomial integral() => Polynomial([
    Rational.zero,
    for (var i = 0; i <= degree; i++) coeffs[i] / Rational.fromInt(i + 1),
  ]);

  String describe({String variable = 'x'}) {
    if (isZero) return '0';
    final parts = <String>[];
    for (var i = degree; i >= 0; i--) {
      final c = coeffs[i];
      if (c.isZero) continue;
      final neg = c.sign < 0;
      final a = c.abs();
      String term;
      if (i == 0) {
        term = '$a';
      } else {
        final varPart = i == 1 ? variable : '$variable^$i';
        term = a == Rational.one ? varPart : '$a$varPart';
      }
      if (parts.isEmpty) {
        parts.add(neg ? '-$term' : term);
      } else {
        parts.add(neg ? ' - $term' : ' + $term');
      }
    }
    return parts.join();
  }
}

/// Converts an expression tree to a [Polynomial] in [variable] when possible
/// (other variables must be supplied as exact values in [params]).
/// Returns null when the expression is not a polynomial (sin, 1/x, …).
Polynomial? exprToPolynomial(
  ExprNode node, {
  String variable = 'x',
  Map<String, Rational> params = const {},
}) {
  switch (node) {
    case NumNode n:
      return n.rational == null ? null : Polynomial([n.rational!]);
    case VarNode v:
      if (v.name == variable) {
        return Polynomial([Rational.zero, Rational.one]);
      }
      final p = params[v.name];
      return p == null ? null : Polynomial([p]);
    case NegNode n:
      final c = exprToPolynomial(n.child, variable: variable, params: params);
      return c == null ? null : -c;
    case BinNode b:
      final l = exprToPolynomial(b.left, variable: variable, params: params);
      final r = exprToPolynomial(b.right, variable: variable, params: params);
      if (l == null || r == null) return null;
      switch (b.op) {
        case '+':
          return l + r;
        case '-':
          return l - r;
        case '*':
          return l * r;
        case '/':
          if (r.degree != 0 || r.coeff(0).isZero) return null;
          return l.scale(Rational.one / r.coeff(0));
        case '^':
          if (r.degree != 0 || !r.coeff(0).isInteger) return null;
          final e = r.coeff(0).numerator.toInt();
          if (e < 0 || e > 12) return null;
          return l.pow(e);
      }
      return null;
    case FuncNode _:
      return null;
  }
}

/// Exact rational evaluation of a constant expression; null when the value
/// is not rational (pi, sqrt(2), sin(1), division by zero, …).
Rational? evalRational(ExprNode node) {
  switch (node) {
    case NumNode n:
      return n.rational;
    case VarNode _:
      return null;
    case NegNode n:
      final c = evalRational(n.child);
      return c == null ? null : -c;
    case BinNode b:
      final l = evalRational(b.left);
      final r = evalRational(b.right);
      if (l == null || r == null) return null;
      switch (b.op) {
        case '+':
          return l + r;
        case '-':
          return l - r;
        case '*':
          return l * r;
        case '/':
          return r.isZero ? null : l / r;
        case '^':
          if (!r.isInteger) return null;
          final e = r.numerator.toInt();
          if (e.abs() > 64) return null;
          try {
            return l.pow(e);
          } on FormatException {
            return null;
          }
      }
      return null;
    case FuncNode f:
      if (f.name == 'abs') {
        final a = evalRational(f.arg);
        return a?.abs();
      }
      if (f.name == 'sqrt') {
        final a = evalRational(f.arg);
        if (a == null || a.sign < 0) return null;
        final sn = _intSqrt(a.numerator);
        final sd = _intSqrt(a.denominator);
        if (sn == null || sd == null) return null;
        return Rational(sn, sd);
      }
      return null;
  }
}

BigInt? _intSqrt(BigInt n) {
  if (n < BigInt.zero) return null;
  var r = BigInt.from(math.sqrt(n.toDouble()).floor());
  while ((r + BigInt.one) * (r + BigInt.one) <= n) {
    r += BigInt.one;
  }
  while (r * r > n) {
    r -= BigInt.one;
  }
  return r * r == n ? r : null;
}

/// Simplifies √n to k√m form. Returns (k, m); m == 1 means a perfect square.
(int, int) simplifySqrt(int n) {
  if (n < 0) throw const FormatException('負の数の平方根は実数ではありません');
  var k = 1;
  var m = n;
  for (var p = 2; p * p <= m; p++) {
    while (m % (p * p) == 0) {
      m ~/= p * p;
      k *= p;
    }
  }
  return (k, m);
}

String describeSqrt(int n) {
  final (k, m) = simplifySqrt(n);
  if (m == 1) return '$k';
  return k == 1 ? '√$m' : '$k√$m';
}

// ---------------------------------------------------------------------------
// Calculation results with working steps
// ---------------------------------------------------------------------------

class CalcResult {
  const CalcResult({
    required this.title,
    required this.answer,
    this.steps = const [],
  });
  final String title;
  final String answer;
  final List<String> steps;
}

/// Exact fraction arithmetic for a constant expression, e.g. `1/2+1/3`.
/// Falls back to a decimal answer (with a note) when not rational.
CalcResult calculateExact(String input) {
  final node = parseExpr(input);
  final exact = evalRational(node);
  if (exact != null) {
    final steps = <String>['式: ${normalizeExpr(input)}'];
    // Show 通分 when the top level adds/subtracts fractions.
    final fracs = <Rational>[];
    void collect(ExprNode n) {
      if (n is BinNode && (n.op == '+' || n.op == '-')) {
        collect(n.left);
        collect(n.right);
      } else {
        final v = evalRational(n);
        if (v != null && !v.isInteger) fracs.add(v);
      }
    }

    collect(node);
    if (fracs.length >= 2) {
      final lcd = commonDenominator(fracs);
      steps.add('通分: 分母を $lcd にそろえる');
      steps.add(
        fracs
            .map((f) => '$f = ${f.numerator * (lcd ~/ f.denominator)}/$lcd')
            .join(', '),
      );
    }
    steps.add('約分して $exact');
    if (!exact.isInteger) {
      steps.add('小数では ${exact.toDecimalString()}');
    }
    return CalcResult(title: '計算', answer: '$exact', steps: steps);
  }
  final v = node.eval(const {});
  if (v.isNaN || v.isInfinite) {
    throw const FormatException('計算できませんでした（定義域を確認してください）');
  }
  return CalcResult(
    title: '計算',
    answer: '≈ ${formatNumber(v, digits: 10)}',
    steps: ['式: ${normalizeExpr(input)}', '有理数では表せないため近似値です'],
  );
}

/// Decimal ⇄ fraction conversion. Accepts `0.75`, `0.(3)`, `3/4`.
CalcResult convertDecimalFraction(String input) {
  final t = input.trim();
  final r = Rational.parse(t);
  if (t.contains('/')) {
    return CalcResult(
      title: '分数 → 小数',
      answer: r.toDecimalString(),
      steps: ['$t を約分すると $r', '$r = ${r.toDecimalString()}'],
    );
  }
  return CalcResult(
    title: '小数 → 分数',
    answer: '$r',
    steps: [if (t.contains('(')) '循環小数は 9… を分母とする分数に直します', '$t = $r（約分済み）'],
  );
}

/// Square-root simplification, e.g. `sqrt(72)` or just `72`.
CalcResult simplifySqrtCalc(String input) {
  var t = normalizeExpr(input);
  if (t.startsWith('sqrt(') && t.endsWith(')')) {
    t = t.substring(5, t.length - 1);
  }
  final n = int.tryParse(t);
  if (n == null) throw const FormatException('整数を入力してください（例: 72）');
  final (k, m) = simplifySqrt(n);
  return CalcResult(
    title: '平方根の簡約',
    answer: describeSqrt(n),
    steps: [
      '√$n',
      if (m != n) '= √(${k * k}×$m) = $k√$m',
      if (m == 1) '$n は ${k * k} なので √$n = $k',
      '近似値 ≈ ${formatNumber(math.sqrt(n.toDouble()), digits: 8)}',
    ],
  );
}

/// Expand a polynomial expression, e.g. `(x+2)(x-3)`, `(2x+1)^2`.
CalcResult expandCalc(String input) {
  final node = parseExpr(input);
  final poly = exprToPolynomial(node);
  if (poly == null) {
    throw const FormatException('多項式として展開できる式を入力してください（例: (x+2)(x-3)）');
  }
  return CalcResult(
    title: '展開',
    answer: poly.describe(),
    steps: [normalizeExpr(input), '= ${poly.describe()}'],
  );
}

/// Factor a polynomial up to degree 2 (exact rational roots when possible).
CalcResult factorCalc(String input) {
  final node = parseExpr(input);
  final poly = exprToPolynomial(node);
  if (poly == null || poly.degree > 2) {
    throw const FormatException('2次までの多項式を入力してください（例: x^2-5x+6）');
  }
  return factorPolynomial(poly);
}

CalcResult factorPolynomial(Polynomial poly) {
  if (poly.degree == 0) {
    return CalcResult(title: '因数分解', answer: poly.describe());
  }
  if (poly.degree == 1) {
    final a = poly.coeff(1);
    final b = poly.coeff(0);
    final root = -b / a;
    final inner = root.isZero
        ? 'x'
        : (root.sign > 0 ? 'x - $root' : 'x + ${-root}');
    return CalcResult(
      title: '因数分解',
      answer: a == Rational.one ? '($inner)' : '$a($inner)',
      steps: [poly.describe(), '根は x = $root'],
    );
  }
  final a = poly.coeff(2);
  final b = poly.coeff(1);
  final c = poly.coeff(0);
  final steps = <String>[poly.describe()];
  if (c.isZero) {
    final inner = Polynomial([b, a]).describe();
    return CalcResult(
      title: '因数分解',
      answer: 'x($inner)',
      steps: [...steps, '共通因数 x でくくる'],
    );
  }
  final disc = b * b - Rational.fromInt(4) * a * c;
  steps.add('判別式 D = b²-4ac = $disc');
  if (disc.sign < 0) {
    return CalcResult(
      title: '因数分解',
      answer: '実数の範囲では因数分解できません',
      steps: [...steps, 'D < 0 なので実数解を持ちません'],
    );
  }
  // Rational roots when D is a perfect square of a rational.
  final sn = _intSqrt(disc.numerator);
  final sd = _intSqrt(disc.denominator);
  if (sn != null && sd != null) {
    final sqrtD = Rational(sn, sd);
    var r1 = (-b + sqrtD) / (Rational.fromInt(2) * a);
    var r2 = (-b - sqrtD) / (Rational.fromInt(2) * a);
    if (r1.compareTo(r2) > 0) (r1, r2) = (r2, r1);
    String factor(Rational r) =>
        r.isZero ? 'x' : (r.sign > 0 ? '(x - $r)' : '(x + ${-r})');
    final lead = a == Rational.one ? '' : '$a';
    steps.add('解の公式より x = $r1, $r2');
    return CalcResult(
      title: '因数分解',
      answer: r1 == r2
          ? '$lead${factor(r1)}²'
          : '$lead${factor(r1)}${factor(r2)}',
      steps: steps,
    );
  }
  final d = disc.toDouble();
  final r1 = (-b.toDouble() + math.sqrt(d)) / (2 * a.toDouble());
  final r2 = (-b.toDouble() - math.sqrt(d)) / (2 * a.toDouble());
  steps.add('解は x ≈ ${formatNumber(r1)}, ${formatNumber(r2)}（無理数）');
  return CalcResult(
    title: '因数分解',
    answer:
        '${a == Rational.one ? '' : '$a'}(x - ${formatNumber(r1)})(x - ${formatNumber(r2)})',
    steps: steps,
  );
}

// ---------------------------------------------------------------------------
// Equations
// ---------------------------------------------------------------------------

/// Solves `lhs = rhs` where both sides are polynomials in x of degree ≤ 2.
CalcResult solveEquation(String input) {
  final parts = normalizeExpr(input).split('=');
  if (parts.length != 2) {
    throw const FormatException('「左辺 = 右辺」の形で入力してください（例: 2x+3=7）');
  }
  final lhs = exprToPolynomial(parseExpr(parts[0]));
  final rhs = exprToPolynomial(parseExpr(parts[1]));
  if (lhs == null || rhs == null) {
    throw const FormatException('x の多項式の方程式を入力してください');
  }
  final p = lhs - rhs;
  if (p.degree > 2) throw const FormatException('2次方程式まで対応しています');
  final steps = <String>[
    '${lhs.describe()} = ${rhs.describe()}',
    '${p.describe()} = 0',
  ];
  if (p.degree == 0) {
    return CalcResult(
      title: '方程式',
      answer: p.isZero ? 'すべての実数 x（恒等式）' : '解なし',
      steps: steps,
    );
  }
  if (p.degree == 1) {
    final a = p.coeff(1);
    final b = p.coeff(0);
    final x = -b / a;
    steps.add('${a}x = ${-b}');
    steps.add('x = $x');
    return CalcResult(title: '一次方程式', answer: 'x = $x', steps: steps);
  }
  final a = p.coeff(2);
  final b = p.coeff(1);
  final c = p.coeff(0);
  final disc = b * b - Rational.fromInt(4) * a * c;
  steps.add('判別式 D = ($b)² - 4×($a)×($c) = $disc');
  if (disc.sign < 0) {
    return CalcResult(title: '二次方程式', answer: '実数解なし', steps: steps);
  }
  final sn = _intSqrt(disc.numerator);
  final sd = _intSqrt(disc.denominator);
  if (sn != null && sd != null) {
    final sqrtD = Rational(sn, sd);
    var x1 = (-b + sqrtD) / (Rational.fromInt(2) * a);
    var x2 = (-b - sqrtD) / (Rational.fromInt(2) * a);
    if (x1.compareTo(x2) > 0) (x1, x2) = (x2, x1);
    steps.add('解の公式 x = (-b ± √D) / 2a');
    return CalcResult(
      title: '二次方程式',
      answer: x1 == x2 ? 'x = $x1（重解）' : 'x = $x1, $x2',
      steps: steps,
    );
  }
  // Irrational roots: x = (-b ± √D) / 2a, simplified.
  final dNum = disc.numerator.toInt();
  final dDen = disc.denominator.toInt();
  final (k, m) = simplifySqrt(dNum * dDen);
  // √D = √(dNum/dDen) = √(dNum*dDen)/dDen = k√m/dDen
  final denom = Rational.fromInt(2) * a * Rational.fromInt(dDen);
  final center = -b / denom;
  final spreadNum = Rational.fromInt(k) / denom;
  String root(String sign) {
    final rad = m == 1
        ? '$spreadNum'
        : '${spreadNum == Rational.one ? '' : spreadNum}√$m';
    if (center.isZero) return sign == '+' ? rad : '-$rad';
    return '$center $sign $rad';
  }

  final approx1 =
      (-b.toDouble() + math.sqrt(disc.toDouble())) / (2 * a.toDouble());
  final approx2 =
      (-b.toDouble() - math.sqrt(disc.toDouble())) / (2 * a.toDouble());
  steps.add('解の公式 x = (-b ± √D) / 2a');
  steps.add('近似値 x ≈ ${formatNumber(approx1)}, ${formatNumber(approx2)}');
  return CalcResult(
    title: '二次方程式',
    answer: 'x = ${root('+')}, ${root('-')}',
    steps: steps,
  );
}

/// Extracts (coefX, coefY, constant) of a linear expression in x and y.
(Rational, Rational, Rational)? _linearForm(ExprNode node) {
  switch (node) {
    case NumNode n:
      return n.rational == null
          ? null
          : (Rational.zero, Rational.zero, n.rational!);
    case VarNode v:
      if (v.name == 'x') return (Rational.one, Rational.zero, Rational.zero);
      if (v.name == 'y') return (Rational.zero, Rational.one, Rational.zero);
      return null;
    case NegNode n:
      final c = _linearForm(n.child);
      return c == null ? null : (-c.$1, -c.$2, -c.$3);
    case BinNode b:
      final l = _linearForm(b.left);
      final r = _linearForm(b.right);
      if (l == null || r == null) return null;
      switch (b.op) {
        case '+':
          return (l.$1 + r.$1, l.$2 + r.$2, l.$3 + r.$3);
        case '-':
          return (l.$1 - r.$1, l.$2 - r.$2, l.$3 - r.$3);
        case '*':
          final lConst = l.$1.isZero && l.$2.isZero;
          final rConst = r.$1.isZero && r.$2.isZero;
          if (lConst) return (l.$3 * r.$1, l.$3 * r.$2, l.$3 * r.$3);
          if (rConst) return (r.$3 * l.$1, r.$3 * l.$2, r.$3 * l.$3);
          return null;
        case '/':
          if (r.$1.isZero && r.$2.isZero && !r.$3.isZero) {
            return (l.$1 / r.$3, l.$2 / r.$3, l.$3 / r.$3);
          }
          return null;
      }
      return null;
    case FuncNode _:
      return null;
  }
}

/// Solves a simultaneous linear system. Input: two equations separated by a
/// newline or `;`, e.g. `2x+3y=7; x-y=1`.
CalcResult solveSimultaneous(String input) {
  final eqs = input
      .split(RegExp(r'[\n;；]'))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();
  if (eqs.length != 2) {
    throw const FormatException('方程式を2つ、改行または ; で区切って入力してください');
  }
  final rows = <(Rational, Rational, Rational)>[]; // a x + b y = c
  for (final eq in eqs) {
    final parts = normalizeExpr(eq).split('=');
    if (parts.length != 2) throw FormatException('「$eq」は方程式の形ではありません');
    final l = _linearForm(parseExpr(parts[0]));
    final r = _linearForm(parseExpr(parts[1]));
    if (l == null || r == null) {
      throw const FormatException('x, y の一次式の方程式を入力してください');
    }
    rows.add((l.$1 - r.$1, l.$2 - r.$2, r.$3 - l.$3));
  }
  final (a1, b1, c1) = rows[0];
  final (a2, b2, c2) = rows[1];
  final det = a1 * b2 - a2 * b1;
  final steps = <String>[
    '${a1}x + ${b1}y = $c1 …①',
    '${a2}x + ${b2}y = $c2 …②',
  ];
  if (det.isZero) {
    final consistent = (a1 * c2 - a2 * c1).isZero && (b1 * c2 - b2 * c1).isZero;
    return CalcResult(
      title: '連立方程式',
      answer: consistent ? '解は無数にあります（2式が同じ直線）' : '解なし（平行な2直線）',
      steps: steps,
    );
  }
  final x = (c1 * b2 - c2 * b1) / det;
  final y = (a1 * c2 - a2 * c1) / det;
  steps.add('加減法（行列式 $det）で解くと');
  steps.add('x = $x, y = $y');
  steps.add('検算: ① ${a1 * x + b1 * y} = $c1, ② ${a2 * x + b2 * y} = $c2');
  return CalcResult(title: '連立方程式', answer: 'x = $x, y = $y', steps: steps);
}

/// Derivative of a polynomial, e.g. `x^3-2x+1`.
CalcResult derivativeCalc(String input) {
  final poly = exprToPolynomial(parseExpr(input));
  if (poly == null) {
    throw const FormatException('多項式を入力してください（例: x^3-2x+1）');
  }
  final d = poly.derivative();
  final steps = <String>['f(x) = ${poly.describe()}'];
  for (var i = poly.degree; i >= 1; i--) {
    final c = poly.coeff(i);
    if (c.isZero) continue;
    steps.add(
      '($c x^$i)′ = ${c * Rational.fromInt(i)}${i - 1 == 0
          ? ''
          : i - 1 == 1
          ? 'x'
          : 'x^${i - 1}'}',
    );
  }
  if (poly.degree == 0) steps.add('定数の微分は 0');
  return CalcResult(
    title: '微分',
    answer: "f'(x) = ${d.describe()}",
    steps: steps,
  );
}

/// Indefinite integral of a polynomial; optional definite bounds [from]/[to]
/// as exact rational strings.
CalcResult integralCalc(String input, {String? from, String? to}) {
  final poly = exprToPolynomial(parseExpr(input));
  if (poly == null) {
    throw const FormatException('多項式を入力してください（例: 3x^2+2x）');
  }
  final f = poly.integral();
  final steps = <String>[
    '∫(${poly.describe()}) dx',
    '各項を ∫x^n dx = x^(n+1)/(n+1) で積分',
  ];
  if (from != null &&
      to != null &&
      from.trim().isNotEmpty &&
      to.trim().isNotEmpty) {
    final a = Rational.parse(from.trim());
    final b = Rational.parse(to.trim());
    final value = f.evalRational(b) - f.evalRational(a);
    steps.add('原始関数 F(x) = ${f.describe()}');
    steps.add(
      'F($b) - F($a) = ${f.evalRational(b)} - ${f.evalRational(a)} = $value',
    );
    return CalcResult(title: '定積分', answer: '$value', steps: steps);
  }
  return CalcResult(title: '不定積分', answer: '${f.describe()} + C', steps: steps);
}

/// Trigonometric / logarithmic evaluation with special-angle recognition.
/// Angles are in radians (use pi, e.g. `sin(pi/6)`); `sin(30deg)` also works.
CalcResult trigLogCalc(String input) {
  var src = normalizeExpr(input);
  src = src.replaceAllMapped(
    RegExp(r'(\d+(?:\.\d+)?)deg'),
    (m) => '(${m.group(1)}*pi/180)',
  );
  final node = parseExpr(src);
  if (node is FuncNode && node.name == 'tan') {
    final arg = node.arg.eval(const {});
    if (math.cos(arg).abs() < 1e-12) {
      throw const FormatException('tan は π/2 + kπ では定義されません');
    }
  }
  final v = node.eval(const {});
  if (v.isNaN || v.isInfinite) {
    throw const FormatException('定義域の外です（log の真数は正、tan は π/2+ kπ 以外など）');
  }
  final steps = <String>[normalizeExpr(input)];
  String? special;
  if (node is FuncNode) {
    final arg = node.arg.eval(const {});
    // Recognise multiples of pi/6 and pi/4 for sin/cos/tan.
    if (node.name == 'sin' || node.name == 'cos' || node.name == 'tan') {
      final ratio = arg / math.pi;
      for (final den in [6, 4, 3, 2, 1]) {
        final num = ratio * den;
        if ((num - num.roundToDouble()).abs() < 1e-9) {
          special = _specialTrig(node.name, num.round(), den);
          if (special != null) {
            steps.add('角度は ${num.round()}π/$den（特殊角）');
          }
          break;
        }
      }
    }
    if (node.name == 'log' || node.name == 'ln') {
      final exact = evalRational(node.arg);
      if (exact != null && exact.isInteger) {
        final n = exact.numerator.toInt();
        if (node.name == 'log') {
          var p = 1;
          var e = 0;
          while (p < n) {
            p *= 10;
            e++;
          }
          if (p == n && n > 0) special = '$e';
        }
      }
    }
  }
  return CalcResult(
    title: '三角関数・対数',
    answer: special ?? '≈ ${formatNumber(v, digits: 10)}',
    steps: [...steps, if (special != null) '正確な値: $special'],
  );
}

String? _specialTrig(String fn, int num, int den) {
  // Reduce angle to [0, 2pi) as a fraction of pi.
  var n = num % (2 * den);
  if (n < 0) n += 2 * den;
  var d = den;
  if (n == 0) {
    d = 1;
  } else {
    var g = n.gcd(d);
    n ~/= g;
    d ~/= g;
  }
  final key = '$n/$d';
  const sinTable = {
    '0/1': '0',
    '1/6': '1/2',
    '1/4': '√2/2',
    '1/3': '√3/2',
    '1/2': '1',
    '2/3': '√3/2',
    '3/4': '√2/2',
    '5/6': '1/2',
    '1/1': '0',
    '7/6': '-1/2',
    '5/4': '-√2/2',
    '4/3': '-√3/2',
    '3/2': '-1',
    '5/3': '-√3/2',
    '7/4': '-√2/2',
    '11/6': '-1/2',
  };
  const cosTable = {
    '0/1': '1',
    '1/6': '√3/2',
    '1/4': '√2/2',
    '1/3': '1/2',
    '1/2': '0',
    '2/3': '-1/2',
    '3/4': '-√2/2',
    '5/6': '-√3/2',
    '1/1': '-1',
    '7/6': '-√3/2',
    '5/4': '-√2/2',
    '4/3': '-1/2',
    '3/2': '0',
    '5/3': '1/2',
    '7/4': '√2/2',
    '11/6': '√3/2',
  };
  const tanTable = {
    '0/1': '0',
    '1/6': '1/√3',
    '1/4': '1',
    '1/3': '√3',
    '2/3': '-√3',
    '3/4': '-1',
    '5/6': '-1/√3',
    '1/1': '0',
    '7/6': '1/√3',
    '5/4': '1',
    '4/3': '√3',
    '5/3': '-√3',
    '7/4': '-1',
    '11/6': '-1/√3',
  };
  return switch (fn) {
    'sin' => sinTable[key],
    'cos' => cosTable[key],
    'tan' => tanTable[key],
    _ => null,
  };
}

// ---------------------------------------------------------------------------
// Statistics
// ---------------------------------------------------------------------------

class StatsSummary {
  const StatsSummary({
    required this.count,
    required this.mean,
    required this.median,
    required this.mode,
    required this.min,
    required this.max,
    required this.variance,
    required this.sampleVariance,
    required this.q1,
    required this.q3,
  });
  final int count;
  final double mean;
  final double median;
  final List<double> mode;
  final double min;
  final double max;

  /// Population variance (母分散).
  final double variance;

  /// Unbiased sample variance (不偏分散); NaN when count < 2.
  final double sampleVariance;
  final double q1;
  final double q3;
  double get stdDev => math.sqrt(variance);
  double get range => max - min;
  double get iqr => q3 - q1;

  String describe() => [
    '個数 $count',
    '平均 ${formatNumber(mean)}',
    '中央値 ${formatNumber(median)}',
    '最頻値 ${mode.isEmpty ? 'なし' : mode.map(formatNumber).join(', ')}',
    '最小 ${formatNumber(min)} / 最大 ${formatNumber(max)} / 範囲 ${formatNumber(range)}',
    '第1四分位数 ${formatNumber(q1)} / 第3四分位数 ${formatNumber(q3)}',
    '分散 ${formatNumber(variance)} / 標準偏差 ${formatNumber(stdDev)}',
    if (!sampleVariance.isNaN) '不偏分散 ${formatNumber(sampleVariance)}',
  ].join('\n');
}

/// Parses numbers separated by commas, spaces or newlines.
List<double> parseDataList(String input) {
  final tokens = input
      .replaceAll('，', ',')
      .split(RegExp(r'[,\s]+'))
      .where((t) => t.trim().isNotEmpty);
  final values = <double>[];
  for (final t in tokens) {
    final v = double.tryParse(t);
    if (v == null) {
      // Allow fractions like 1/2.
      try {
        values.add(Rational.parse(t).toDouble());
      } on FormatException {
        throw FormatException('「$t」は数として読めません');
      }
    } else {
      values.add(v);
    }
  }
  if (values.isEmpty) throw const FormatException('データを入力してください');
  return values;
}

double _quantile(List<double> sorted, double q) {
  if (sorted.length == 1) return sorted.first;
  final pos = q * (sorted.length - 1);
  final lo = pos.floor();
  final hi = pos.ceil();
  if (lo == hi) return sorted[lo];
  return sorted[lo] + (sorted[hi] - sorted[lo]) * (pos - lo);
}

StatsSummary summarize(List<double> data) {
  if (data.isEmpty) throw const FormatException('データが空です');
  final sorted = List<double>.from(data)..sort();
  final n = data.length;
  final mean = data.reduce((a, b) => a + b) / n;
  var ss = 0.0;
  for (final v in data) {
    ss += (v - mean) * (v - mean);
  }
  final counts = <double, int>{};
  for (final v in data) {
    counts[v] = (counts[v] ?? 0) + 1;
  }
  final maxCount = counts.values.reduce(math.max);
  final mode = maxCount <= 1
      ? <double>[]
      : (counts.entries
            .where((e) => e.value == maxCount)
            .map((e) => e.key)
            .toList()
          ..sort());
  return StatsSummary(
    count: n,
    mean: mean,
    median: _quantile(sorted, 0.5),
    mode: mode,
    min: sorted.first,
    max: sorted.last,
    variance: ss / n,
    sampleVariance: n < 2 ? double.nan : ss / (n - 1),
    q1: _quantile(sorted, 0.25),
    q3: _quantile(sorted, 0.75),
  );
}

class RegressionResult {
  const RegressionResult({
    required this.slope,
    required this.intercept,
    required this.correlation,
    required this.covariance,
  });
  final double slope;
  final double intercept;
  final double correlation;
  final double covariance;
  String get equation =>
      'y = ${formatNumber(slope)}x ${intercept < 0 ? '-' : '+'} ${formatNumber(intercept.abs())}';
}

/// Least-squares regression line and Pearson correlation for paired data.
RegressionResult regression(List<double> xs, List<double> ys) {
  if (xs.length != ys.length || xs.length < 2) {
    throw const FormatException('x と y の組を2組以上入力してください');
  }
  final n = xs.length;
  final mx = xs.reduce((a, b) => a + b) / n;
  final my = ys.reduce((a, b) => a + b) / n;
  var sxy = 0.0, sxx = 0.0, syy = 0.0;
  for (var i = 0; i < n; i++) {
    sxy += (xs[i] - mx) * (ys[i] - my);
    sxx += (xs[i] - mx) * (xs[i] - mx);
    syy += (ys[i] - my) * (ys[i] - my);
  }
  if (sxx == 0) throw const FormatException('x の値がすべて同じため回帰直線は引けません');
  return RegressionResult(
    slope: sxy / sxx,
    intercept: my - sxy / sxx * mx,
    correlation: syy == 0 ? 0 : sxy / math.sqrt(sxx * syy),
    covariance: sxy / n,
  );
}

/// Histogram bins: list of (lowerBound, upperBound, frequency).
List<(double, double, int)> histogram(List<double> data, {int? binCount}) {
  if (data.isEmpty) throw const FormatException('データが空です');
  final min = data.reduce(math.min);
  final max = data.reduce(math.max);
  if (min == max) return [(min, max, data.length)];
  final bins = binCount ?? math.max(1, math.sqrt(data.length).ceil());
  final width = (max - min) / bins;
  final counts = List<int>.filled(bins, 0);
  for (final v in data) {
    var idx = ((v - min) / width).floor();
    if (idx >= bins) idx = bins - 1;
    counts[idx]++;
  }
  return [
    for (var i = 0; i < bins; i++)
      (min + width * i, min + width * (i + 1), counts[i]),
  ];
}

CalcResult statsCalc(String input) {
  final data = parseDataList(input);
  final s = summarize(data);
  final sum = data.reduce((a, b) => a + b);
  return CalcResult(
    title: '統計',
    answer: '平均 ${formatNumber(s.mean)} / 中央値 ${formatNumber(s.median)}',
    steps: [
      'データ (${s.count}個): ${data.map(formatNumber).join(', ')}',
      '合計 ${formatNumber(sum)} → 平均 = ${formatNumber(sum)} ÷ ${s.count} = ${formatNumber(s.mean)}',
      s.describe(),
    ],
  );
}
