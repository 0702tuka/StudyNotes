import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:studynote/ink/beautify.dart';
import 'package:studynote/models/models.dart';
import 'package:studynote/services/math_problem_generator.dart';
import 'package:studynote/services/ocr_card_parser.dart';
import 'package:studynote/services/romaji.dart';
import 'package:studynote/services/spellcheck.dart';

void main() {
  group('FSRS', () {
    test('new card ratings schedule increasing intervals', () {
      final card = Flashcard(front: 'q', back: 'a');
      final preview = card.previewIntervals();
      expect(preview[FsrsRating.again]!.inDays, 0);
      expect(
        preview[FsrsRating.hard]!.inDays,
        lessThanOrEqualTo(preview[FsrsRating.good]!.inDays),
      );
      expect(
        preview[FsrsRating.good]!.inDays,
        lessThan(preview[FsrsRating.easy]!.inDays),
      );
    });

    test('gradeRating updates state, grade() stays compatible', () {
      final card = Flashcard(front: 'q', back: 'a');
      final now = DateTime(2026, 1, 1);
      card.gradeRating(FsrsRating.good, now: now);
      expect(card.reps, 1);
      expect(card.stability, closeTo(3.7145, 0.001));
      expect(card.dueAt.difference(now).inDays, 4);
      expect(card.box, 1);
      // Reviewing on the due date: retrievability near target 0.9.
      expect(card.retrievability(now: card.dueAt), closeTo(0.9, 0.05));
      card.gradeRating(FsrsRating.again, now: card.dueAt);
      expect(card.lapses, 1);
      expect(card.box, 0);
      expect(card.isDue, isTrue);
      expect(card.wrongCount, 1);

      final legacy = Flashcard(front: 'q', back: 'a');
      legacy.grade(true);
      expect(legacy.correctCount, 1);
      expect(legacy.dueAt.isAfter(DateTime.now()), isTrue);
      legacy.grade(false);
      expect(legacy.box, 0);
      expect(legacy.isDue, isTrue);
    });

    test('stability grows on success and shrinks on lapse', () {
      const scheduler = FsrsScheduler();
      var state = const FsrsState();
      var now = DateTime(2026, 1, 1);
      for (var i = 0; i < 5; i++) {
        final result = scheduler.review(state, FsrsRating.good, now: now);
        expect(result.state.stability, greaterThan(state.stability));
        state = result.state;
        now = result.dueAt;
      }
      final lapsed = scheduler.review(state, FsrsRating.again, now: now);
      expect(lapsed.state.stability, lessThan(state.stability));
      expect(lapsed.state.difficulty, inInclusiveRange(1, 10));
    });

    test('legacy JSON migrates from Leitner box, new JSON round-trips', () {
      final legacyJson = {
        'id': 'x1',
        'front': 'q',
        'back': 'a',
        'box': 3,
        'correct': 8,
        'wrong': 2,
        'dueAt': '2026-01-08T00:00:00.000',
      };
      final migrated = Flashcard.fromJson(legacyJson);
      expect(migrated.stability, 7);
      expect(migrated.reps, 10);
      expect(migrated.lapses, 2);
      expect(migrated.difficulty, inInclusiveRange(1, 10));
      expect(migrated.lastReviewAt, DateTime(2026, 1, 1));

      final fresh = Flashcard.fromJson({'front': 'q', 'back': 'a'});
      expect(fresh.stability, 0);
      expect(fresh.reps, 0);

      migrated.gradeRating(FsrsRating.easy, now: DateTime(2026, 1, 8));
      final restored = Flashcard.fromJson(
        jsonDecode(jsonEncode(migrated.toJson())) as Map<String, dynamic>,
      );
      expect(restored.stability, migrated.stability);
      expect(restored.difficulty, migrated.difficulty);
      expect(restored.reps, migrated.reps);
      expect(restored.lastReviewAt, migrated.lastReviewAt);
      expect(restored.box, migrated.box);
    });
  });

  group('romaji', () {
    test('romaji to hiragana', () {
      expect(Romaji.toHiragana('toukyou'), 'とうきょう');
      expect(Romaji.toHiragana('gakkou'), 'がっこう');
      expect(Romaji.toHiragana('sensei'), 'せんせい');
      expect(Romaji.toHiragana('matcha'), 'まっちゃ');
      expect(Romaji.toHiragana('shinbun'), 'しんぶん');
      expect(Romaji.toHiragana('shimbun'), 'しんぶん');
      expect(Romaji.toHiragana("kin'en"), 'きんえん');
      expect(Romaji.toHiragana('onna'), 'おんな');
      expect(Romaji.toHiragana('sushi'), 'すし');
      expect(Romaji.toHiragana('susi'), 'すし'); // kunrei input
      expect(Romaji.toHiragana('tōkyō'), 'とうきょう');
      expect(Romaji.toHiragana('fa'), 'ふぁ');
      expect(Romaji.toHiragana('wo'), 'を');
    });

    test('hiragana to romaji both systems', () {
      expect(Romaji.toRomaji('とうきょう'), 'toukyou');
      expect(Romaji.toRomaji('とうきょう', macron: true), 'tōkyō');
      expect(Romaji.toRomaji('がっこう'), 'gakkou');
      expect(Romaji.toRomaji('まっちゃ'), 'matcha');
      expect(Romaji.toRomaji('まっちゃ', system: RomajiSystem.kunrei), 'mattya');
      expect(Romaji.toRomaji('すし'), 'sushi');
      expect(Romaji.toRomaji('すし', system: RomajiSystem.kunrei), 'susi');
      expect(Romaji.toRomaji('ちぢむ'), 'chijimu');
      expect(Romaji.toRomaji('ちぢむ', system: RomajiSystem.kunrei), 'tidimu');
      expect(Romaji.toRomaji('ほんや'), "hon'ya");
      expect(Romaji.toRomaji('しんぶん'), 'shimbun');
      expect(Romaji.toRomaji('ケーキ'), 'keeki');
      expect(Romaji.toRomaji('せんせい'), 'sensei');
    });

    test('round trip', () {
      for (final kana in ['ありがとう', 'でんしゃ', 'きょう', 'ずっと', 'にほんご']) {
        expect(Romaji.toHiragana(Romaji.toRomaji(kana)), kana, reason: kana);
      }
    });
  });

  group('spellcheck', () {
    test('dictionary and correctness', () {
      expect(SpellCheck.dictionarySize, greaterThan(1000));
      expect(SpellCheck.isCorrect('apple'), isTrue);
      expect(SpellCheck.isCorrect('Apple'), isTrue);
      expect(SpellCheck.isCorrect('running'), isTrue);
      expect(SpellCheck.isCorrect('apples'), isTrue);
      expect(SpellCheck.isCorrect('aple'), isFalse);
      expect(SpellCheck.isCorrect('enviroment'), isFalse);
    });

    test('suggestions by edit distance, case mirrored', () {
      expect(SpellCheck.suggest('aple'), contains('apple'));
      expect(SpellCheck.suggest('recieve'), contains('receive'));
      expect(SpellCheck.suggest('teh'), contains('the'));
      expect(SpellCheck.suggest('enviroment'), contains('environment'));
      expect(SpellCheck.suggest('Aple'), contains('Apple'));
      expect(SpellCheck.suggest('apple'), isEmpty);
    });

    test('checkText finds issues with offsets', () {
      final issues = SpellCheck.checkText('I likke apples and bananass.');
      expect(issues.map((i) => i.word), containsAll(['likke', 'bananass']));
      expect(issues.first.offset, 2);
      expect(SpellCheck.checkText('I like apples.'), isEmpty);
    });

    test('case helpers', () {
      expect(SpellCheck.convertCase('hello', CaseStyle.upper), 'HELLO');
      expect(SpellCheck.convertCase('HELLO', CaseStyle.lower), 'hello');
      expect(SpellCheck.convertCase('hELLO', CaseStyle.capitalized), 'Hello');
      expect(
        SpellCheck.convertCase('hello world', CaseStyle.title),
        'Hello World',
      );
      expect(SpellCheck.convertCase('Hello', CaseStyle.toggle), 'hELLO');
      expect(SpellCheck.isCapitalized('Hello'), isTrue);
      expect(SpellCheck.isAllUpper('HELLO'), isTrue);
    });
  });

  group('math problem generator', () {
    test('every unit/difficulty generates valid self-gradable problems', () {
      for (final unit in MathUnit.values) {
        for (var d = 1; d <= 3; d++) {
          for (var seed = 1; seed <= 12; seed++) {
            final p = MathProblemGenerator.generate(
              unit,
              difficulty: d,
              seed: seed * 31 + d,
            );
            expect(
              p.isValid,
              isTrue,
              reason: '${unit.label} d$d: ${p.question}',
            );
            expect(
              MathProblemGenerator.checkAnswer(p, p.answer),
              isTrue,
              reason:
                  '${unit.label} d$d seed$seed: ${p.question} -> ${p.answer}',
            );
          }
        }
      }
    });

    test('seed reproducibility', () {
      final a = MathProblemGenerator.generate(
        MathUnit.quadraticEquation,
        difficulty: 2,
        seed: 42,
      );
      final b = MathProblemGenerator.generate(
        MathUnit.quadraticEquation,
        difficulty: 2,
        seed: 42,
      );
      expect(a.question, b.question);
      expect(a.answer, b.answer);
      final set = MathProblemGenerator.generateSet(
        MathUnit.arithmetic,
        seed: 7,
        count: 5,
      );
      expect(set.length, 5);
    });

    test('grading accepts equivalents, rejects wrong answers', () {
      expect(MathProblemGenerator.answersEquivalent('1/2', '2/4'), isTrue);
      expect(MathProblemGenerator.answersEquivalent('1/2', '0.5'), isTrue);
      expect(MathProblemGenerator.answersEquivalent('x = 3', '3'), isTrue);
      expect(MathProblemGenerator.answersEquivalent('x = 2, 3', '3,2'), isTrue);
      expect(MathProblemGenerator.answersEquivalent('x > 3', '3 < x'), isTrue);
      expect(MathProblemGenerator.answersEquivalent('x > 3', 'x < 3'), isFalse);
      expect(
        MathProblemGenerator.answersEquivalent('(x + 2)(x + 3)', 'x² + 5x + 6'),
        isTrue,
      );
      expect(MathProblemGenerator.answersEquivalent('36π', '36pi'), isTrue);
      expect(MathProblemGenerator.answersEquivalent('3√2', '√18'), isTrue);
      expect(MathProblemGenerator.answersEquivalent('1 1/2', '3/2'), isTrue);
      expect(MathProblemGenerator.answersEquivalent('5', '6'), isFalse);
      expect(MathProblemGenerator.answersEquivalent('5', ''), isFalse);
      expect(MathProblemGenerator.evaluate('1/0'), isNull);
    });
  });

  group('ocr card parser', () {
    test('english word mode', () {
      final result = OcrCardParser.parseText(
        '1. apple りんご\nbanana - バナナ\nice cream アイスクリーム\njustenglish',
        mode: OcrCardMode.englishWord,
      );
      expect(result.candidates.length, 3);
      expect(result.candidates[0].front, 'apple');
      expect(result.candidates[0].back, 'りんご');
      expect(result.candidates[0].questionNumber, 1);
      expect(result.candidates[2].front, 'ice cream');
      expect(result.skipped.length, 1);
    });

    test('term definition mode', () {
      final result = OcrCardParser.parseText(
        '光合成：植物が光を使って養分を作る働き\n蒸発とは、液体が気体になること\n区切りのない行',
        mode: OcrCardMode.termDefinition,
      );
      expect(result.candidates.length, 2);
      expect(result.candidates[0].front, '光合成');
      expect(result.candidates[1].front, '蒸発');
      expect(result.skipped.length, 1);
    });

    test('qa mode pairs questions and answers, never invents', () {
      final result = OcrCardParser.parseText(
        'Q: 日本の首都は？\nA: 東京\n2. 水の化学式は？\nH2O\n問 フランスの首都は？ 答 パリ\n3. 答えのない問題',
        mode: OcrCardMode.qa,
      );
      expect(result.candidates.length, 3);
      expect(result.candidates[0].back, '東京');
      expect(result.candidates[1].questionNumber, 2);
      expect(result.candidates[1].back, 'H2O');
      expect(result.candidates[2].back, 'パリ');
      expect(result.skipped.length, 1);
    });

    test('kanji reading mode', () {
      final result = OcrCardParser.parseText(
        '漢字（かんじ）\n学校 がっこう\n先生：せんせい',
        mode: OcrCardMode.kanjiReading,
      );
      expect(result.candidates.length, 3);
      expect(result.candidates[0].front, '漢字');
      expect(result.candidates[0].back, 'かんじ');
      expect(result.candidates[2].back, 'せんせい');
    });

    test('columns mode with delimiter and column choice', () {
      final result = OcrCardParser.parseText(
        'りんご,apple,果物\nバナナ,banana,果物\n壊れた行',
        mode: OcrCardMode.columns,
        delimiter: ',',
        frontColumn: 1,
        backColumn: 0,
      );
      expect(result.candidates.length, 2);
      expect(result.candidates[0].front, 'apple');
      expect(result.candidates[0].back, 'りんご');
      expect(result.skipped.length, 1);
    });

    test('red text mode blanks the red part', () {
      final lines = [
        OcrLine.fromSegments(const [
          OcrSegment('日本の首都は'),
          OcrSegment('東京', colorValue: 0xFFE53935),
          OcrSegment('である。'),
        ]),
        const OcrLine('色情報のない行'),
        OcrLine.fromSegments(const [OcrSegment('全部赤い', isRed: true)]),
      ];
      final result = OcrCardParser.parse(lines, mode: OcrCardMode.redText);
      expect(result.candidates.length, 1);
      expect(result.candidates.single.front, '日本の首都は＿＿である。');
      expect(result.candidates.single.back, '東京');
      expect(result.skipped.length, 2);
    });

    test('duplicates are detected', () {
      final result = OcrCardParser.parseText(
        'apple りんご\napple りんご\nbanana バナナ',
        mode: OcrCardMode.englishWord,
      );
      expect(result.candidates.length, 2);
      expect(result.duplicates.length, 1);
    });
  });

  group('beautify', () {
    Stroke charStroke(double x, double y, double w, double h) => Stroke(
      pen: PenType.ball,
      colorValue: 0xFF000000,
      width: 2,
      points: [
        InkPoint(x, y),
        InkPoint(x + w, y + h * 0.2),
        InkPoint(x + w * 0.3, y + h),
      ],
    );

    test('unifies size, baseline and spacing; input untouched', () {
      // Three characters: uneven heights, baselines and gaps.
      final strokes = [
        charStroke(0, 10, 20, 30), // bottom 40
        charStroke(35, 0, 18, 50), // bottom 50, tall
        charStroke(90, 16, 22, 24), // bottom 40, far right
      ];
      final originalFirstY = strokes[0].points.first.y;
      final result = HandwritingBeautifier.beautify(
        strokes,
        options: const BeautifyOptions(strength: 1),
      );
      expect(strokes[0].points.first.y, originalFirstY);
      final clusters = HandwritingBeautifier.clusterCharacters(result);
      expect(clusters.length, 3);
      final heights = clusters.map((c) => c.height).toList();
      final bottoms = clusters.map((c) => c.bounds.bottom).toList();
      // Heights much closer than the original 24..50 spread.
      expect(
        heights.reduce((a, b) => a > b ? a : b) -
            heights.reduce((a, b) => a < b ? a : b),
        lessThan(12),
      );
      // Baselines aligned.
      expect(
        bottoms.reduce((a, b) => a > b ? a : b) -
            bottoms.reduce((a, b) => a < b ? a : b),
        lessThan(2),
      );
      // Pen properties preserved.
      expect(result[0].pen, PenType.ball);
      expect(result[0].id, strokes[0].id);
    });

    test('multi-stroke character clusters together', () {
      final strokes = [
        charStroke(0, 0, 20, 20),
        charStroke(2, 22, 16, 18), // second stroke of same kanji
        charStroke(60, 0, 20, 40),
      ];
      final clusters = HandwritingBeautifier.clusterCharacters(strokes);
      expect(clusters.length, 2);
    });

    test('strength 0 is identity, slant is corrected', () {
      final slanted = Stroke(
        pen: PenType.ball,
        colorValue: 0xFF000000,
        width: 2,
        points: [for (var i = 0; i <= 10; i++) InkPoint(i * 1.2, i * 4.0)],
      );
      final other = charStroke(60, 0, 20, 40);
      final identity = HandwritingBeautifier.beautify([
        slanted,
        other,
      ], options: const BeautifyOptions(strength: 0));
      expect(identity[0].points.first.x, slanted.points.first.x);
      expect(HandwritingBeautifier.estimateSlant([slanted]), greaterThan(0.2));
      final fixed = HandwritingBeautifier.beautify([
        slanted,
        other,
      ], options: const BeautifyOptions(strength: 1));
      expect(
        HandwritingBeautifier.estimateSlant([fixed[0]]).abs(),
        lessThan(0.1),
      );
    });

    test('empty and locked strokes pass through', () {
      expect(HandwritingBeautifier.beautify(const []), isEmpty);
      final locked = charStroke(0, 0, 20, 40)..locked = true;
      final result = HandwritingBeautifier.beautify([
        locked,
        charStroke(50, 5, 20, 30),
      ]);
      expect(result[0].points.first.x, 0);
      expect(result[0].locked, isTrue);
    });
  });
}
