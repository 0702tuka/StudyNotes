import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studynote/services/math_calc.dart';
import 'package:studynote/ui/graph_tool.dart';
import 'package:studynote/ui/math_calc_screen.dart';
import 'package:studynote/ui/stats_tool.dart';

void main() {
  group('expression parser', () {
    test('implicit multiplication, power, params', () {
      expect(evalAt('2x+1', 3), 7);
      expect(evalAt('(x+1)(x-1)', 3), 8);
      expect(evalAt('a*x^2+b*x+c', 2, {'a': 1, 'b': -3, 'c': 2}), 0);
      expect(evalAt('xy', 0, {'x': 0, 'y': 5}), 0);
      expect(parseExpr('xy').eval({'x': 2, 'y': 3}), 6);
      expect(evalAt('-x^2', 3), -9);
      expect(evalAt('2^-2', 0), 0.25);
      expect(evalAt('2^3^2', 0), 512);
    });

    test('functions and constants', () {
      expect(evalAt('sin(pi/2)', 0), closeTo(1, 1e-12));
      expect(evalAt('cos(0)+tan(0)', 0), 1);
      expect(evalAt('log(1000)', 0), closeTo(3, 1e-12));
      expect(evalAt('ln(e)', 0), closeTo(1, 1e-12));
      expect(evalAt('sqrt(x)+abs(x)', 4), 6);
      expect(evalAt('exp(0)', 0), 1);
      expect(evalAt('1/x', 4), 0.25);
    });

    test('invalid input throws Japanese FormatException', () {
      expect(() => parseExpr(''), throwsFormatException);
      expect(() => parseExpr('x+'), throwsFormatException);
      expect(parseExpr('sin x').eval({'x': 0}), 0); // sinx = sin(x)
      expect(() => parseExpr('sin('), throwsFormatException);
      expect(() => parseExpr('(x+1'), throwsFormatException);
    });
  });

  group('graph analysis', () {
    test('intersections of parabola and line', () {
      final f = GraphFunction(expr: 'x^2');
      final g = GraphFunction(expr: 'x+2');
      final pts = findIntersections(f, g, const {});
      expect(pts.length, 2);
      expect(pts[0].$1, closeTo(-1, 1e-6));
      expect(pts[0].$2, closeTo(1, 1e-6));
      expect(pts[1].$1, closeTo(2, 1e-6));
      expect(pts[1].$2, closeTo(4, 1e-6));
    });

    test('no spurious intersection across a pole', () {
      final pts = findIntersections(
        GraphFunction(expr: '1/x'),
        GraphFunction(expr: '0'),
        const {},
      );
      expect(pts, isEmpty);
    });

    test('vertex, tangent, extrema, table', () {
      final v = quadraticVertex('x^2-4x+3', const {});
      expect(v, isNotNull);
      expect(v!.$1, 2);
      expect(v.$2, -1);
      expect(v.$3, 2);

      final (slope, intercept, y0) = tangentAt('x^2', 3, const {});
      expect(slope, closeTo(6, 1e-4));
      expect(y0, 9);
      expect(intercept, closeTo(-9, 1e-4));

      final extrema = findExtrema('x^3-3x', const {});
      expect(extrema.length, 2);
      expect(extrema[0].$3, isTrue); // max at x=-1
      expect(extrema[0].$1, closeTo(-1, 1e-3));
      expect(extrema[1].$3, isFalse); // min at x=1

      final table = coordinateTable('1/x', const {}, [-1, 0, 2]);
      expect(table[0].$2, -1);
      expect(table[1].$2, isNull);
      expect(table[2].$2, 0.5);
    });

    test('input kind detection', () {
      expect(parseGraphInput('y=2x+1').$1, GraphKind.function);
      expect(parseGraphInput('2x+1').$1, GraphKind.function);
      expect(parseGraphInput('x^2+y^2=r^2').$1, GraphKind.implicit);
      final ineq = parseGraphInput('y<2x+1');
      expect(ineq.$1, GraphKind.inequality);
      expect(ineq.$2, '2x+1');
      expect(ineq.$3, '<');
      expect(parseGraphInput('2x+1>=y').$3, '<=');
    });

    test('graph object data round-trip (JSON compatible)', () {
      final data = buildGraphObjectData(
        functions: [
          GraphFunction(expr: 'a*x^2+b', colorValue: 0xFFC62828, width: 3),
          GraphFunction(expr: 'x^2+y^2=r^2', kind: GraphKind.implicit),
          GraphFunction(
            expr: '2x+1',
            kind: GraphKind.inequality,
            relation: '>=',
          ),
        ],
        params: {'a': 2, 'b': -1, 'c': 0, 'r': 4},
        viewport: const GraphViewport(centerX: 1, centerY: -2, scale: 55),
      );
      final parsed = parseGraphObjectData(data);
      expect(parsed.functions.length, 3);
      expect(parsed.functions[0].expr, 'a*x^2+b');
      expect(parsed.functions[0].width, 3);
      expect(parsed.functions[1].kind, GraphKind.implicit);
      expect(parsed.functions[2].relation, '>=');
      expect(parsed.params['a'], 2);
      expect(parsed.viewport.scale, 55);
      // Tolerant of empty/legacy data.
      expect(parseGraphObjectData({}).functions, isNotEmpty);
    });
  });

  group('Rational', () {
    test('reduction, arithmetic, common denominator', () {
      expect(Rational.parse('2/4').toString(), '1/2');
      expect((Rational.parse('1/2') + Rational.parse('1/3')).toString(), '5/6');
      expect((Rational.parse('2/3') * Rational.parse('3/4')).toString(), '1/2');
      expect((Rational.parse('1/2') / Rational.parse('1/4')).toString(), '2');
      expect(Rational.parse('-1/-2').toString(), '1/2');
      expect(Rational.parse('2').pow(-2).toString(), '1/4');
      expect(
        commonDenominator([Rational.parse('1/6'), Rational.parse('1/4')]),
        BigInt.from(12),
      );
    });

    test('decimal conversion incl. repeating', () {
      expect(Rational.parse('0.75').toString(), '3/4');
      expect(Rational.parse('0.(3)').toString(), '1/3');
      expect(Rational.parse('0.1(6)').toString(), '1/6');
      expect(Rational.parse('1/3').toDecimalString(), '0.(3)');
      expect(Rational.parse('1/6').toDecimalString(), '0.1(6)');
      expect(Rational.parse('3/4').toDecimalString(), '0.75');
    });
  });

  group('math_calc', () {
    test('exact calculation with steps', () {
      expect(calculateExact('1/2+1/3').answer, '5/6');
      expect(calculateExact('(1/2+1/3)*6').answer, '5');
      expect(calculateExact('0.1+0.2').answer, '3/10');
      expect(calculateExact('sqrt(9)+2^3').answer, '11');
      expect(calculateExact('1/2+1/3').steps.join(), contains('通分'));
    });

    test('expand and factor', () {
      expect(expandCalc('(x+2)(x-3)').answer, 'x^2 - x - 6');
      expect(expandCalc('(2x+1)^2').answer, '4x^2 + 4x + 1');
      expect(factorCalc('x^2-5x+6').answer, '(x - 2)(x - 3)');
      expect(factorCalc('x^2-4').answer, '(x + 2)(x - 2)');
      expect(factorCalc('2x^2+4x').answer, 'x(2x + 4)');
      expect(factorCalc('x^2+1').answer, contains('因数分解できません'));
    });

    test('equations', () {
      expect(solveEquation('2x+3=7').answer, 'x = 2');
      expect(solveEquation('x^2-5x+6=0').answer, 'x = 2, 3');
      expect(solveEquation('x^2-2=0').answer, contains('√2'));
      expect(solveEquation('x^2+1=0').answer, '実数解なし');
      expect(solveSimultaneous('2x+3y=7\nx-y=1').answer, 'x = 2, y = 1');
      expect(solveSimultaneous('x+y=1;x+y=2').answer, contains('解なし'));
    });

    test('derivative and integral', () {
      expect(derivativeCalc('x^3-2x+1').answer, "f'(x) = 3x^2 - 2");
      expect(integralCalc('3x^2+2x').answer, 'x^3 + x^2 + C');
      expect(integralCalc('3x^2', from: '0', to: '2').answer, '8');
      expect(integralCalc('x', from: '0', to: '1').answer, '1/2');
    });

    test('sqrt simplify and trig/log special values', () {
      expect(simplifySqrtCalc('72').answer, '6√2');
      expect(simplifySqrtCalc('sqrt(16)').answer, '4');
      expect(trigLogCalc('sin(pi/6)').answer, '1/2');
      expect(trigLogCalc('cos(pi/4)').answer, '√2/2');
      expect(trigLogCalc('tan(pi/3)').answer, '√3');
      expect(trigLogCalc('sin(30deg)').answer, '1/2');
      expect(trigLogCalc('log(1000)').answer, '3');
      expect(convertDecimalFraction('0.(3)').answer, '1/3');
      expect(convertDecimalFraction('3/4').answer, '0.75');
    });
  });

  group('statistics', () {
    test('summary values', () {
      final s = summarize([10, 20, 20, 30, 40]);
      expect(s.mean, 24);
      expect(s.median, 20);
      expect(s.mode, [20]);
      expect(s.min, 10);
      expect(s.max, 40);
      expect(s.variance, closeTo(104, 1e-9));
      expect(s.sampleVariance, closeTo(130, 1e-9));
      expect(s.stdDev, closeTo(math.sqrt(104), 1e-9));
      expect(s.q1, 20);
      expect(s.q3, 30);
    });

    test('regression and correlation', () {
      final reg = regression([1, 2, 3, 4], [2, 4, 6, 8]);
      expect(reg.slope, closeTo(2, 1e-12));
      expect(reg.intercept, closeTo(0, 1e-12));
      expect(reg.correlation, closeTo(1, 1e-12));
      final neg = regression([1, 2, 3], [3, 2, 1]);
      expect(neg.correlation, closeTo(-1, 1e-12));
    });

    test('histogram bins cover all data', () {
      final bins = histogram([1, 2, 2, 3, 4, 5, 6, 7, 8, 9]);
      final total = bins.fold<int>(0, (a, b) => a + b.$3);
      expect(total, 10);
    });

    test('stats object data round-trip', () {
      final data = buildStatsObjectData(
        chart: StatsChart.scatter,
        labels: ['a'],
        values: [1, 2],
        xs: [1, 2],
        ys: [3, 4],
      );
      final parsed = parseStatsObjectData(data);
      expect(parsed.chart, StatsChart.scatter);
      expect(parsed.xs, [1, 2]);
      expect(parsed.ys, [3, 4]);
      expect(parseStatsObjectData({}).chart, StatsChart.bar);
    });
  });

  group('screens (widget smoke)', () {
    testWidgets('graph screen paints implicit/inequality and inserts', (
      tester,
    ) async {
      Map<String, dynamic>? inserted;
      await tester.pumpWidget(
        MaterialApp(
          home: GraphToolScreen(
            initialData: buildGraphObjectData(
              functions: [
                GraphFunction(expr: 'x^2+y^2=r^2', kind: GraphKind.implicit),
                GraphFunction(
                  expr: '2x+1',
                  kind: GraphKind.inequality,
                  relation: '<',
                ),
                GraphFunction(expr: 'sin(x)'),
              ],
            ),
            onInsert: (d) => inserted = d,
          ),
        ),
      );
      await tester.pump();
      expect(find.text('関数グラフ'), findsOneWidget);
      await tester.tap(find.text('ノートに挿入'));
      await tester.pump();
      expect(inserted, isNotNull);
      expect((inserted!['functions'] as List).length, 3);
    });

    testWidgets('stats screen paints every chart type', (tester) async {
      for (final chart in StatsChart.values) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 500,
                height: 320,
                child: StatsCanvas(
                  data: StatsObjectData(
                    title: 't',
                    chart: chart,
                    labels: const ['a', 'b', 'c'],
                    values: const [3, 7, 5],
                    xs: const [1, 2, 3],
                    ys: const [2, 5, 4],
                    colorValue: 0xFF1565C0,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull, reason: '$chart');
      }
      Map<String, dynamic>? inserted;
      await tester.pumpWidget(
        MaterialApp(home: StatsToolScreen(onInsert: (d) => inserted = d)),
      );
      await tester.pump();
      await tester.tap(find.text('ノートに挿入'));
      await tester.pump();
      expect(inserted?['chart'], 'bar');
    });

    testWidgets('math calc screen computes with steps', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: MathCalcScreen()));
      await tester.pump();
      await tester.tap(find.text('計算する'));
      await tester.pump();
      expect(find.text('5/6'), findsWidgets);
      expect(find.text('途中式'), findsOneWidget);
    });
  });
}
