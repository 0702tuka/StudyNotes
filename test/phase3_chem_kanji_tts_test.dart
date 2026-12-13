import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:studynote/data/elements.dart';
import 'package:studynote/data/kanji_data.dart';
import 'package:studynote/models/models.dart';
import 'package:studynote/services/chem_calc.dart';
import 'package:studynote/services/library_provider.dart';
import 'package:studynote/services/storage.dart';
import 'package:studynote/ui/chem_screen.dart';
import 'package:studynote/ui/kanji_screen.dart';
import 'package:studynote/ui/periodic_screen.dart';
import 'package:studynote/ui/tts_screen.dart';

void main() {
  group('periodic table data', () {
    test('has all 118 elements in atomic-number order', () {
      expect(allElements.length, 118);
      for (var i = 0; i < 118; i++) {
        expect(allElements[i].atomicNumber, i + 1);
      }
      expect(elementBySymbol['Fe']!.nameJa, '鉄');
      expect(elementBySymbol['Og']!.atomicNumber, 118);
      expect(elementByNumber(1)!.symbol, 'H');
      expect(elementByNumber(119), isNull);
    });

    test('grid positions are unique and inside 18x9', () {
      final seen = <(int, int)>{};
      for (final e in allElements) {
        expect(e.gridColumn, inInclusiveRange(1, 18), reason: e.symbol);
        expect(e.gridRow, inInclusiveRange(1, 9), reason: e.symbol);
        expect(seen.add((e.gridRow, e.gridColumn)), isTrue, reason: e.symbol);
      }
    });

    test('search by symbol, name and number', () {
      expect(searchElements('Fe').single.nameJa, '鉄');
      expect(searchElements('鉄').single.symbol, 'Fe');
      expect(searchElements('26').single.symbol, 'Fe');
      expect(searchElements('').length, 118);
    });

    test('electron configurations', () {
      expect(electronConfigurationFor(11), '[Ne] 3s¹');
      expect(electronConfigurationFor(26), '[Ar] 4s² 3d⁶');
      expect(electronConfigurationFor(29), '[Ar] 4s¹ 3d¹⁰'); // Cu exception
      expect(shellElectrons(11), [2, 8, 1]);
      for (final e in allElements) {
        final total = shellElectrons(e.atomicNumber).fold(0, (a, b) => a + b);
        expect(total, e.atomicNumber, reason: e.symbol);
      }
    });

    test('note insertion data and flashcard', () {
      final data = periodicNoteData([elementBySymbol['Fe']!]);
      expect(data['kind'], 'periodic');
      expect(data['symbols'], ['Fe']);
      final card = elementFlashcard(elementBySymbol['Fe']!);
      expect(card.front, contains('Fe'));
      expect(card.back, contains('鉄'));
      expect(card.deck, '周期表');
    });

    test('quiz builds 10 mixed questions with 4 choices', () {
      final quiz = buildPeriodicQuiz(random: math.Random(42));
      expect(quiz.length, 10);
      for (final q in quiz) {
        expect(q.choices.length, 4);
        expect(q.choices, contains(q.element));
      }
      expect(
        quiz.map((q) => q.type).toSet(),
        containsAll(PeriodicQuizType.values),
      );
    });
  });

  group('chemistry calculations', () {
    test('formula parser: parentheses and hydrates', () {
      expect(parseFormula('H2O'), {'H': 2, 'O': 1});
      expect(parseFormula('Ca(OH)2'), {'Ca': 1, 'O': 2, 'H': 2});
      expect(parseFormula('CuSO4·5H2O'), {'Cu': 1, 'S': 1, 'O': 9, 'H': 10});
      expect(parseFormula('CuSO4.5H2O'), parseFormula('CuSO4·5H2O'));
      expect(parseFormula('Al2(SO4)3'), {'Al': 2, 'S': 3, 'O': 12});
      expect(parseFormula('H₂O'), {'H': 2, 'O': 1});
      expect(() => parseFormula('Xx2'), throwsFormatException);
      expect(() => parseFormula('Ca(OH'), throwsFormatException);
      expect(() => parseFormula(''), throwsFormatException);
    });

    test('molar mass', () {
      expect(molarMass('H2O').value, closeTo(18.015, 0.01));
      expect(molarMass('CO2').value, closeTo(44.009, 0.01));
      expect(molarMass('Ca(OH)2').value, closeTo(74.09, 0.05));
      expect(molarMass('CuSO4·5H2O').value, closeTo(249.68, 0.1));
      expect(molarMass('H2O').steps, isNotEmpty);
    });

    test('amount / mass / particles / gas / concentration', () {
      expect(amountFromMass('H2O', 36.03).value, closeTo(2.0, 0.01));
      expect(massFromAmount('H2O', 2).value, closeTo(36.03, 0.01));
      expect(particlesFromAmount(1).value, closeTo(6.022e23, 1e20));
      expect(amountFromParticles(6.02214076e23).value, closeTo(1, 1e-9));
      expect(gasVolumeStp(2).value, closeTo(44.8, 1e-9));
      expect(amountFromGasVolumeStp(22.4).value, closeTo(1, 1e-9));
      expect(molarConcentration(0.5, 500).value, closeTo(1.0, 1e-9));
      expect(amountForSolution(0.1, 250).value, closeTo(0.025, 1e-9));
    });

    test('reaction balancing', () {
      final methane = balanceEquation('CH4 + O2 -> CO2 + H2O');
      expect(methane.coefficients, [1, 2, 1, 2]);
      final propane = balanceEquation('C3H8 + O2 -> CO2 + H2O');
      expect(propane.coefficients, [1, 5, 3, 4]);
      final ammonia = balanceEquation('N2 + H2 = NH3');
      expect(ammonia.coefficients, [1, 3, 2]);
      final iron = balanceEquation('Fe + O2 -> Fe2O3');
      expect(iron.coefficients, [4, 3, 2]);
      expect(methane.display, contains('2H₂O'));
      expect(() => balanceEquation('H2 -> H2O'), throwsFormatException);
    });

    test('unit conversion and ions', () {
      expect(convertUnit(1, 'kg', 'g').value, 1000);
      expect(convertUnit(500, 'mL', 'L').value, closeTo(0.5, 1e-9));
      expect(convertUnit(1, 'atm', 'Pa').value, 101325);
      expect(() => convertUnit(1, 'g', 'L'), throwsFormatException);
      final sulfate = commonIons.firstWhere((i) => i.formula == 'SO4');
      expect(sulfate.display, 'SO₄²⁻');
      expect(formulaWithSubscripts('H2SO4'), 'H₂SO₄');
    });
  });

  group('kanji dictionary', () {
    test('at least 600 kanji, grades 1-4, unique', () {
      expect(allKanji.length, greaterThanOrEqualTo(600));
      final chars = allKanji.map((k) => k.kanji).toSet();
      expect(chars.length, allKanji.length);
      for (var g = 1; g <= 4; g++) {
        expect(kanjiByGrade(g), isNotEmpty);
      }
      for (final k in allKanji) {
        expect(k.strokeCount, greaterThan(0), reason: k.kanji);
        expect(
          k.onReadings.isNotEmpty || k.kunReadings.isNotEmpty,
          isTrue,
          reason: k.kanji,
        );
        expect(k.compounds, isNotEmpty, reason: k.kanji);
        expect(k.hasStrokeOrder, isFalse);
      }
    });

    test('search by kanji and reading', () {
      expect(searchKanji('学').map((k) => k.kanji), contains('学'));
      expect(searchKanji('がく').map((k) => k.kanji), contains('学'));
      expect(searchKanji('ガク').map((k) => k.kanji), contains('学'));
      expect(searchKanji('まなぶ').map((k) => k.kanji), contains('学'));
      expect(kanjiByChar['学']!.grade, 1);
      expect(kanjiByChar['学']!.strokeCount, 8);
    });

    test('weak record JSON round-trip and backward compatibility', () {
      final record = KanjiWeakRecord();
      record.record('学', false);
      record.record('学', false);
      record.record('学', true);
      record.record('校', true);
      expect(record.weakKanji, ['学']);
      final restored = KanjiWeakRecord.fromJson(record.toJson());
      expect(restored.counts['学'], (1, 2));
      expect(KanjiWeakRecord.fromJson(null).weakKanji, isEmpty);
      expect(KanjiWeakRecord.fromJson({}).weakKanji, isEmpty);
      // Settings without the new key still load (old saves).
      final settings = AppSettings.fromJson({'darkMode': true});
      expect(settings.kanjiWeakJson, isNull);
      final withWeak = AppSettings(kanjiWeakJson: '{"version":1}');
      expect(
        AppSettings.fromJson(withWeak.toJson()).kanjiWeakJson,
        '{"version":1}',
      );
    });
  });

  group('tts', () {
    test('word list is non-empty and unique', () {
      expect(ttsWordList.length, greaterThanOrEqualTo(30));
      expect(ttsWordList.map((w) => w.$1).toSet().length, ttsWordList.length);
    });

    test('speakEnglish fails soft without a platform engine', () async {
      // In the test environment there is no TTS plugin, so this must
      // return false rather than throw.
      expect(await speakEnglish('hello'), isFalse);
      expect(await speakEnglish(''), isFalse);
    });
  });

  group('screen smoke tests', () {
    Widget wrap(Widget child) {
      final dir = Directory.systemTemp.createTempSync('studynote_test');
      return ProviderScope(
        overrides: [
          storageProvider.overrideWithValue(Storage(rootOverride: dir)),
        ],
        child: MaterialApp(home: child),
      );
    }

    testWidgets('periodic screen renders grid and search', (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(wrap(const PeriodicScreen()));
      await tester.pump();
      expect(find.text('周期表'), findsOneWidget);
      expect(find.text('Fe'), findsWidgets);
      await tester.enterText(find.byType(TextField).first, '鉄');
      await tester.pump();
      expect(find.textContaining('鉄（Fe）'), findsOneWidget);
    });

    testWidgets('chem screen calculates molar mass', (tester) async {
      await tester.pumpWidget(wrap(const ChemScreen()));
      await tester.pump();
      expect(find.text('化学計算'), findsOneWidget);
      await tester.tap(find.text('計算する'));
      await tester.pump();
      expect(find.textContaining('g/mol'), findsWidgets);
    });

    testWidgets('kanji screen renders and searches', (tester) async {
      await tester.pumpWidget(wrap(const KanjiScreen()));
      await tester.pump();
      expect(find.textContaining('漢字辞書'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'がく');
      await tester.pump();
      expect(find.text('学'), findsWidgets);
    });

    testWidgets('tts screen shows fallback without engine', (tester) async {
      await tester.pumpWidget(wrap(const TtsScreen()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('英単語・英文の読み上げ'), findsOneWidget);
      expect(find.textContaining('音声合成（TTS）を利用できません'), findsOneWidget);
    });
  });
}
