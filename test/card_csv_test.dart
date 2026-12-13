import 'package:flutter_test/flutter_test.dart';
import 'package:studynote/services/card_csv.dart';

void main() {
  group('parseCardRows (CSV paste import)', () {
    test('plain CSV', () {
      expect(parseCardRows('apple,りんご\nbanana,バナナ'), [
        ['apple', 'りんご'],
        ['banana', 'バナナ'],
      ]);
    });

    test('TSV', () {
      expect(parseCardRows('apple\tりんご\nbanana\tバナナ'), [
        ['apple', 'りんご'],
        ['banana', 'バナナ'],
      ]);
    });

    test('quoted fields with commas, quotes and newlines', () {
      final rows = parseCardRows(
        '"hello, world","こんにちは、世界"\n'
        '"say ""hi""","「やあ」と言う"\n'
        '"line1\nline2",複数行',
      );
      expect(rows, [
        ['hello, world', 'こんにちは、世界'],
        ['say "hi"', '「やあ」と言う'],
        ['line1\nline2', '複数行'],
      ]);
    });

    test('header row and blank lines are skipped', () {
      expect(parseCardRows('表,裏\n\napple,りんご\n'), [
        ['apple', 'りんご'],
      ]);
      expect(parseCardRows('front,back\napple,りんご'), [
        ['apple', 'りんご'],
      ]);
    });

    test('ChatGPT code fence output', () {
      expect(parseCardRows('```csv\napple,りんご\nbanana,バナナ\n```'), [
        ['apple', 'りんご'],
        ['banana', 'バナナ'],
      ]);
    });

    test('ChatGPT markdown table output', () {
      expect(
        parseCardRows(
          '| 問題 | 答え |\n|---|---|\n| apple | りんご |\n| banana | バナナ |',
        ),
        [
          ['apple', 'りんご'],
          ['banana', 'バナナ'],
        ],
      );
    });

    test('extra columns are kept (own export format)', () {
      expect(parseCardRows('表,裏,教科,単元,形式\napple,りんご,英語,Unit1,めくる'), [
        ['apple', 'りんご', '英語', 'Unit1', 'めくる'],
      ]);
    });

    test('garbage and empty input give no rows', () {
      expect(parseCardRows(''), isEmpty);
      expect(parseCardRows('ただの文章です'), isEmpty);
      expect(parseCardRows(',\n,,'), isEmpty);
    });
  });
}
