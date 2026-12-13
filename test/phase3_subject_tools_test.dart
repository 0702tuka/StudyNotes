import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studynote/models/models.dart';
import 'package:studynote/services/library_provider.dart';
import 'package:studynote/ui/editor_screen.dart';
import 'package:studynote/ui/subject_tools.dart';
import 'package:studynote/ui/tools_screen.dart';
import 'package:studynote/ui/workspace.dart';

void main() {
  group('physics logic', () {
    test('force decomposition and resultant', () {
      final (fx, fy) = decomposeForce(10, 30);
      expect(fx, closeTo(8.66, 0.01));
      expect(fy, closeTo(5, 1e-9));
      final r = resultantForce(const [ForceVector(3, 0), ForceVector(4, 90)]);
      expect(r.magnitude, closeTo(5, 1e-9));
      expect(r.angleDeg, closeTo(53.13, 0.01));
      final balanced = resultantForce(const [
        ForceVector(10, 0),
        ForceVector(10, 180),
      ]);
      expect(balanced.magnitude, closeTo(0, 1e-9));
    });

    test('uniformly accelerated motion', () {
      final m = motionAt(v0: 2, a: 3, t: 4);
      expect(m.v, 14);
      expect(m.x, 32);
    });

    test('physics formulas with steps', () {
      expect(computePhysicsFormula('f-ma', [2, 3]).value, 6);
      expect(computePhysicsFormula('kinetic', [2, 3]).value, 9);
      expect(computePhysicsFormula('ohm', [10, 0.5]).value, 5);
      expect(
        computePhysicsFormula('wave-speed', [440, 0.78]).value,
        closeTo(343.2, 0.1),
      );
      final lens = computePhysicsFormula('lens', [0.3, 0.1]);
      expect(lens.value, closeTo(0.15, 1e-9));
      expect(lens.steps, contains('1/a + 1/b = 1/f'));
      // Every catalog formula computes a finite value from its defaults.
      for (final f in physicsFormulas) {
        final r = computePhysicsFormula(f.id, f.defaults);
        expect(r.value.isFinite, isTrue, reason: f.id);
        expect(f.inputs.length, f.defaults.length, reason: f.id);
      }
    });

    test('unit and temperature conversion', () {
      expect(convertUnit(1.5, '長さ', 'km', 'm'), 1500);
      expect(convertUnit(36, '速さ', 'km/h', 'm/s'), closeTo(10, 1e-9));
      expect(convertUnit(1, '圧力', 'atm', 'hPa'), closeTo(1013.25, 0.01));
      expect(convertTemperature(100, '℃', '℉'), 212);
      expect(convertTemperature(0, '℃', 'K'), 273.15);
      expect(() => convertUnit(1, '長さ', 'km', 'kg'), throwsFormatException);
    });

    test('series and parallel resistance', () {
      expect(seriesResistance([10, 20, 30]), 60);
      expect(parallelResistance([10, 10]), 5);
      expect(parallelResistance([6, 3]), 2);
      expect(parallelResistance([]), 0);
      expect(parallelResistance([0, 10]), 0);
    });

    test('wave interference amplitude', () {
      // Same phase: amplitudes add. Opposite phase: cancel.
      double amp(double phase) {
        var maxValue = 0.0;
        for (var i = 0; i <= 200; i++) {
          final x = i * 0.05;
          final y =
              waveDisplacement(x, amplitude: 1, wavelength: 2) +
              waveDisplacement(x, amplitude: 1, wavelength: 2, phaseDeg: phase);
          maxValue = math.max(maxValue, y.abs());
        }
        return maxValue;
      }

      expect(amp(0), closeTo(2, 0.01));
      expect(amp(180), closeTo(0, 0.01));
    });
  });

  group('biology / earth science logic', () {
    test('punnett square one gene', () {
      final r = punnettSquare('Aa', 'Aa');
      expect(r.grid.length, 2);
      expect(r.genotypeCounts, {'AA': 1, 'Aa': 2, 'aa': 1});
      expect(r.phenotypeRatio, 'A_ 3 : aa 1');
      final testCross = punnettSquare('Aa', 'aa');
      expect(testCross.phenotypeRatio, 'A_ 1 : aa 1');
    });

    test('punnett square two genes', () {
      final r = punnettSquare('AaBb', 'AaBb');
      expect(r.grid.length, 4);
      expect(r.phenotypeCounts.values.toList(), [9, 3, 3, 1]);
      expect(r.phenotypeRatio, contains('9'));
      final testCross = punnettSquare('AaBb', 'aabb');
      expect(testCross.phenotypeCounts.values.toSet(), {4});
      expect(() => punnettSquare('Ab', 'Aa'), throwsFormatException);
      expect(() => punnettSquare('Aa', 'AaBb'), throwsFormatException);
    });

    test('moon age, phase and illumination', () {
      // Known new moon: 2000-01-06 18:14 UTC.
      final newMoon = moonAge(DateTime.utc(2000, 1, 6, 18, 14));
      expect(newMoon, closeTo(0, 0.01));
      expect(moonPhaseName(newMoon), '新月');
      expect(moonIllumination(newMoon), closeTo(0, 0.01));
      // Full moon about half a synodic month later.
      final full = moonAge(DateTime.utc(2000, 1, 21, 12));
      expect(full, closeTo(14.7, 0.6));
      expect(moonPhaseName(full), '満月');
      expect(moonIllumination(full), greaterThan(0.95));
      // Age always within one synodic month.
      for (var i = 0; i < 60; i++) {
        final age = moonAge(DateTime(2026, 1, 1).add(Duration(days: i * 7)));
        expect(age, inInclusiveRange(0, synodicMonthDays));
      }
    });

    test('planets and weather symbols data', () {
      expect(planets.length, 8);
      expect(planets[2].name, '地球');
      expect(weatherSymbols.length, greaterThanOrEqualTo(12));
    });
  });

  group('social / music / japanese data', () {
    test('prefecture tile map has 47 unique cells', () {
      expect(prefectures.length, 47);
      final cells = {for (final p in prefectures) (p.col, p.row)};
      expect(cells.length, 47);
      expect(prefectures.map((p) => p.name).toSet().length, 47);
    });

    test('chord notes and guitar fingerings', () {
      expect(chordNotes('C', 'メジャー'), ['C', 'E', 'G']);
      expect(chordNotes('A', 'マイナー'), ['A', 'C', 'E']);
      expect(chordNotes('G', '7'), ['G', 'B', 'D', 'F']);
      for (final fingering in guitarChords.values) {
        expect(fingering.length, 6);
      }
    });

    test('staff note names, frequencies and tone wav', () {
      expect(noteNameForStep(0), contains('ド'));
      expect(noteNameForStep(2), contains('ミ'));
      expect(noteFrequencyForStep(5), closeTo(440, 0.01)); // A4 ラ
      expect(noteFrequencyForStep(7), closeTo(523.25, 0.1)); // C5
      final wav = toneWavBytes(440, seconds: 0.1);
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
      expect(wav.length, 44 + (0.1 * 22050).round() * 2);
      expect(bpmIntervalMs(120), 500);
    });

    test('ruby parsing', () {
      final segments = parseRuby('今日[きょう]は漢字[かんじ]を学ぶ');
      expect(segments.length, 4);
      expect(segments[0].base, '今日');
      expect(segments[0].ruby, 'きょう');
      expect(segments[1].base, 'は');
      expect(segments[1].ruby, isNull);
      expect(segments[2].base, '漢字');
      expect(segments[2].ruby, 'かんじ');
      // Plain text and broken notation stay intact.
      expect(parseRuby('ただの文').single.base, 'ただの文');
      expect(parseRuby('漢字[かんじ').single.base, '漢字[かんじ');
    });

    test('kobun vocabulary has at least 50 words', () {
      expect(kobunVocabulary.length, greaterThanOrEqualTo(50));
      expect(
        kobunVocabulary.map((w) => w.word).toSet().length,
        kobunVocabulary.length,
      );
      for (final w in kobunVocabulary) {
        expect(w.meaning, isNotEmpty, reason: w.word);
      }
    });
  });

  group('diagram logic', () {
    test('spreadsheet formulas', () {
      final display = evaluateSheet([
        ['科目', '点数'],
        ['国語', '80'],
        ['数学', '65'],
        ['英語', '92'],
        ['合計', '=SUM(B2:B4)'],
        ['平均', '=AVERAGE(B2:B4)'],
        ['最高', '=MAX(B2:B4)'],
        ['計算', '=B2+B3*2'],
        ['参照', '=B5-B2'],
      ]);
      expect(display[4][1], '237');
      expect(display[5][1], '79');
      expect(display[6][1], '92');
      expect(display[7][1], '210');
      expect(display[8][1], '157');
      expect(cellRefToIndex('B3'), (1, 2));
      expect(cellName(1, 2), 'B3');
      expect(cellName(27, 0), 'AB1');
    });

    test('spreadsheet errors are shown, not thrown', () {
      final display = evaluateSheet([
        ['=A1', '=1/0', '=SUM('],
      ]);
      expect(display[0][0], '#循環');
      expect(display[0][1], '#ゼロ除算');
      expect(display[0][2], '#エラー');
    });

    test('truth table generation', () {
      final and = evaluateTruthTable('A & !B');
      expect(and.variables, ['A', 'B']);
      expect(and.results, [false, false, true, false]);
      final implication = evaluateTruthTable('A -> B');
      expect(implication.results, [true, true, false, true]);
      final tautology = evaluateTruthTable('(A -> B) & A -> B');
      expect(tautology.results.every((r) => r), isTrue);
      final contradiction = evaluateTruthTable('A & !A');
      expect(contradiction.results.every((r) => !r), isTrue);
      final japanese = evaluateTruthTable('A ∧ ¬B');
      expect(japanese.results, and.results);
      expect(() => evaluateTruthTable('A &'), throwsFormatException);
      expect(() => evaluateTruthTable(''), throwsFormatException);
    });

    test('supply and demand equilibrium', () {
      final eq = supplyDemandEquilibrium(
        demandIntercept: 100,
        demandSlope: 2,
        supplyIntercept: 20,
        supplySlope: 2,
      );
      expect(eq.quantity, 20);
      expect(eq.price, 60);
      expect(eq.consumerSurplus, 400);
      expect(eq.producerSurplus, 400);
    });
  });

  group('integration', () {
    test('tool catalog: Phase 4 tools implemented, none 準備中', () {
      final planned = toolCatalog.values
          .expand((l) => l)
          .where((e) => !e.implemented)
          .map((e) => e.id)
          .toSet();
      expect(planned, isEmpty);
      // Every Phase 3 tool is implemented and opens a real screen.
      const phase3Ids = [
        'math-calc',
        'function-graph',
        'stats-graph',
        'periodic',
        'mol',
        'physics',
        'motion-graph',
        'physics-formula',
        'unit-convert',
        'physics-constants',
        'circuit',
        'wave',
        'punnett',
        'food-chain',
        'strata',
        'solar-system',
        'moon-phase',
        'weather-symbols',
        'timeline',
        'relation',
        'prefecture-map',
        'music-staff',
        'chord',
        'metronome',
        'vertical-text',
        'ruby-text',
        'kobun',
        'sheet',
        'flowchart',
        'mindmap',
        'truth-table',
        'population-pyramid',
        'supply-demand',
        'kanji',
        'english-dict',
        'tts',
      ];
      final byId = {
        for (final e in toolCatalog.values.expand((l) => l)) e.id: e,
      };
      for (final id in phase3Ids) {
        expect(byId[id], isNotNull, reason: id);
        expect(byId[id]!.implemented, isTrue, reason: id);
        expect(buildSubjectTool(id), isNotNull, reason: id);
      }
      final ids = toolCatalog.values.expand((l) => l).map((e) => e.id);
      expect(ids.toSet().length, ids.length);
    });

    test('workspace tabs: graph and periodic, unknown kind falls back', () {
      final graph = WorkspaceTab.fromJson({'kind': 'graph'});
      expect(graph.kind, TabKind.graph);
      final periodic = WorkspaceTab.fromJson({'kind': 'periodic'});
      expect(periodic.kind, TabKind.periodic);
      final unknown = WorkspaceTab.fromJson({'kind': 'future-kind'});
      expect(unknown.kind, TabKind.home);
      // Round trip keeps the new kinds.
      final restored = WorkspaceTab.fromJson(
        Map<String, dynamic>.from(
          jsonDecode(jsonEncode(graph.toJson())) as Map,
        ),
      );
      expect(restored.kind, TabKind.graph);
    });

    test('dynamic object kinds have labels and JSON round trip', () {
      for (final kind in specialistObjectKinds) {
        expect(DynamicObject.kindLabel(kind), isNot(kind), reason: kind);
        expect(buildSpecialistTool(kind), isNotNull, reason: kind);
      }
      final sheet = DynamicObject(
        kind: 'sheet',
        data: sheetObjectData([
          ['a', '1'],
          ['b', '=B1*2'],
        ]),
      );
      final restored = DynamicObject.fromJson(
        Map<String, dynamic>.from(
          jsonDecode(jsonEncode(sheet.toJson())) as Map,
        ),
      );
      expect(restored.kind, 'sheet');
      expect(parseSheetCells(restored.data)[1][1], '=B1*2');
      // Old JSON without new keys still loads.
      final legacy = DynamicObject.fromJson({'kind': 'sticky'});
      expect(legacy.data, isEmpty);
    });
  });

  group('widgets', () {
    Widget app(Widget home) => ProviderScope(
      overrides: [libraryProvider.overrideWith(_SeededNotifier.new)],
      child: MaterialApp(home: home),
    );

    testWidgets('punnett screen shows phenotype ratio', (tester) async {
      await tester.pumpWidget(app(const PunnettScreen()));
      await tester.pump();
      expect(find.text('遺伝の組み合わせ表'), findsOneWidget);
      expect(find.textContaining('表現型比'), findsWidgets);
      expect(find.textContaining('A_ 3'), findsOneWidget);
    });

    testWidgets('truth table screen generates rows', (tester) async {
      await tester.pumpWidget(app(const TruthTableScreen()));
      await tester.pump();
      expect(find.text('真理値表'), findsOneWidget);
      expect(find.textContaining('真になる組み合わせ'), findsOneWidget);
    });

    testWidgets('sheet screen evaluates SUM', (tester) async {
      await tester.pumpWidget(app(const SheetToolScreen()));
      await tester.pump();
      expect(find.text('表計算'), findsOneWidget);
      expect(find.text('237'), findsWidgets);
    });

    testWidgets('force and circuit screens compute', (tester) async {
      tester.view.physicalSize = const Size(1200, 2600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(app(const ForceToolScreen()));
      await tester.pump();
      expect(find.textContaining('合力:'), findsOneWidget);
      await tester.pumpWidget(app(const CircuitToolScreen()));
      await tester.pump();
      expect(find.textContaining('合成抵抗'), findsWidgets);
      expect(find.textContaining('30 Ω'), findsOneWidget);
    });

    testWidgets('moon and metronome screens render', (tester) async {
      await tester.pumpWidget(app(const MoonPhaseScreen()));
      await tester.pump();
      expect(find.textContaining('月齢:'), findsOneWidget);
      await tester.pumpWidget(app(const MetronomeScreen()));
      await tester.pump();
      expect(find.text('100 BPM'), findsOneWidget);
      expect(find.text('開始'), findsOneWidget);
    });

    testWidgets('subject object canvas renders sheet and graph', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          Scaffold(
            body: Column(
              children: [
                SizedBox(
                  height: 160,
                  child: SubjectObjectCanvas(
                    kind: 'sheet',
                    data: sheetObjectData([
                      ['x', '2'],
                      ['y', '=B1*3'],
                    ]),
                  ),
                ),
                const SizedBox(
                  height: 160,
                  child: SubjectObjectCanvas(
                    kind: 'periodic',
                    data: {
                      'symbols': ['Fe', 'O'],
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('6'), findsOneWidget);
      expect(find.text('Fe'), findsOneWidget);
      expect(find.text('鉄'), findsOneWidget);
    });

    testWidgets('kobun screen searches and registers a card', (tester) async {
      Flashcard? added;
      await tester.pumpWidget(
        app(KobunVocabScreen(onAddCard: (card) => added = card)),
      );
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'あはれ');
      await tester.pump();
      expect(find.text('あはれ'), findsWidgets);
      await tester.tap(find.byIcon(Icons.style_outlined).first);
      await tester.pump();
      expect(added, isNotNull);
      expect(added!.deck, '古文単語');
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('all subject tool screens render without errors', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1100, 1700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const ids = [
        'math-calc',
        'function-graph',
        'stats-graph',
        'periodic',
        'mol',
        'physics',
        'motion-graph',
        'physics-formula',
        'unit-convert',
        'physics-constants',
        'circuit',
        'wave',
        'punnett',
        'food-chain',
        'strata',
        'solar-system',
        'moon-phase',
        'weather-symbols',
        'timeline',
        'relation',
        'prefecture-map',
        'music-staff',
        'chord',
        'metronome',
        'vertical-text',
        'ruby-text',
        'kobun',
        'sheet',
        'flowchart',
        'mindmap',
        'truth-table',
        'population-pyramid',
        'supply-demand',
        'kanji',
        'english-dict',
        'tts',
      ];
      for (final id in ids) {
        await tester.pumpWidget(app(buildSubjectTool(id)!));
        await tester.pump(const Duration(milliseconds: 120));
        expect(find.byType(Scaffold), findsWidgets, reason: id);
        expect(tester.takeException(), isNull, reason: id);
      }
      // Dispose animation controllers / timers.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('editor menu opens specialist tool and inserts object', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      EditorScreen.openTabs.clear();
      final note = Note(title: '理科ノート', subject: '理科');
      final lib = Library(notes: [note]);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [libraryProvider.overrideWith(() => _SeededLib(lib))],
          child: MaterialApp(home: EditorScreen(noteId: note.id)),
        ),
      );
      await tester.pump();
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      final menuItem = find.text('ツールを開く（グラフ・周期表・ChatGPTなど）');
      await tester.scrollUntilVisible(
        menuItem,
        120,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(menuItem);
      await tester.pumpAndSettle();
      // Tool picker sheet: search, then pick 表計算.
      expect(find.text('選ぶとノート上にウィンドウで開きます'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, '表計算');
      await tester.pumpAndSettle();
      await tester.tap(find.text('表計算').last);
      await tester.pumpAndSettle();
      expect(find.byType(SheetToolScreen), findsOneWidget);
      await tester.tap(find.text('ノートに挿入'));
      await tester.pumpAndSettle();
      expect(find.byType(SheetToolScreen), findsNothing);
      expect(note.pages.first.objects.length, 1);
      expect(note.pages.first.objects.single.kind, 'sheet');
      await tester.pump(const Duration(milliseconds: 800));
    });
  });
}

class _SeededNotifier extends LibraryNotifier {
  @override
  Library? build() => Library();
}

class _SeededLib extends LibraryNotifier {
  _SeededLib(this._lib);
  final Library _lib;
  @override
  Library? build() => _lib;
}
