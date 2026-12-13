import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:studynote/models/models.dart';
import 'package:studynote/services/problem_engine.dart';
import 'package:studynote/services/pdf_service.dart';

void main() {
  group('problem grading', () {
    test('exact, multiple answers, partial credit', () {
      final p = ProblemObject(
        question: 'q',
        modelAnswer: '3, 4',
        acceptedAnswers: ['三、四'],
        points: 2,
      );
      expect(ProblemEngine.grade(p, '3,4'), 2);
      expect(ProblemEngine.grade(p, '三、四'), 2);
      expect(ProblemEngine.grade(p, '3'), 1);
      expect(ProblemEngine.grade(p, '9'), 0);
    });
    test('math equivalence fractions roots powers', () {
      final p = ProblemObject(question: 'q', modelAnswer: '1/2');
      expect(ProblemEngine.grade(p, '0.5'), 1);
      expect(ProblemEngine.mathEquivalent('√4', '2'), isTrue);
      expect(ProblemEngine.mathEquivalent('2^3', '8'), isTrue);
      expect(ProblemEngine.mathEquivalent('x+1', '2'), isFalse);
    });
    test('no model answer needs manual grading', () {
      expect(
        ProblemEngine.grade(ProblemObject(question: 'q'), 'anything'),
        isNull,
      );
    });
    test('filter weak and stats', () {
      final a = ProblemObject(question: 'a', subject: '数学', points: 2);
      a.attempts.add(
        ProblemAttempt(
          answer: 'x',
          at: DateTime.now(),
          correct: false,
          score: 0,
        ),
      );
      final b = ProblemObject(question: 'b', subject: '英語');
      expect(ProblemEngine.filter([a, b], weakOnly: true), [a]);
      final st = ProblemEngine.stats([a, b]);
      expect(st.answered, 1);
      expect(st.accuracy, 0);
    });
  });

  group('json compatibility', () {
    test('old library json loads with empty problems', () {
      final lib = Library.fromJson({'notes': [], 'settings': {}});
      expect(lib.problems, isEmpty);
      expect(lib.problemSets, isEmpty);
    });
    test('problem and dynamic object round trip', () {
      final lib = Library(
        problems: [
          ProblemObject(
            question: '1+1',
            modelAnswer: '2',
            hints: ['指を使う'],
            tags: ['計算'],
          ),
        ],
        problemSets: [ProblemSet(name: 'テスト対策')],
      );
      lib.notes.add(
        Note(
          title: 'n',
          pages: [
            NotePage(
              objects: [
                DynamicObject(
                  kind: 'checklist',
                  data: {
                    'title': 'やること',
                    'items': ['a'],
                    'done': [true],
                  },
                ),
              ],
              pdfBrightness: 0.2,
              pdfGrayscale: true,
            ),
          ],
        ),
      );
      final back = Library.fromJson(
        Map<String, dynamic>.from(jsonDecode(jsonEncode(lib.toJson())) as Map),
      );
      expect(back.problems.single.hints, ['指を使う']);
      expect(back.problemSets.single.name, 'テスト対策');
      final page = back.notes.single.pages.single;
      expect(page.objects.single.kind, 'checklist');
      expect(page.pdfBrightness, 0.2);
      expect(page.pdfGrayscale, isTrue);
      expect(dynamicObjectPlainText(page.objects.single), contains('☑ a'));
    });
    test('settings stamps and toolbar round trip', () {
      final s = AppSettings(
        toolbarPosition: 'left',
        toolbarPreset: '数学',
        customStamps: [CustomStamp(name: '丸', strokes: [])],
      );
      final back = AppSettings.fromJson(
        Map<String, dynamic>.from(jsonDecode(jsonEncode(s.toJson())) as Map),
      );
      expect(back.toolbarPosition, 'left');
      expect(back.customStamps.single.name, '丸');
      expect(AppSettings.fromJson({}).toolbarPosition, 'top');
    });
  });
}
