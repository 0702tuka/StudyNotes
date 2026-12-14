import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studynote/data/workbook_data.dart';
import 'package:studynote/models/models.dart';
import 'package:studynote/services/library_provider.dart';
import 'package:studynote/services/workbook_engine.dart';
import 'package:studynote/ui/workbook_screen.dart';

class _SeededLib extends LibraryNotifier {
  _SeededLib(this._lib);
  final Library _lib;
  @override
  Library? build() => _lib;
}

void main() {
  group('workbook tree', () {
    test('grades cover 中1〜高3 with subjects and units', () {
      expect(workbookGrades.map((g) => g.label), [
        '中学1年',
        '中学2年',
        '中学3年',
        '高校1年',
        '高校2年',
        '高校3年',
      ]);
      for (final grade in workbookGrades) {
        expect(grade.subjects, isNotEmpty, reason: grade.label);
        for (final subject in grade.subjects) {
          expect(subject.units, isNotEmpty, reason: subject.name);
        }
      }
      final h1 = workbookGrades[3].subjects.map((s) => s.name);
      expect(h1, containsAll(['数学I', '数学A', '物理基礎', '化学基礎', '生物基礎']));
      final h3 = workbookGrades[5].subjects.map((s) => s.name);
      expect(h3, containsAll(['数学III', '数学C']));
    });

    test('exams cover 漢検10〜1級・数検11〜1級・英検5〜1級', () {
      final kanken = workbookExams.firstWhere((e) => e.id == 'kanken');
      expect(kanken.levels.first.label, '10級');
      expect(kanken.levels.last.label, '1級');
      expect(kanken.levels.length, 12);
      final suken = workbookExams.firstWhere((e) => e.id == 'suken');
      expect(suken.levels.first.label, '11級');
      expect(suken.levels.last.label, '1級');
      expect(suken.levels.length, 13);
      final eiken = workbookExams.firstWhere((e) => e.id == 'eiken');
      expect(eiken.levels.map((l) => l.label), [
        '5級',
        '4級',
        '3級',
        '準2級',
        '2級',
        '準1級',
        '1級',
      ]);
      for (final exam in workbookExams) {
        for (final level in exam.levels) {
          expect(
            level.fields,
            isNotEmpty,
            reason: '${exam.label}${level.label}',
          );
        }
      }
    });

    test('unit ids are unique', () {
      final index = workbookUnitIndex();
      var count = 0;
      for (final g in workbookGrades) {
        for (final s in g.subjects) {
          count += s.units.length;
        }
      }
      for (final e in workbookExams) {
        for (final l in e.levels) {
          count += l.fields.length;
        }
      }
      expect(index.length, count);
    });
  });

  group('question generation', () {
    test('every unit generates solvable questions', () {
      for (final ref_ in workbookUnitIndex().values) {
        final questions = WorkbookEngine.generate(
          ref_.unit,
          count: 5,
          seed: 42,
        );
        expect(
          questions.length,
          5,
          reason: '${ref_.label} generated ${questions.length}',
        );
        for (final q in questions) {
          expect(q.prompt.trim(), isNotEmpty, reason: ref_.label);
          expect(q.answer.trim(), isNotEmpty, reason: ref_.label);
          if (q.isChoice) {
            expect(q.choices, contains(q.answer), reason: ref_.label);
            expect(q.choices.toSet().length, q.choices.length);
          }
          // The model answer always grades correct.
          expect(
            WorkbookEngine.grade(q, q.answer),
            isTrue,
            reason: '${ref_.label}: ${q.prompt} -> ${q.answer}',
          );
        }
      }
    });

    test('bank units have at least 8 hand-authored questions', () {
      for (final ref_ in workbookUnitIndex().values) {
        if (ref_.unit.source != WbSource.bank) continue;
        expect(
          workbookBankCount(ref_.unit),
          greaterThanOrEqualTo(8),
          reason: '${ref_.label} bank=${ref_.unit.bankKey}',
        );
      }
    });

    test('grading normalizes width, kana and numbers', () {
      const q = WbQuestion(prompt: 'p', answer: 'がっこう');
      expect(WorkbookEngine.grade(q, 'ガッコウ'), isTrue);
      expect(WorkbookEngine.grade(q, ' がっこう '), isTrue);
      expect(WorkbookEngine.grade(q, 'びょういん'), isFalse);
      const n = WbQuestion(prompt: 'p', answer: '75');
      expect(WorkbookEngine.grade(n, '75.0'), isTrue);
      expect(WorkbookEngine.grade(n, '７５'), isTrue);
    });
  });

  group('progress persistence', () {
    test('workbook progress survives JSON round trip', () {
      final lib = Library();
      lib.workbookProgress['j2-ma-simult'] = WorkbookProgress(
        attempts: 20,
        correct: 15,
        sessions: 2,
        bestRate: 0.9,
        lastAt: DateTime(2026, 12, 14),
      );
      final restored = Library.fromJson(
        jsonDecode(jsonEncode(lib.toJson())) as Map<String, dynamic>,
      );
      final p = restored.workbookProgress['j2-ma-simult']!;
      expect(p.attempts, 20);
      expect(p.correct, 15);
      expect(p.rate, 0.75);
      expect(p.bestRate, 0.9);
    });

    test('old JSON without workbookProgress still loads', () {
      final lib = Library.fromJson({'version': 1, 'notes': []});
      expect(lib.workbookProgress, isEmpty);
    });
  });

  testWidgets('wizard: grade route reaches a question', (tester) async {
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [libraryProvider.overrideWith(() => _SeededLib(Library()))],
        child: const MaterialApp(home: WorkbookScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('説明をつけますか？'), findsOneWidget);
    expect(find.text('どちらから選びますか？'), findsOneWidget);
    await tester.tap(find.text('学年から選ぶ'));
    await tester.pumpAndSettle();
    expect(find.text('何年生ですか？'), findsOneWidget);
    await tester.tap(find.text('中学2年'));
    await tester.pumpAndSettle();
    expect(find.text('どの教科を解きますか？'), findsOneWidget);
    await tester.tap(find.text('数学'));
    await tester.pumpAndSettle();
    expect(find.text('どの単元を解きますか？'), findsOneWidget);
    await tester.tap(find.text('連立方程式'));
    await tester.pumpAndSettle();
    expect(find.text('解き方を選んでスタート'), findsOneWidget);
    await tester.tap(find.text('スタート'));
    await tester.pumpAndSettle();
    // 説明あり (default): 要点まとめ first, then questions.
    expect(find.text('要点まとめ'), findsOneWidget);
    await tester.tap(find.text('問題を始める'));
    await tester.pumpAndSettle();
    expect(find.textContaining('第1問'), findsOneWidget);
    expect(find.text('答える'), findsOneWidget);
  });

  test('every unit has an explanation （要点まとめ）', () {
    for (final ref_ in workbookUnitIndex().values) {
      expect(
        WorkbookEngine.explanationFor(ref_.unit).trim(),
        isNotEmpty,
        reason: ref_.label,
      );
    }
  });

  test('explanation choice persists in settings JSON', () {
    final lib = Library();
    expect(lib.settings.workbookExplain, isTrue);
    lib.settings.workbookExplain = false;
    final restored = Library.fromJson(
      jsonDecode(jsonEncode(lib.toJson())) as Map<String, dynamic>,
    );
    expect(restored.settings.workbookExplain, isFalse);
    // Old saves without the key default to 説明あり.
    expect(Library.fromJson({'version': 1}).settings.workbookExplain, isTrue);
  });

  testWidgets('説明なし goes straight to questions', (tester) async {
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final lib = Library()..settings.workbookExplain = false;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [libraryProvider.overrideWith(() => _SeededLib(lib))],
        child: const MaterialApp(home: WorkbookScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('学年から選ぶ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('中学2年'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('数学'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('連立方程式'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('スタート'));
    await tester.pumpAndSettle();
    expect(find.text('要点まとめ'), findsNothing);
    expect(find.textContaining('第1問'), findsOneWidget);
  });

  testWidgets('wizard: exam route reaches fields', (tester) async {
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [libraryProvider.overrideWith(() => _SeededLib(Library()))],
        child: const MaterialApp(home: WorkbookScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('検定から選ぶ'));
    await tester.pumpAndSettle();
    expect(find.text('どの検定ですか？'), findsOneWidget);
    await tester.tap(find.text('漢検'));
    await tester.pumpAndSettle();
    expect(find.text('何級を解きますか？'), findsOneWidget);
    await tester.tap(find.text('3級'));
    await tester.pumpAndSettle();
    expect(find.text('どの分野を解きますか？'), findsOneWidget);
    expect(find.text('四字熟語'), findsOneWidget);
  });
}
