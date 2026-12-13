import 'dart:math' as math;

/// Seeded math problem generator for junior/senior high school units.
/// Pure Dart. Same (unit, difficulty, seed) always yields the same
/// problem, so worksheets and answer keys are reproducible.
enum MathUnit {
  arithmetic('四則計算'),
  decimalFraction('小数・分数'),
  signedNumbers('正負の数'),
  squareRoot('平方根'),
  algebraicExpression('文字式'),
  expansion('展開'),
  factorization('因数分解'),
  linearEquation('一次方程式'),
  quadraticEquation('二次方程式'),
  simultaneousEquations('連立方程式'),
  inequality('不等式'),
  linearFunction('一次関数'),
  quadraticFunction('二次関数'),
  trigRatio('三角比'),
  trigFunction('三角関数'),
  expLog('指数・対数'),
  planeGeometry('平面図形'),
  solidGeometry('空間図形'),
  circle('円'),
  pythagoras('三平方の定理'),
  probability('確率'),
  statistics('統計'),
  combinatorics('場合の数'),
  sequence('数列'),
  vector('ベクトル'),
  derivative('微分'),
  integral('積分');

  const MathUnit(this.label);
  final String label;
}

class MathProblem {
  const MathProblem({
    required this.unit,
    required this.difficulty,
    required this.seed,
    required this.question,
    required this.answer,
    required this.steps,
    required this.hint,
    required this.explanation,
  });
  final MathUnit unit;

  /// 1 (basic) .. 3 (advanced).
  final int difficulty;
  final int seed;
  final String question;

  /// Model answer, e.g. `x = 3`, `3/4`, `(x + 2)(x + 3)`, `36π`.
  final String answer;

  /// Worked solution steps.
  final List<String> steps;
  final String hint;
  final String explanation;

  /// Structural validity: every field present, difficulty in range.
  bool get isValid =>
      difficulty >= 1 &&
      difficulty <= 3 &&
      question.trim().isNotEmpty &&
      answer.trim().isNotEmpty &&
      steps.isNotEmpty &&
      hint.trim().isNotEmpty &&
      explanation.trim().isNotEmpty;
}

class _R {
  _R(int seed) : _random = math.Random(seed);
  final math.Random _random;

  /// Inclusive integer in [lo, hi].
  int range(int lo, int hi) => lo + _random.nextInt(hi - lo + 1);
  int nonzero(int lo, int hi) {
    var v = 0;
    while (v == 0) {
      v = range(lo, hi);
    }
    return v;
  }

  T pick<T>(List<T> xs) => xs[_random.nextInt(xs.length)];
  bool coin() => _random.nextBool();
}

class _F {
  _F(int n, int d) : n = d < 0 ? -n : n, d = d.abs() {
    final g = _gcd(this.n.abs(), this.d);
    if (g > 1) {
      this.n ~/= g;
      this.d ~/= g;
    }
  }
  int n;
  int d;
  static int _gcd(int a, int b) => b == 0 ? a : _gcd(b, a % b);
  _F operator +(_F o) => _F(n * o.d + o.n * d, d * o.d);
  _F operator -(_F o) => _F(n * o.d - o.n * d, d * o.d);
  _F operator *(_F o) => _F(n * o.n, d * o.d);
  _F operator /(_F o) => _F(n * o.d, d * o.n);
  @override
  String toString() => d == 1 ? '$n' : '$n/$d';
}

String _signed(int v) => v >= 0 ? '+ $v' : '- ${-v}';
String _coef(int a, String v) => a == 1
    ? v
    : a == -1
    ? '-$v'
    : '$a$v';

/// Polynomial string from (coefficient, variable-part) terms.
String _poly(List<(int, String)> terms) {
  final parts = <String>[];
  for (final (a, v) in terms) {
    if (a == 0) continue;
    final body = v.isEmpty ? '${a.abs()}' : _coef(a.abs(), v);
    if (parts.isEmpty) {
      parts.add(a < 0 ? '-$body' : body);
    } else {
      parts.add(a < 0 ? '- $body' : '+ $body');
    }
  }
  return parts.isEmpty ? '0' : parts.join(' ');
}

String _fmtNum(double v) {
  if (v == v.roundToDouble()) return '${v.round()}';
  var s = v.toStringAsFixed(4);
  while (s.contains('.') && s.endsWith('0')) {
    s = s.substring(0, s.length - 1);
  }
  if (s.endsWith('.')) s = s.substring(0, s.length - 1);
  return s;
}

class MathProblemGenerator {
  MathProblemGenerator._();

  static MathProblem generate(
    MathUnit unit, {
    int difficulty = 1,
    required int seed,
  }) {
    final d = difficulty.clamp(1, 3);
    // Mix unit+difficulty into the seed so units don't share sequences.
    final r = _R(seed * 1000003 + unit.index * 9176 + d * 131);
    return switch (unit) {
      MathUnit.arithmetic => _arithmetic(r, d, seed),
      MathUnit.decimalFraction => _decimalFraction(r, d, seed),
      MathUnit.signedNumbers => _signedNumbers(r, d, seed),
      MathUnit.squareRoot => _squareRoot(r, d, seed),
      MathUnit.algebraicExpression => _algebraic(r, d, seed),
      MathUnit.expansion => _expansion(r, d, seed),
      MathUnit.factorization => _factorization(r, d, seed),
      MathUnit.linearEquation => _linearEquation(r, d, seed),
      MathUnit.quadraticEquation => _quadraticEquation(r, d, seed),
      MathUnit.simultaneousEquations => _simultaneous(r, d, seed),
      MathUnit.inequality => _inequality(r, d, seed),
      MathUnit.linearFunction => _linearFunction(r, d, seed),
      MathUnit.quadraticFunction => _quadraticFunction(r, d, seed),
      MathUnit.trigRatio => _trigRatio(r, d, seed),
      MathUnit.trigFunction => _trigFunction(r, d, seed),
      MathUnit.expLog => _expLog(r, d, seed),
      MathUnit.planeGeometry => _plane(r, d, seed),
      MathUnit.solidGeometry => _solid(r, d, seed),
      MathUnit.circle => _circle(r, d, seed),
      MathUnit.pythagoras => _pythagoras(r, d, seed),
      MathUnit.probability => _probability(r, d, seed),
      MathUnit.statistics => _statistics(r, d, seed),
      MathUnit.combinatorics => _combinatorics(r, d, seed),
      MathUnit.sequence => _sequence(r, d, seed),
      MathUnit.vector => _vector(r, d, seed),
      MathUnit.derivative => _derivative(r, d, seed),
      MathUnit.integral => _integral(r, d, seed),
    };
  }

  /// [count] distinct-seeded problems for a worksheet.
  static List<MathProblem> generateSet(
    MathUnit unit, {
    int difficulty = 1,
    required int seed,
    int count = 10,
  }) => [
    for (var i = 0; i < count; i++)
      generate(unit, difficulty: difficulty, seed: seed + i * 7919),
  ];

  static MathProblem _p(
    MathUnit unit,
    int d,
    int seed,
    String q,
    String a,
    List<String> steps,
    String hint,
    String explanation,
  ) => MathProblem(
    unit: unit,
    difficulty: d,
    seed: seed,
    question: q,
    answer: a,
    steps: steps,
    hint: hint,
    explanation: explanation,
  );

  static int _scale(int d) => [1, 3, 8][d - 1];

  // ---- units ----

  static MathProblem _arithmetic(_R r, int d, int seed) {
    final s = _scale(d);
    if (d == 3 && r.coin()) {
      final a = r.range(3, 19), b = r.range(2, 15), c = r.range(2, 9);
      final ans = (a + b) * c;
      return _p(
        MathUnit.arithmetic,
        d,
        seed,
        '($a + $b) × $c を計算しなさい。',
        '$ans',
        ['かっこの中を先に計算する: $a + $b = ${a + b}', '${a + b} × $c = $ans'],
        'かっこの中から計算しよう。',
        '計算の順序は「かっこ → かけ算・わり算 → たし算・ひき算」です。',
      );
    }
    final op = r.pick(['+', '-', '×', '÷']);
    late int a, b, ans;
    switch (op) {
      case '+':
        a = r.range(3, 40 * s);
        b = r.range(3, 40 * s);
        ans = a + b;
      case '-':
        b = r.range(3, 40 * s);
        ans = r.range(1, 40 * s);
        a = b + ans;
      case '×':
        a = r.range(2, 9 + 6 * s);
        b = r.range(2, 9 + 3 * s);
        ans = a * b;
      default: // ÷ constructed exact, divisor never 0
        b = r.range(2, 9 + 3 * s);
        ans = r.range(2, 12 + 6 * s);
        a = b * ans;
    }
    return _p(
      MathUnit.arithmetic,
      d,
      seed,
      '$a $op $b を計算しなさい。',
      '$ans',
      ['$a $op $b = $ans'],
      '位をそろえて計算しよう。',
      '筆算で位ごとに計算すると確実です。',
    );
  }

  static MathProblem _decimalFraction(_R r, int d, int seed) {
    if (r.coin()) {
      // Fraction arithmetic; denominators are never 0.
      final a = _F(r.range(1, 5 * d + 4), r.range(2, 6 + 3 * d));
      final b = _F(r.range(1, 5 * d + 4), r.range(2, 6 + 3 * d));
      final op = r.pick(['+', '-', '×', '÷']);
      final ans = switch (op) {
        '+' => a + b,
        '-' => a - b,
        '×' => a * b,
        _ => a / b,
      };
      final how = switch (op) {
        '+' || '-' => '分母を通分してから分子を計算する。',
        '×' => '分子どうし・分母どうしをかける。',
        _ => 'わる数の逆数をかける。',
      };
      return _p(
        MathUnit.decimalFraction,
        d,
        seed,
        '$a $op $b を計算しなさい。',
        '$ans',
        [how, '約分して $ans'],
        '約分を忘れずに。',
        '$how 最後に約分して最も簡単な分数にします。',
      );
    }
    final a = r.range(2, 30 * d) / 10;
    final b = r.range(2, 20 * d) / 10;
    if (r.coin()) {
      final ans = a * b;
      return _p(
        MathUnit.decimalFraction,
        d,
        seed,
        '${_fmtNum(a)} × ${_fmtNum(b)} を計算しなさい。',
        _fmtNum(ans),
        ['小数点を無視してかけ算する', '小数点以下の桁数の合計だけ小数点を移す'],
        '小数点の位置に注意。',
        '小数のかけ算は、整数として計算してから小数点以下の桁数を数えて小数点を打ちます。',
      );
    }
    // Division constructed to terminate.
    final q = r.range(2, 30 * d) / 10;
    final dividend = q * b;
    return _p(
      MathUnit.decimalFraction,
      d,
      seed,
      '${_fmtNum(dividend)} ÷ ${_fmtNum(b)} を計算しなさい。',
      _fmtNum(q),
      ['わる数の小数点を移して整数にする', 'わられる数も同じだけ小数点を移す'],
      'わる数を整数に直そう。',
      '小数のわり算は、わる数が整数になるよう両方の小数点を移します。',
    );
  }

  static MathProblem _signedNumbers(_R r, int d, int seed) {
    final a = r.range(2, 9 * d + 6), b = r.range(2, 9 * d + 6);
    final c = r.range(2, 6 * d + 3);
    final kind = r.range(0, d == 1 ? 1 : 2);
    late String q;
    late int ans;
    late String how;
    switch (kind) {
      case 0:
        q = '(-$a) + $b';
        ans = -a + b;
        how = '符号の違う数の和は、絶対値の大きい方の符号をつけて差をとる。';
      case 1:
        q = '(-$a) - (-$b)';
        ans = -a + b;
        how = 'ひくことは、符号を変えた数をたすことと同じ。';
      default:
        q = '(-$a) × (-$c) - $b';
        ans = a * c - b;
        how = 'かけ算を先に計算する。負×負は正になる。';
    }
    return _p(
      MathUnit.signedNumbers,
      d,
      seed,
      '$q を計算しなさい。',
      '$ans',
      [how, '答えは $ans'],
      '符号のルールを確認しよう。',
      how,
    );
  }

  static MathProblem _squareRoot(_R r, int d, int seed) {
    final squarefree = [2, 3, 5, 6, 7, 10, 11, 13, 14, 15];
    if (d >= 2 && r.coin()) {
      final a = r.pick(squarefree), b = r.pick(squarefree);
      final prod = a * b;
      // Simplify sqrt(prod).
      var k = 1, m = prod;
      for (var i = 2; i * i <= m; i++) {
        while (m % (i * i) == 0) {
          m ~/= i * i;
          k *= i;
        }
      }
      final ans = m == 1 ? '$k' : (k == 1 ? '√$m' : '$k√$m');
      return _p(
        MathUnit.squareRoot,
        d,
        seed,
        '√$a × √$b を簡単にしなさい。',
        ans,
        ['√$a × √$b = √$prod', '√$prod = $ans'],
        '根号の中どうしをかけよう。',
        '√a × √b = √(ab)。根号の中に平方数があれば外に出します。',
      );
    }
    final k = r.range(2, 4 + 3 * d);
    final m = r.pick(squarefree);
    final n = k * k * m;
    return _p(
      MathUnit.squareRoot,
      d,
      seed,
      '√$n を a√b の形に簡単にしなさい。',
      '$k√$m',
      ['$n = ${k * k} × $m', '√$n = √${k * k} × √$m = $k√$m'],
      '根号の中を平方数×残りに分けよう。',
      '根号の中の平方数は、平方根をとって外に出せます。',
    );
  }

  static MathProblem _algebraic(_R r, int d, int seed) {
    if (r.coin()) {
      final a = r.nonzero(-6 * d, 6 * d), b = r.nonzero(-6 * d, 6 * d);
      final c = r.nonzero(-6 * d, 6 * d), e = r.nonzero(-6 * d, 6 * d);
      final ans = _poly([(a + c, 'x'), (b + e, 'y')]);
      return _p(
        MathUnit.algebraicExpression,
        d,
        seed,
        '${_poly([(a, 'x'), (b, 'y')])} ${_signed(c).replaceFirst(RegExp(r'\d+'), '${c.abs()}x')} ${_signed(e).replaceFirst(RegExp(r'\d+'), '${e.abs()}y')} を簡単にしなさい。'
            .replaceAll('+ -', '- '),
        ans,
        [
          'x の項どうし: ${_coef(a, 'x')} ${_signed(c)}x = ${_coef(a + c, 'x')}',
          'y の項どうし: ${_coef(b, 'y')} ${_signed(e)}y = ${_coef(b + e, 'y')}',
        ],
        '同じ文字の項どうしをまとめよう。',
        '同類項（文字の部分が同じ項）だけをまとめることができます。',
      );
    }
    final a = r.range(1, 3 * d), b = r.nonzero(-5 * d, 5 * d);
    final c = r.nonzero(-9, 9), x = r.nonzero(-4, 5);
    final ans = a * x * x + b * x + c;
    return _p(
      MathUnit.algebraicExpression,
      d,
      seed,
      'x = $x のとき、${_poly([(a, 'x²'), (b, 'x'), (c, '')])} の値を求めなさい。',
      '$ans',
      ['x に $x を代入する', '$a×($x)² ${_signed(b)}×($x) ${_signed(c)} = $ans'],
      '負の数を代入するときはかっこをつけよう。',
      '代入では、負の数はかっこに入れて計算ミスを防ぎます。',
    );
  }

  static MathProblem _expansion(_R r, int d, int seed) {
    if (d == 3) {
      final a = r.range(2, 4), b = r.nonzero(-6, 6);
      final c = r.range(2, 4), e = r.nonzero(-6, 6);
      final ans = _poly([(a * c, 'x²'), (a * e + b * c, 'x'), (b * e, '')]);
      return _p(
        MathUnit.expansion,
        d,
        seed,
        '(${_poly([(a, 'x'), (b, '')])})(${_poly([(c, 'x'), (e, '')])}) を展開しなさい。',
        ans,
        ['分配法則で4つの積を作る', '同類項をまとめて $ans'],
        '分配法則を2回使おう。',
        '(ax+b)(cx+d) は分配法則で acx² + (ad+bc)x + bd になります。',
      );
    }
    final a = r.nonzero(-8, 8), b = r.nonzero(-8, 8);
    final ans = _poly([(1, 'x²'), (a + b, 'x'), (a * b, '')]);
    return _p(
      MathUnit.expansion,
      d,
      seed,
      '(x ${_signed(a)})(x ${_signed(b)}) を展開しなさい。',
      ans,
      ['(x ${_signed(a)})(x ${_signed(b)}) = x² + (${a + b})x + ${a * b}'],
      '(x+a)(x+b) = x²+(a+b)x+ab。',
      '公式 (x+a)(x+b) = x²+(a+b)x+ab を使います。',
    );
  }

  static MathProblem _factorization(_R r, int d, int seed) {
    final a = r.nonzero(-8, 8), b = r.nonzero(-8, 8);
    if (d == 3) {
      final k = r.range(2, 5);
      final q = _poly([(k, 'x²'), (k * (a + b), 'x'), (k * a * b, '')]);
      final ans = '$k(x ${_signed(a)})(x ${_signed(b)})';
      return _p(
        MathUnit.factorization,
        d,
        seed,
        '$q を因数分解しなさい。',
        ans,
        ['まず共通因数 $k でくくる', '残りを (x ${_signed(a)})(x ${_signed(b)}) に分ける'],
        'まず共通因数を探そう。',
        '因数分解は「共通因数でくくる → 公式」の順が基本です。',
      );
    }
    final q = _poly([(1, 'x²'), (a + b, 'x'), (a * b, '')]);
    final ans = '(x ${_signed(a)})(x ${_signed(b)})';
    return _p(
      MathUnit.factorization,
      d,
      seed,
      '$q を因数分解しなさい。',
      ans,
      ['かけて ${a * b}、たして ${a + b} になる2数は $a と $b', 'よって $ans'],
      'かけて定数項、たして x の係数になる2数を探そう。',
      'x²+(a+b)x+ab = (x+a)(x+b) の逆向きです。',
    );
  }

  static MathProblem _linearEquation(_R r, int d, int seed) {
    final a = r.nonzero(2, 5 * d + 4) * (d >= 2 && r.coin() ? -1 : 1);
    final b = r.nonzero(-12 * d, 12 * d);
    if (d == 3 && r.coin()) {
      // Fractional solution: ax + b = c with x = p/q.
      final x = _F(r.nonzero(-9, 9), r.pick([2, 3, 4]));
      final c = _F(a, 1) * x + _F(b, 1);
      return _p(
        MathUnit.linearEquation,
        d,
        seed,
        '${_coef(a, 'x')} ${_signed(b)} = $c を解きなさい。',
        'x = $x',
        [
          '移項して ${_coef(a, 'x')} = ${_F(c.n - b * c.d, c.d)}',
          '両辺を $a でわって x = $x',
        ],
        '移項して x の係数でわろう。',
        '等式の性質を使い、x だけの形に変形します。',
      );
    }
    final x = r.nonzero(-10, 12);
    final c = a * x + b;
    return _p(
      MathUnit.linearEquation,
      d,
      seed,
      '${_coef(a, 'x')} ${_signed(b)} = $c を解きなさい。',
      'x = $x',
      ['移項して ${_coef(a, 'x')} = ${c - b}', '両辺を $a でわって x = $x'],
      '移項して x の係数でわろう。',
      '等式の性質を使い、x だけの形に変形します。',
    );
  }

  static MathProblem _quadraticEquation(_R r, int d, int seed) {
    var r1 = r.nonzero(-8, 9);
    var r2 = r.nonzero(-8, 9);
    if (r2 == r1) r2 += 1;
    final q = _poly([(1, 'x²'), (-(r1 + r2), 'x'), (r1 * r2, '')]);
    final lo = math.min(r1, r2), hi = math.max(r1, r2);
    return _p(
      MathUnit.quadraticEquation,
      d,
      seed,
      '$q = 0 を解きなさい。',
      'x = $lo, $hi',
      [
        '因数分解して (x ${_signed(-r1)})(x ${_signed(-r2)}) = 0',
        'x = $r1 または x = $r2',
      ],
      '因数分解できないか考えよう。',
      'AB = 0 なら A = 0 または B = 0 です。',
    );
  }

  static MathProblem _simultaneous(_R r, int d, int seed) {
    final x = r.range(-6, 8), y = r.range(-6, 8);
    int a, b, c, e;
    do {
      a = r.nonzero(-4, 5);
      b = r.nonzero(-4, 5);
      c = r.nonzero(-4, 5);
      e = r.nonzero(-4, 5);
    } while (a * e - b * c == 0);
    final p = a * x + b * y, q = c * x + e * y;
    return _p(
      MathUnit.simultaneousEquations,
      d,
      seed,
      '連立方程式 { ${_poly([(a, 'x'), (b, 'y')])} = $p, ${_poly([(c, 'x'), (e, 'y')])} = $q } を解きなさい。',
      'x = $x, y = $y',
      ['加減法（または代入法）で一方の文字を消去する', 'x = $x、y = $y'],
      '文字を1つ消去しよう。',
      '加減法では、係数をそろえて辺々たす・ひくことで文字を1つ消去します。',
    );
  }

  static MathProblem _inequality(_R r, int d, int seed) {
    final bound = r.range(-8, 10);
    var a = r.nonzero(2, 6);
    if (d >= 2 && r.coin()) a = -a;
    final b = r.nonzero(-10, 10);
    final c = a * bound + b;
    final greater = r.coin();
    final op = greater ? '>' : '<';
    final ansOp = a > 0 ? op : (greater ? '<' : '>');
    return _p(
      MathUnit.inequality,
      d,
      seed,
      '${_coef(a, 'x')} ${_signed(b)} $op $c を解きなさい。',
      'x $ansOp $bound',
      [
        '移項して ${_coef(a, 'x')} $op ${c - b}',
        a < 0 ? '負の数でわるので不等号の向きが変わる' : '正の数でわるので不等号の向きはそのまま',
        'x $ansOp $bound',
      ],
      a < 0 ? '負の数でわるときの不等号に注意。' : '方程式と同じように移項しよう。',
      '不等式では、負の数をかけたりわったりすると不等号の向きが逆になります。',
    );
  }

  static MathProblem _linearFunction(_R r, int d, int seed) {
    final a = r.nonzero(-5, 6), b = r.nonzero(-8, 9);
    if (r.coin()) {
      final x1 = r.range(-4, 5);
      final y1 = a * x1 + b;
      return _p(
        MathUnit.linearFunction,
        d,
        seed,
        '傾きが $a で、点 ($x1, $y1) を通る直線の式を求めなさい。',
        'y = ${_poly([(a, 'x'), (b, '')])}',
        ['y = ${_coef(a, 'x')} + b に点の座標を代入する', 'b = $b'],
        'y = ax + b に代入しよう。',
        '一次関数の式は y = ax + b（a: 傾き、b: 切片）です。',
      );
    }
    final x = r.range(-6, 8);
    final y = a * x + b;
    return _p(
      MathUnit.linearFunction,
      d,
      seed,
      'y = ${_poly([(a, 'x'), (b, '')])} について、x = $x のときの y の値を求めなさい。',
      '$y',
      ['x に $x を代入する', 'y = $a×($x) ${_signed(b)} = $y'],
      'x に代入しよう。',
      '関数の値は、x に数を代入して計算します。',
    );
  }

  static MathProblem _quadraticFunction(_R r, int d, int seed) {
    final p = r.range(-6, 7), q = r.range(-8, 9);
    final a = d == 1 ? 1 : r.pick([1, 2, -1, -2]);
    final expr = '${_coef(a, '')}(x ${_signed(-p)})² ${_signed(q)}'
        .replaceAll('1(', '(')
        .replaceAll('-1(', '-(');
    if (r.coin()) {
      return _p(
        MathUnit.quadraticFunction,
        d,
        seed,
        'y = $expr の頂点の座標を求めなさい。',
        '($p, $q)',
        ['y = a(x - p)² + q の頂点は (p, q)', '頂点は ($p, $q)'],
        '平方完成の形から読み取ろう。',
        'y = a(x-p)²+q のグラフの頂点は (p, q)、軸は x = p です。',
      );
    }
    final x = r.range(-5, 7);
    final y = a * (x - p) * (x - p) + q;
    return _p(
      MathUnit.quadraticFunction,
      d,
      seed,
      'y = $expr について、x = $x のときの y の値を求めなさい。',
      '$y',
      ['x に $x を代入する', 'y = $y'],
      '代入して計算しよう。',
      '関数の値は x に代入して求めます。',
    );
  }

  static const _specialTrig = <(int, String, String, String)>[
    // angle, sin, cos, tan
    (30, '1/2', '√3/2', '1/√3'),
    (45, '1/√2', '1/√2', '1'),
    (60, '√3/2', '1/2', '√3'),
  ];

  static MathProblem _trigRatio(_R r, int d, int seed) {
    if (r.coin()) {
      final (angle, sin, cos, tan) = r.pick(_specialTrig);
      final which = r.pick(['sin', 'cos', 'tan']);
      final ans = which == 'sin'
          ? sin
          : which == 'cos'
          ? cos
          : tan;
      return _p(
        MathUnit.trigRatio,
        d,
        seed,
        '$which $angle° の値を求めなさい。',
        ans,
        ['$which $angle° = $ans'],
        '30°・45°・60°の直角三角形を思い出そう。',
        '特別な角の三角比は、1:2:√3 と 1:1:√2 の三角形から求められます。',
      );
    }
    final triples = [(3, 4, 5), (5, 12, 13), (8, 15, 17), (7, 24, 25)];
    final (opp, adj, hyp) = r.pick(triples);
    final k = r.range(1, d + 1);
    final which = r.pick(['sin', 'cos', 'tan']);
    final ans = switch (which) {
      'sin' => '${_F(opp, hyp)}',
      'cos' => '${_F(adj, hyp)}',
      _ => '${_F(opp, adj)}',
    };
    return _p(
      MathUnit.trigRatio,
      d,
      seed,
      '直角三角形で、角 A の対辺が ${opp * k}、隣辺が ${adj * k}、斜辺が ${hyp * k} のとき、$which A の値を求めなさい。',
      ans,
      [
        switch (which) {
          'sin' => 'sin A = 対辺/斜辺 = ${opp * k}/${hyp * k}',
          'cos' => 'cos A = 隣辺/斜辺 = ${adj * k}/${hyp * k}',
          _ => 'tan A = 対辺/隣辺 = ${opp * k}/${adj * k}',
        },
        '約分して $ans',
      ],
      'sin=対辺/斜辺、cos=隣辺/斜辺、tan=対辺/隣辺。',
      '三角比は直角三角形の辺の比で定義されます。',
    );
  }

  static MathProblem _trigFunction(_R r, int d, int seed) {
    // (expression, answer)
    final cases = <(String, String, String)>[
      ('sin 150°', '1/2', 'sin(180°-θ) = sin θ なので sin 150° = sin 30°'),
      ('cos 120°', '-1/2', 'cos(180°-θ) = -cos θ なので cos 120° = -cos 60°'),
      ('tan 135°', '-1', 'tan(180°-θ) = -tan θ なので tan 135° = -tan 45°'),
      ('sin 210°', '-1/2', 'sin(180°+θ) = -sin θ なので sin 210° = -sin 30°'),
      ('cos 225°', '-1/√2', 'cos(180°+θ) = -cos θ なので cos 225° = -cos 45°'),
      ('sin 90°', '1', '単位円で 90° の点は (0, 1)'),
      ('cos 180°', '-1', '単位円で 180° の点は (-1, 0)'),
      ('tan 60°', '√3', 'tan 60° = √3'),
      if (d >= 2) ('sin (-30°)', '-1/2', 'sin(-θ) = -sin θ'),
      if (d >= 2) ('cos (-60°)', '1/2', 'cos(-θ) = cos θ'),
      if (d >= 3)
        ('sin 390°', '1/2', 'sin(θ+360°) = sin θ なので sin 390° = sin 30°'),
      if (d >= 3)
        ('cos 420°', '1/2', 'cos(θ+360°) = cos θ なので cos 420° = cos 60°'),
    ];
    final (expr, ans, how) = r.pick(cases);
    return _p(
      MathUnit.trigFunction,
      d,
      seed,
      '$expr の値を求めなさい。',
      ans,
      [how, 'よって $ans'],
      '単位円の上で考えよう。',
      '三角関数は単位円上の点の座標で定義され、周期や対称性で鋭角の場合に帰着できます。',
    );
  }

  static MathProblem _expLog(_R r, int d, int seed) {
    final kind = r.range(0, d == 1 ? 1 : 2);
    switch (kind) {
      case 0:
        final base = r.pick([2, 3, 5, 10]);
        final k = r.range(2, base == 2 ? 6 : 4);
        final v = math.pow(base, k).round();
        return _p(
          MathUnit.expLog,
          d,
          seed,
          'log${_sub(base)} $v の値を求めなさい。',
          '$k',
          ['$v = $base^$k', 'log${_sub(base)} $v = $k'],
          '真数を底の累乗で表そう。',
          'log_a (a^k) = k です。',
        );
      case 1:
        final base = r.pick([2, 3, 5]);
        final k = r.range(2, 6);
        final v = math.pow(base, k).round();
        return _p(
          MathUnit.expLog,
          d,
          seed,
          '$base^x = $v を満たす x を求めなさい。',
          '$k',
          ['$v = $base^$k と表せる', 'x = $k'],
          '右辺を底の累乗で表そう。',
          '指数方程式は、両辺の底をそろえて指数を比べます。',
        );
      default:
        final a = r.pick([2, 3, 5, 7]);
        return _p(
          MathUnit.expLog,
          d,
          seed,
          '${a * a}^(1/2) の値を求めなさい。',
          '$a',
          ['${a * a}^(1/2) = √${a * a} = $a'],
          'a^(1/2) = √a。',
          '分数指数 a^(1/2) は √a を表します。',
        );
    }
  }

  static MathProblem _plane(_R r, int d, int seed) {
    final kind = r.range(0, 2);
    switch (kind) {
      case 0:
        final a = r.range(25, 80), b = r.range(25, 80);
        final c = 180 - a - b;
        if (c <= 0) return _plane(r, d, seed);
        return _p(
          MathUnit.planeGeometry,
          d,
          seed,
          '三角形の2つの内角が $a° と $b° のとき、残りの内角を求めなさい。',
          '$c°',
          ['内角の和は 180°', '180 - $a - $b = $c'],
          '三角形の内角の和は180°。',
          '三角形の内角の和は常に 180° です。',
        );
      case 1:
        final n = r.pick([3, 4, 5, 6, 8, 9, 10, 12]);
        final ans = (n - 2) * 180 ~/ n;
        return _p(
          MathUnit.planeGeometry,
          d,
          seed,
          '正$n角形の1つの内角の大きさを求めなさい。',
          '$ans°',
          [
            '内角の和は ($n-2)×180 = ${(n - 2) * 180}°',
            '${(n - 2) * 180} ÷ $n = $ans',
          ],
          '内角の和の公式を使おう。',
          'n 角形の内角の和は (n-2)×180° です。',
        );
      default:
        final base = r.range(3, 9 * d + 6), h = r.range(2, 8 * d + 4);
        final area = _F(base * h, 2);
        return _p(
          MathUnit.planeGeometry,
          d,
          seed,
          '底辺が $base cm、高さが $h cm の三角形の面積を求めなさい。',
          '${area}cm²',
          ['面積 = 底辺 × 高さ ÷ 2', '$base × $h ÷ 2 = $area'],
          '三角形の面積の公式。',
          '三角形の面積は 底辺×高さ÷2 です。',
        );
    }
  }

  static MathProblem _solid(_R r, int d, int seed) {
    final kind = r.range(0, d == 1 ? 1 : 3);
    switch (kind) {
      case 0:
        final a = r.range(2, 6 * d + 4), b = r.range(2, 6 * d + 4);
        final c = r.range(2, 6 * d + 4);
        return _p(
          MathUnit.solidGeometry,
          d,
          seed,
          '縦 $a cm、横 $b cm、高さ $c cm の直方体の体積を求めなさい。',
          '${a * b * c}cm³',
          ['体積 = 縦 × 横 × 高さ', '$a × $b × $c = ${a * b * c}'],
          '直方体の体積の公式。',
          '直方体の体積は 縦×横×高さ です。',
        );
      case 1:
        final rad = r.range(2, 8), h = r.range(2, 12);
        return _p(
          MathUnit.solidGeometry,
          d,
          seed,
          '底面の半径が $rad cm、高さが $h cm の円柱の体積を π を使って表しなさい。',
          '${rad * rad * h}πcm³',
          ['体積 = πr²h', 'π × $rad² × $h = ${rad * rad * h}π'],
          '円柱の体積は πr²h。',
          '円柱の体積は 底面積×高さ = πr²h です。',
        );
      case 2:
        final rad = r.range(2, 8), h = r.pick([3, 6, 9, 12]);
        final coef = rad * rad * h ~/ 3;
        return _p(
          MathUnit.solidGeometry,
          d,
          seed,
          '底面の半径が $rad cm、高さが $h cm の円錐の体積を π を使って表しなさい。',
          '$coefπcm³',
          ['体積 = (1/3)πr²h', '(1/3) × π × $rad² × $h = $coefπ'],
          '円錐は円柱の 1/3。',
          '円錐の体積は同じ底面・高さの円柱の 1/3 です。',
        );
      default:
        final rad = r.pick([3, 6]);
        final coef = 4 * rad * rad * rad ~/ 3;
        return _p(
          MathUnit.solidGeometry,
          d,
          seed,
          '半径 $rad cm の球の体積を π を使って表しなさい。',
          '$coefπcm³',
          ['体積 = (4/3)πr³', '(4/3) × π × $rad³ = $coefπ'],
          '球の体積は (4/3)πr³。',
          '球の体積の公式は (4/3)πr³、表面積は 4πr² です。',
        );
    }
  }

  static MathProblem _circle(_R r, int d, int seed) {
    final rad = r.range(2, 12);
    final kind = r.range(0, d == 1 ? 1 : 2);
    switch (kind) {
      case 0:
        return _p(
          MathUnit.circle,
          d,
          seed,
          '半径 $rad cm の円の円周の長さを π を使って表しなさい。',
          '${2 * rad}πcm',
          ['円周 = 2πr', '2 × π × $rad = ${2 * rad}π'],
          '円周の公式は 2πr。',
          '円周は 2πr、面積は πr² です。',
        );
      case 1:
        return _p(
          MathUnit.circle,
          d,
          seed,
          '半径 $rad cm の円の面積を π を使って表しなさい。',
          '${rad * rad}πcm²',
          ['面積 = πr²', 'π × $rad² = ${rad * rad}π'],
          '面積の公式は πr²。',
          '円の面積は πr² です。',
        );
      default:
        final angle = r.pick([30, 45, 60, 90, 120, 180]);
        final coef = _F(rad * rad * angle, 360);
        return _p(
          MathUnit.circle,
          d,
          seed,
          '半径 $rad cm、中心角 $angle° の扇形の面積を π を使って表しなさい。',
          '$coefπcm²',
          ['扇形の面積 = πr² × (中心角/360)', 'π × $rad² × $angle/360 = $coefπ'],
          '円全体の何分のいくつか考えよう。',
          '扇形の面積は、円の面積に 中心角/360 をかけたものです。',
        );
    }
  }

  static MathProblem _pythagoras(_R r, int d, int seed) {
    final triples = [
      (3, 4, 5),
      (5, 12, 13),
      (8, 15, 17),
      (7, 24, 25),
      (20, 21, 29),
    ];
    final (a, b, c) = r.pick(triples);
    final k = r.range(1, d + 1);
    if (r.coin()) {
      return _p(
        MathUnit.pythagoras,
        d,
        seed,
        '直角三角形の直角をはさむ2辺が ${a * k} cm と ${b * k} cm のとき、斜辺の長さを求めなさい。',
        '${c * k}cm',
        ['斜辺² = ${a * k}² + ${b * k}² = ${c * c * k * k}', '斜辺 = ${c * k}'],
        'a² + b² = c²。',
        '三平方の定理: 直角をはさむ2辺の平方の和は斜辺の平方に等しい。',
      );
    }
    return _p(
      MathUnit.pythagoras,
      d,
      seed,
      '直角三角形の斜辺が ${c * k} cm、他の1辺が ${a * k} cm のとき、残りの辺の長さを求めなさい。',
      '${b * k}cm',
      ['残りの辺² = ${c * k}² - ${a * k}² = ${b * b * k * k}', '残りの辺 = ${b * k}'],
      '斜辺の平方から引こう。',
      '三平方の定理を変形して、辺の長さを求めます。',
    );
  }

  static MathProblem _probability(_R r, int d, int seed) {
    final kind = r.range(0, 2);
    switch (kind) {
      case 0:
        final red = r.range(1, 8), blue = r.range(1, 8);
        final ans = _F(red, red + blue);
        return _p(
          MathUnit.probability,
          d,
          seed,
          '袋の中に赤玉が $red 個、青玉が $blue 個入っている。1個取り出すとき、赤玉である確率を求めなさい。',
          '$ans',
          [
            '玉は全部で ${red + blue} 個',
            '赤玉は $red 個なので確率は $red/${red + blue} = $ans',
          ],
          '確率 = あてはまる場合 ÷ 全体の場合。',
          '確率は「あてはまる場合の数 ÷ 起こりうるすべての場合の数」です。',
        );
      case 1:
        final target = r.pick([
          ('偶数の目', 3),
          ('3の倍数の目', 2),
          ('5以上の目', 2),
          ('1の目', 1),
        ]);
        final ans = _F(target.$2, 6);
        return _p(
          MathUnit.probability,
          d,
          seed,
          'さいころを1回投げるとき、${target.$1}が出る確率を求めなさい。',
          '$ans',
          ['出る目は6通り', '${target.$1}は ${target.$2} 通りなので ${target.$2}/6 = $ans'],
          'さいころの目は6通り。',
          '同様に確からしいとき、確率は場合の数の比で求められます。',
        );
      default:
        final n = r.range(2, 4);
        final ans = _F(1, math.pow(2, n).round());
        return _p(
          MathUnit.probability,
          d,
          seed,
          '硬貨を $n 回投げるとき、すべて表が出る確率を求めなさい。',
          '$ans',
          ['表の出方は各回 1/2', '(1/2)^$n = $ans'],
          '各回の確率をかけよう。',
          '独立な事象がすべて起こる確率は、それぞれの確率の積です。',
        );
    }
  }

  static MathProblem _statistics(_R r, int d, int seed) {
    final n = r.pick([5, 7]);
    final mean = r.range(5, 20);
    // Build data with the chosen mean: deviations summing to 0.
    final data = <int>[];
    var devSum = 0;
    for (var i = 0; i < n - 1; i++) {
      final dev = r.range(-4, 4);
      data.add(mean + dev);
      devSum += dev;
    }
    data.add(mean - devSum);
    if (data.any((v) => v < 1 || v > 40)) return _statistics(r, d, seed);
    final kind = r.range(0, d >= 3 ? 2 : 1);
    final sorted = List.of(data)..sort();
    switch (kind) {
      case 0:
        return _p(
          MathUnit.statistics,
          d,
          seed,
          'データ ${data.join(', ')} の平均値を求めなさい。',
          '$mean',
          ['合計は ${mean * n}', '${mean * n} ÷ $n = $mean'],
          '合計を個数でわろう。',
          '平均値は「合計 ÷ データの個数」です。',
        );
      case 1:
        final median = sorted[n ~/ 2];
        return _p(
          MathUnit.statistics,
          d,
          seed,
          'データ ${data.join(', ')} の中央値を求めなさい。',
          '$median',
          ['小さい順に並べると ${sorted.join(', ')}', '真ん中の値は $median'],
          '小さい順に並べよう。',
          '中央値は、データを小さい順に並べたときの真ん中の値です。',
        );
      default:
        final variance =
            data.map((v) => (v - mean) * (v - mean)).reduce((a, b) => a + b) /
            n;
        return _p(
          MathUnit.statistics,
          d,
          seed,
          'データ ${data.join(', ')} の分散を求めなさい。',
          _fmtNum(variance),
          ['平均値は $mean', '偏差の2乗の平均をとると ${_fmtNum(variance)}'],
          '分散は偏差の2乗の平均。',
          '分散は「(各データ - 平均)² の平均」で、散らばりの大きさを表します。',
        );
    }
  }

  static String _sub(int n) =>
      '$n'.split('').map((c) => '₀₁₂₃₄₅₆₇₈₉'[int.parse(c)]).join();

  static int _fact(int n) => n <= 1 ? 1 : n * _fact(n - 1);
  static int _perm(int n, int k) => k == 0 ? 1 : n * _perm(n - 1, k - 1);
  static int _comb(int n, int k) => _perm(n, k) ~/ _fact(k);

  static MathProblem _combinatorics(_R r, int d, int seed) {
    final kind = r.range(0, 2);
    switch (kind) {
      case 0:
        final n = r.range(4, 5 + 2 * d);
        return _p(
          MathUnit.combinatorics,
          d,
          seed,
          '異なる $n 冊の本を1列に並べる方法は何通りあるか求めなさい。',
          '${_fact(n)}通り',
          [
            '並べ方は ${List.generate(n, (i) => n - i).join(' × ')} 通り',
            'よって ${_fact(n)} 通り',
          ],
          '階乗で考えよう。',
          '異なる n 個の並べ方は n! 通りです。',
        );
      case 1:
        final n = r.range(5, 6 + 2 * d), k = r.range(2, 3);
        return _p(
          MathUnit.combinatorics,
          d,
          seed,
          '$n 人の中から $k 人を選んで1列に並べる方法は何通りあるか求めなさい。',
          '${_perm(n, k)}通り',
          ['順列 ${n}P$k = ${List.generate(k, (i) => n - i).join(' × ')} = ${_perm(n, k)}'],
          '順序が関係するので順列。',
          '順列 nPk は n×(n-1)×… を k 個かけたものです。',
        );
      default:
        final n = r.range(5, 7 + 2 * d), k = r.range(2, 3);
        return _p(
          MathUnit.combinatorics,
          d,
          seed,
          '$n 人の中から $k 人の委員を選ぶ方法は何通りあるか求めなさい。',
          '${_comb(n, k)}通り',
          ['組合せ ${n}C$k = ${_perm(n, k)} ÷ ${_fact(k)} = ${_comb(n, k)}'],
          '順序が関係しないので組合せ。',
          '組合せ nCk = nPk ÷ k! です。',
        );
    }
  }

  static MathProblem _sequence(_R r, int d, int seed) {
    if (r.coin()) {
      final a = r.range(1, 12), diff = r.nonzero(-5, 8), n = r.range(6, 15);
      if (r.coin()) {
        final ans = a + (n - 1) * diff;
        return _p(
          MathUnit.sequence,
          d,
          seed,
          '初項 $a、公差 $diff の等差数列の第 $n 項を求めなさい。',
          '$ans',
          ['第 n 項 = $a + (n-1)×($diff)', 'n = $n を代入して $ans'],
          '等差数列の一般項 a+(n-1)d。',
          '等差数列の第 n 項は 初項+(n-1)×公差 です。',
        );
      }
      final ans = n * (2 * a + (n - 1) * diff) ~/ 2;
      return _p(
        MathUnit.sequence,
        d,
        seed,
        '初項 $a、公差 $diff の等差数列の初項から第 $n 項までの和を求めなさい。',
        '$ans',
        ['和 = n{2a+(n-1)d}/2 に代入する', 'よって $ans'],
        '等差数列の和の公式。',
        '等差数列の和は n(初項+末項)/2 でも求められます。',
      );
    }
    final a = r.range(1, 6), ratio = r.pick([2, 3, -2]), n = r.range(4, 7);
    final ans = a * math.pow(ratio, n - 1).round();
    return _p(
      MathUnit.sequence,
      d,
      seed,
      '初項 $a、公比 $ratio の等比数列の第 $n 項を求めなさい。',
      '$ans',
      ['第 n 項 = $a × ($ratio)^(n-1)', 'n = $n を代入して $ans'],
      '等比数列の一般項 ar^(n-1)。',
      '等比数列の第 n 項は 初項×公比^(n-1) です。',
    );
  }

  static MathProblem _vector(_R r, int d, int seed) {
    final a = (r.range(-6, 7), r.range(-6, 7));
    final b = (r.range(-6, 7), r.range(-6, 7));
    final kind = r.range(0, d == 1 ? 1 : 2);
    switch (kind) {
      case 0:
        final ans = '(${a.$1 + b.$1}, ${a.$2 + b.$2})';
        return _p(
          MathUnit.vector,
          d,
          seed,
          'ベクトル a = (${a.$1}, ${a.$2})、b = (${b.$1}, ${b.$2}) のとき、a + b の成分を求めなさい。',
          ans,
          ['成分ごとにたす', 'a + b = $ans'],
          '成分ごとに計算しよう。',
          'ベクトルの和は成分ごとにたします。',
        );
      case 1:
        final ans = a.$1 * b.$1 + a.$2 * b.$2;
        return _p(
          MathUnit.vector,
          d,
          seed,
          'ベクトル a = (${a.$1}, ${a.$2})、b = (${b.$1}, ${b.$2}) の内積 a・b を求めなさい。',
          '$ans',
          ['a・b = ${a.$1}×${b.$1} + ${a.$2}×${b.$2}', 'よって $ans'],
          '内積は成分の積の和。',
          '内積は a₁b₁ + a₂b₂ で求められます。',
        );
      default:
        final triples = [(3, 4, 5), (5, 12, 13), (8, 15, 17)];
        final (x, y, len) = r.pick(triples);
        final sx = r.coin() ? -x : x, sy = r.coin() ? -y : y;
        return _p(
          MathUnit.vector,
          d,
          seed,
          'ベクトル a = ($sx, $sy) の大きさ |a| を求めなさい。',
          '$len',
          ['|a| = √($sx² + $sy²) = √${len * len}', 'よって $len'],
          '大きさは成分の2乗の和の平方根。',
          'ベクトルの大きさは三平方の定理で求められます。',
        );
    }
  }

  static MathProblem _derivative(_R r, int d, int seed) {
    final a = r.range(1, 3), b = r.nonzero(-5, 6), c = r.nonzero(-8, 9);
    final e = r.nonzero(-9, 9);
    final f = _poly([(a, 'x³'), (b, 'x²'), (c, 'x'), (e, '')]);
    final fp = _poly([(3 * a, 'x²'), (2 * b, 'x'), (c, '')]);
    if (r.coin()) {
      return _p(
        MathUnit.derivative,
        d,
        seed,
        'f(x) = $f を微分しなさい。',
        fp,
        ['各項を微分する: (xⁿ)\' = n x^(n-1)', 'f\'(x) = $fp'],
        '項ごとに微分しよう。',
        '微分は項ごとに行い、定数項は 0 になります。',
      );
    }
    final x = r.range(-3, 4);
    final ans = 3 * a * x * x + 2 * b * x + c;
    return _p(
      MathUnit.derivative,
      d,
      seed,
      'f(x) = $f について、f\'($x) の値を求めなさい。',
      '$ans',
      ['f\'(x) = $fp', 'x = $x を代入して $ans'],
      'まず微分してから代入しよう。',
      '微分係数は、導関数に x の値を代入して求めます。',
    );
  }

  static MathProblem _integral(_R r, int d, int seed) {
    if (r.coin()) {
      final b = r.range(1, 4);
      final ans = b * b * b;
      return _p(
        MathUnit.integral,
        d,
        seed,
        '定積分 ∫[0→$b] 3x² dx の値を求めなさい。',
        '$ans',
        ['原始関数は x³', '[$b³ - 0³] = $ans'],
        '原始関数を求めて端点を代入しよう。',
        '定積分は 原始関数(上端) - 原始関数(下端) です。',
      );
    }
    final a = r.range(1, 4), c = r.nonzero(-6, 7);
    final lo = r.range(-2, 1), hi = lo + r.range(1, 4);
    // ∫ (2a x + c) dx = a x² + c x
    final ans = a * hi * hi + c * hi - (a * lo * lo + c * lo);
    return _p(
      MathUnit.integral,
      d,
      seed,
      '定積分 ∫[$lo→$hi] ${_poly([(2 * a, 'x'), (c, '')])} dx の値を求めなさい。',
      '$ans',
      [
        '原始関数は ${_poly([(a, 'x²'), (c, 'x')])}',
        '上端 $hi と下端 $lo を代入して引くと $ans',
      ],
      '原始関数を求めて端点を代入しよう。',
      '定積分は 原始関数(上端) - 原始関数(下端) です。',
    );
  }

  // ---- auto-grading ----

  /// Grade [input] against [problem]'s model answer. Accepts numeric
  /// and fraction equivalents (2/4 = 1/2), `x = 3` vs `3`, multi-part
  /// answers in any order, inequalities (including flipped sides),
  /// and polynomial expressions equivalent for all x.
  static bool checkAnswer(MathProblem problem, String input) =>
      answersEquivalent(problem.answer, input);

  static bool answersEquivalent(String expected, String input) {
    final e = _normalize(expected);
    final i = _normalize(input);
    if (e.isEmpty || i.isEmpty) return false;
    if (e == i) return true;

    // Inequality: compare direction and bound.
    final eIneq = _parseInequality(e);
    if (eIneq != null) {
      final iIneq = _parseInequality(i);
      if (iIneq == null) return false;
      return eIneq.$1 == iIneq.$1 && _close(eIneq.$2, iIneq.$2);
    }

    final eBody = _stripAssignment(e);
    final iBody = _stripAssignment(i);

    // Multi-part (x = 2, 3 / (3, 4)): compare as numeric multisets.
    if (eBody.contains(',')) {
      final eParts = eBody.split(',').map((s) => evaluate(s)).toList();
      final iParts = iBody
          .replaceAll('(', '')
          .replaceAll(')', '')
          .split(',')
          .map((s) => evaluate(_stripAssignment(s)))
          .toList();
      if (eParts.any((v) => v == null) ||
          iParts.any((v) => v == null) ||
          eParts.length != iParts.length) {
        return false;
      }
      final es = eParts.cast<double>().toList()..sort();
      final is_ = iParts.cast<double>().toList()..sort();
      for (var k = 0; k < es.length; k++) {
        if (!_close(es[k], is_[k])) return false;
      }
      return true;
    }

    final eVal = evaluate(eBody.replaceAll('(', '').replaceAll(')', ''));
    final iVal = evaluate(iBody.replaceAll('(', '').replaceAll(')', ''));
    if (eVal != null && iVal != null) return _close(eVal, iVal);

    // Expression equivalence (polynomials etc.): sample several x.
    var sampled = false;
    for (final x in const [0.7, 1.3, -2.1, 3.7]) {
      final ev = evaluate(eBody, x: x);
      final iv = evaluate(iBody, x: x);
      if (ev == null || iv == null) return false;
      sampled = true;
      if (!_close(ev, iv)) return false;
    }
    return sampled;
  }

  static bool _close(double a, double b) =>
      (a - b).abs() <= 1e-6 + 1e-4 * b.abs();

  static String _normalize(String s) {
    var t = s.trim();
    // Full-width -> half-width for digits/letters/symbols.
    t = String.fromCharCodes(
      t.runes.map((r) {
        if (r >= 0xFF10 && r <= 0xFF19) return r - 0xFF10 + 0x30;
        if (r >= 0xFF21 && r <= 0xFF3A) return r - 0xFF21 + 0x41;
        if (r >= 0xFF41 && r <= 0xFF5A) return r - 0xFF41 + 0x61;
        return r;
      }),
    );
    t = t
        .replaceAll('−', '-')
        .replaceAll('－', '-')
        .replaceAll('＋', '+')
        .replaceAll('×', '*')
        .replaceAll('÷', '/')
        .replaceAll('＝', '=')
        .replaceAll('，', ',')
        .replaceAll('、', ',')
        .replaceAll('≦', '<=')
        .replaceAll('≧', '>=')
        .replaceAll('°', '')
        .replaceAll(RegExp(r'(cm²|cm³|cm|m²|m³|通り|個|人|円)$'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    // Mixed number "1 1/2" -> "(1+1/2)".
    t = t.replaceAllMapped(
      RegExp(r'^(-?\d+) (\d+)/(\d+)$'),
      (m) => '(${m[1]}+${m[2]}/${m[3]})',
    );
    return t.replaceAll(' ', '');
  }

  static String _stripAssignment(String s) {
    final m = RegExp(r'^[a-zA-Z]\s*=\s*(.+)$').firstMatch(s);
    return m?.group(1) ?? s;
  }

  /// Returns (operator, bound) normalised to `x <op> bound`, or null.
  static (String, double)? _parseInequality(String s) {
    final m = RegExp(r'^(.+?)(<=|>=|<|>)(.+)$').firstMatch(s);
    if (m == null) return null;
    final lhs = m.group(1)!, op = m.group(2)!, rhs = m.group(3)!;
    const flip = {'<': '>', '>': '<', '<=': '>=', '>=': '<='};
    if (lhs == 'x') {
      final v = evaluate(rhs);
      return v == null ? null : (op, v);
    }
    if (rhs == 'x') {
      final v = evaluate(lhs);
      return v == null ? null : (flip[op]!, v);
    }
    return null;
  }

  /// Evaluate an arithmetic expression: + - * / ^ ( ), implicit
  /// multiplication (2x, 3π, (x+1)(x+2)), √, π/pi, and variable x
  /// when [x] is given. Returns null when unparseable.
  static double? evaluate(String raw, {double? x}) {
    var s = _normalize(raw)
        .replaceAll('π', 'pi')
        .replaceAll('²', '^2')
        .replaceAll('³', '^3');
    if (s.isEmpty) return null;
    try {
      final parser = _ExprParser(s, x);
      final v = parser.parseExpr();
      if (!parser.atEnd || v.isNaN || v.isInfinite) return null;
      return v;
    } catch (_) {
      return null;
    }
  }
}

class _ExprParser {
  _ExprParser(this.s, this.x);
  final String s;
  final double? x;
  int pos = 0;
  bool get atEnd => pos >= s.length;
  String get _peek => atEnd ? '' : s[pos];

  double parseExpr() {
    var v = _parseTerm();
    while (_peek == '+' || _peek == '-') {
      final op = s[pos++];
      final rhs = _parseTerm();
      v = op == '+' ? v + rhs : v - rhs;
    }
    return v;
  }

  double _parseTerm() {
    var v = _parseFactor();
    while (true) {
      if (_peek == '*' || _peek == '/') {
        final op = s[pos++];
        final rhs = _parseFactor();
        if (op == '/' && rhs == 0) throw const FormatException('div0');
        v = op == '*' ? v * rhs : v / rhs;
      } else if (_startsPrimary()) {
        v *= _parseFactor(); // implicit multiplication
      } else {
        break;
      }
    }
    return v;
  }

  bool _startsPrimary() =>
      !atEnd &&
      (RegExp(r'[0-9.(√]').hasMatch(_peek) ||
          s.startsWith('pi', pos) ||
          s.startsWith('sqrt', pos) ||
          _peek == 'x');

  double _parseFactor() {
    var v = _parseUnary();
    if (_peek == '^') {
      pos++;
      final exp = _parseFactor(); // right-associative
      v = math.pow(v, exp).toDouble();
    }
    return v;
  }

  double _parseUnary() {
    if (_peek == '-') {
      pos++;
      return -_parseUnary();
    }
    if (_peek == '+') {
      pos++;
      return _parseUnary();
    }
    return _parsePrimary();
  }

  double _parsePrimary() {
    if (_peek == '(') {
      pos++;
      final v = parseExpr();
      if (_peek != ')') throw const FormatException('paren');
      pos++;
      return v;
    }
    if (_peek == '√') {
      pos++;
      return math.sqrt(_parsePrimary());
    }
    if (s.startsWith('sqrt', pos)) {
      pos += 4;
      return math.sqrt(_parsePrimary());
    }
    if (s.startsWith('pi', pos)) {
      pos += 2;
      return math.pi;
    }
    if (_peek == 'x') {
      if (x == null) throw const FormatException('no x');
      pos++;
      return x!;
    }
    final m = RegExp(r'\d+(?:\.\d+)?|\.\d+').matchAsPrefix(s, pos);
    if (m == null) throw const FormatException('number');
    pos = m.end;
    return double.parse(m.group(0)!);
  }
}
