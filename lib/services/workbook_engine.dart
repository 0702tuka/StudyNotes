/// Workbook （問題集） question generation and grading.
///
/// Sources: seeded math generator, built-in kanji dictionary + word
/// bank, built-in English vocabulary, parametric science calculations,
/// and the hand-authored question bank. Everything is offline.
library;

import 'dart:math' as math;

import '../data/kanji_data.dart';
import '../data/workbook_bank_japanese.dart';
import '../data/workbook_bank_science.dart';
import '../data/workbook_bank_social_english.dart';
import '../data/workbook_data.dart';
import '../data/workbook_explanations.dart';
import '../data/workbook_vocab.dart';
import 'math_problem_generator.dart';
import 'romaji.dart';

class WbQuestion {
  const WbQuestion({
    required this.prompt,
    required this.answer,
    this.choices = const [],
    this.explanation = '',
    this.hint = '',
    this.speakText,
    this.accept = const [],
    this.mathProblem,
  });

  final String prompt;

  /// Model answer shown after grading.
  final String answer;

  /// Shuffled choices; empty means free-text input.
  final List<String> choices;
  final String explanation;
  final String hint;

  /// English text to read aloud (listening questions).
  final String? speakText;

  /// Additional accepted answers for free-text grading.
  final List<String> accept;

  /// Set for generator math questions (equivalence grading).
  final MathProblem? mathProblem;

  bool get isChoice => choices.isNotEmpty;
}

/// Merged hand-authored bank.
final Map<String, List<BankQ>> workbookBank = {
  ...workbookBankJapanese,
  ...workbookBankScience,
  ...workbookBankSocialEnglish,
};

int workbookBankCount(WbUnit unit) => unit.source == WbSource.bank
    ? (workbookBank[unit.bankKey]?.length ?? 0)
    : 0;

class WorkbookEngine {
  WorkbookEngine._();

  /// 要点まとめ for a unit, shown before the questions when the
  /// explanation option is on. Every unit resolves to some text.
  static String explanationFor(WbUnit unit) {
    final keys = switch (unit.source) {
      WbSource.bank => [unit.bankKey ?? ''],
      WbSource.math => [for (final (m, _) in unit.math) 'math:${m.name}'],
      WbSource.scienceCalc => ['calc:${unit.calcKind}'],
      WbSource.kanji || WbSource.kanjiWord => ['field:kanji-${unit.field}'],
      WbSource.englishVocab => ['field:english-vocab'],
      WbSource.listening => ['field:english-listening'],
    };
    final parts = <String>[
      for (final k in keys)
        if (workbookExplanations[k] != null) workbookExplanations[k]!,
    ];
    if (parts.isNotEmpty) return parts.join('\n');
    return '・「${unit.name}」の要点を確認しながら解きましょう。\n'
        '・分からない問題はヒントを使い、解説を読んでから次に進みましょう。';
  }

  /// Generate [count] questions for [unit]. [seed] makes a session
  /// reproducible; bank questions are shuffled and cycle if needed.
  static List<WbQuestion> generate(
    WbUnit unit, {
    int count = 10,
    required int seed,
  }) {
    final r = math.Random(seed);
    final out = <WbQuestion>[];
    var guard = 0;
    while (out.length < count && guard < count * 30) {
      guard++;
      final q = _one(unit, r, seed + guard * 104729);
      if (q == null) continue;
      // Avoid immediate repeats within a session when possible.
      if (out.any((e) => e.prompt == q.prompt) && guard < count * 10) {
        continue;
      }
      out.add(q);
    }
    return out;
  }

  static WbQuestion? _one(WbUnit unit, math.Random r, int seed) {
    return switch (unit.source) {
      WbSource.math => _math(unit, r, seed),
      WbSource.kanji => _kanji(unit, r),
      WbSource.kanjiWord => _kanjiWord(unit, r),
      WbSource.englishVocab => _vocab(unit, r),
      WbSource.listening => _listening(unit, r),
      WbSource.bank => _bank(unit, r),
      WbSource.scienceCalc => _scienceCalc(unit, r),
    };
  }

  // ---- math -------------------------------------------------------------

  static WbQuestion _math(WbUnit unit, math.Random r, int seed) {
    final (mathUnit, difficulty) = unit.math[r.nextInt(unit.math.length)];
    final p = MathProblemGenerator.generate(
      mathUnit,
      difficulty: difficulty,
      seed: seed,
    );
    return WbQuestion(
      prompt: p.question,
      answer: p.answer,
      explanation: [p.explanation, ...p.steps].join('\n'),
      hint: p.hint,
      mathProblem: p,
    );
  }

  // ---- kanji dictionary ---------------------------------------------------

  static List<KanjiEntry> _kanjiPool(int grade) {
    // Cumulative up to the grade, like 漢検 scope.
    final pool = allKanji.where((e) => e.grade <= grade).toList();
    return pool.isEmpty ? allKanji : pool;
  }

  static WbQuestion? _kanji(WbUnit unit, math.Random r) {
    final pool = _kanjiPool(unit.level);
    final e = pool[r.nextInt(pool.length)];
    List<String> distractors(String correct, String Function(KanjiEntry) f) {
      final set = <String>{correct};
      var guard = 0;
      while (set.length < 4 && guard++ < 60) {
        final v = f(pool[r.nextInt(pool.length)]);
        if (v.isNotEmpty) set.add(v);
      }
      return set.toList()..shuffle(r);
    }

    switch (unit.field) {
      case 'radical':
        return WbQuestion(
          prompt: '「${e.kanji}」の部首はどれですか。',
          answer: e.radical,
          choices: distractors(e.radical, (x) => x.radical),
          explanation: '「${e.kanji}」の部首は「${e.radical}」、画数は${e.strokeCount}画です。',
          hint: '意味は「${e.meaning}」です。',
        );
      case 'compound':
        final withCompounds = pool
            .where((x) => x.compounds.isNotEmpty)
            .toList();
        if (withCompounds.isEmpty) return null;
        final c = withCompounds[r.nextInt(withCompounds.length)];
        final compound = c.compounds[r.nextInt(c.compounds.length)];
        final m = RegExp(r'^(.+?)（(.+?)）$').firstMatch(compound);
        if (m == null) return null;
        final word = m.group(1)!;
        final reading = m.group(2)!;
        return WbQuestion(
          prompt: '「$word」の読み方をひらがなで答えなさい。',
          answer: reading,
          explanation: '「$word」は「$reading」と読みます。',
          hint: '「${c.kanji}」は ${c.readingsLabel} です。',
        );
      case 'writing':
        final reading = e.kunReadings.isNotEmpty
            ? e.kunReadings.first
            : (e.onReadings.isNotEmpty
                  ? Romaji.katakanaToHiragana(e.onReadings.first)
                  : '');
        if (reading.isEmpty) return null;
        return WbQuestion(
          prompt: '「$reading（${e.meaning}）」を漢字一字で書きなさい。',
          answer: e.kanji,
          explanation:
              '「$reading」は「${e.kanji}」と書きます（${e.strokeCount}画、部首「${e.radical}」）。',
          hint: '部首は「${e.radical}」です。',
        );
      default: // reading
        final reading = e.kunReadings.isNotEmpty
            ? e.kunReadings.first
            : (e.onReadings.isNotEmpty
                  ? Romaji.katakanaToHiragana(e.onReadings.first)
                  : '');
        if (reading.isEmpty) return null;
        return WbQuestion(
          prompt: '「${e.kanji}」の読み方をひらがなで答えなさい。',
          answer: reading,
          accept: [
            ...e.kunReadings,
            for (final on in e.onReadings) Romaji.katakanaToHiragana(on),
          ],
          explanation:
              '「${e.kanji}」は ${e.readingsLabel} と読みます。意味は「${e.meaning}」。',
          hint: '意味は「${e.meaning}」です。',
        );
    }
  }

  // ---- kanji word bank ----------------------------------------------------

  static List<(String, String, String)> _wordPool(int level) {
    // Cumulative up to the level.
    final pool = <(String, String, String)>[];
    for (var l = 4; l <= level; l++) {
      pool.addAll(workbookKanjiWords[l] ?? const []);
    }
    return pool.isEmpty ? (workbookKanjiWords[4] ?? const []) : pool;
  }

  static WbQuestion? _kanjiWord(WbUnit unit, math.Random r) {
    List<String> choicesOf(String correct, List<String> candidates) {
      final set = <String>{correct};
      final shuffled = [...candidates]..shuffle(r);
      for (final c in shuffled) {
        if (set.length >= 4) break;
        if (c.isNotEmpty) set.add(c);
      }
      return set.toList()..shuffle(r);
    }

    switch (unit.field) {
      case 'idiom':
        final pool = <(String, String, String)>[];
        for (var l = 5; l <= math.max(5, unit.level); l++) {
          pool.addAll(workbookIdioms[l] ?? const []);
        }
        if (pool.isEmpty) return null;
        final (idiom, reading, meaning) = pool[r.nextInt(pool.length)];
        if (r.nextBool()) {
          return WbQuestion(
            prompt: '四字熟語「$idiom」の読み方をひらがなで答えなさい。',
            answer: reading,
            explanation: '「$idiom（$reading）」は「$meaning」という意味です。',
            hint: '意味は「$meaning」です。',
          );
        }
        return WbQuestion(
          prompt: '「$meaning」という意味の四字熟語はどれですか。',
          answer: idiom,
          choices: choicesOf(idiom, [for (final p in pool) p.$1]),
          explanation: '「$idiom（$reading）」は「$meaning」という意味です。',
        );
      case 'antonym':
        final pool = <(String, String, String, String)>[];
        for (var l = 5; l <= math.max(5, unit.level); l++) {
          pool.addAll(workbookAntonyms[l] ?? const []);
        }
        if (pool.isEmpty) return null;
        final (word, reading, antonym, antonymReading) =
            pool[r.nextInt(pool.length)];
        final flip = r.nextBool();
        final q = flip ? antonym : word;
        final qReading = flip ? antonymReading : reading;
        final a = flip ? word : antonym;
        final aReading = flip ? reading : antonymReading;
        return WbQuestion(
          prompt: '「$q（$qReading）」の対義語はどれですか。',
          answer: a,
          choices: choicesOf(a, [
            for (final p in pool) ...[p.$1, p.$3],
          ]),
          explanation: '「$q（$qReading）」の対義語は「$a（$aReading）」です。',
        );
      default:
        final pool = _wordPool(unit.level);
        if (pool.isEmpty) return null;
        final (word, reading, meaning) = pool[r.nextInt(pool.length)];
        switch (unit.field) {
          case 'writing':
            return WbQuestion(
              prompt: '「$reading（$meaning）」を漢字で書きなさい。',
              answer: word,
              explanation: '「$reading」は「$word」と書きます。',
              hint: '意味は「$meaning」です。',
            );
          case 'meaning':
            return WbQuestion(
              prompt: '「$word（$reading）」の意味として正しいものはどれですか。',
              answer: meaning,
              choices: choicesOf(meaning, [for (final p in pool) p.$3]),
              explanation: '「$word（$reading）」は「$meaning」という意味です。',
            );
          default: // reading
            return WbQuestion(
              prompt: '「$word」の読み方をひらがなで答えなさい。',
              answer: reading,
              explanation: '「$word」は「$reading」と読み、「$meaning」という意味です。',
              hint: '意味は「$meaning」です。',
            );
        }
    }
  }

  // ---- English --------------------------------------------------------------

  static List<(String, String)> _vocabPool(int level) {
    final pool = <(String, String)>[];
    for (var l = 1; l <= level; l++) {
      pool.addAll(workbookEnglishVocab[l] ?? const []);
    }
    return pool.isEmpty ? (workbookEnglishVocab[1] ?? const []) : pool;
  }

  static WbQuestion? _vocab(WbUnit unit, math.Random r) {
    final pool = _vocabPool(unit.level);
    if (pool.isEmpty) return null;
    final (word, meaning) = pool[r.nextInt(pool.length)];
    List<String> choicesOf(String correct, List<String> candidates) {
      final set = <String>{correct};
      final shuffled = [...candidates]..shuffle(r);
      for (final c in shuffled) {
        if (set.length >= 4) break;
        set.add(c);
      }
      return set.toList()..shuffle(r);
    }

    switch (r.nextInt(3)) {
      case 0:
        return WbQuestion(
          prompt: '「$word」の意味として正しいものはどれですか。',
          answer: meaning,
          choices: choicesOf(meaning, [for (final p in pool) p.$2]),
          explanation: '$word = $meaning',
          speakText: word,
        );
      case 1:
        return WbQuestion(
          prompt: '「$meaning」を英語で言うとどれですか。',
          answer: word,
          choices: choicesOf(word, [for (final p in pool) p.$1]),
          explanation: '$word = $meaning',
        );
      default:
        return WbQuestion(
          prompt: '「$meaning」を英語で書きなさい。',
          answer: word,
          explanation: '$word = $meaning',
          hint: '最初の文字は「${word[0]}」です。',
        );
    }
  }

  static WbQuestion? _listening(WbUnit unit, math.Random r) {
    final pool = _vocabPool(unit.level);
    if (pool.isEmpty) return null;
    final (word, meaning) = pool[r.nextInt(pool.length)];
    if (r.nextBool()) {
      return WbQuestion(
        prompt: '読み上げられた英単語を聞いて、スペルを入力しなさい。',
        answer: word,
        explanation: '$word = $meaning',
        hint: '意味は「$meaning」です。',
        speakText: word,
      );
    }
    final set = <String>{meaning};
    final shuffled = [...pool]..shuffle(r);
    for (final p in shuffled) {
      if (set.length >= 4) break;
      set.add(p.$2);
    }
    return WbQuestion(
      prompt: '読み上げられた英単語の意味として正しいものはどれですか。',
      answer: meaning,
      choices: set.toList()..shuffle(r),
      explanation: '$word = $meaning',
      speakText: word,
    );
  }

  // ---- hand-authored bank ---------------------------------------------------

  static WbQuestion? _bank(WbUnit unit, math.Random r) {
    final bank = workbookBank[unit.bankKey];
    if (bank == null || bank.isEmpty) return null;
    final q = bank[r.nextInt(bank.length)];
    final answers = q.answer.split('|');
    final choices = q.choices.isEmpty
        ? const <String>[]
        : (q.choices.split('|')..shuffle(r));
    return WbQuestion(
      prompt: q.q,
      answer: answers.first,
      choices: choices,
      explanation: q.exp,
      hint: q.hint,
      accept: answers.skip(1).toList(),
    );
  }

  // ---- parametric science calculations --------------------------------------

  static String _num(num v) {
    if (v == v.roundToDouble()) return '${v.toInt()}';
    return v.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  }

  static WbQuestion? _scienceCalc(WbUnit unit, math.Random r) {
    int range(int lo, int hi) => lo + r.nextInt(hi - lo + 1);
    switch (unit.calcKind) {
      case 'density':
        final volume = range(2, 20) * 5;
        final density = [0.8, 1.0, 1.2, 2.7, 4.5, 7.8, 8.9][r.nextInt(7)];
        final mass = volume * density;
        if (r.nextBool()) {
          return WbQuestion(
            prompt: '体積 ${volume}cm³、質量 ${_num(mass)}g の物質の密度は何 g/cm³ ですか。',
            answer: _num(density),
            accept: ['${_num(density)}g/cm³', '${_num(density)} g/cm3'],
            explanation:
                '密度 = 質量 ÷ 体積 = ${_num(mass)} ÷ $volume = ${_num(density)} g/cm³',
            hint: '密度 = 質量 ÷ 体積',
          );
        }
        return WbQuestion(
          prompt: '密度 ${_num(density)}g/cm³、体積 ${volume}cm³ の物質の質量は何gですか。',
          answer: _num(mass),
          accept: ['${_num(mass)}g'],
          explanation:
              '質量 = 密度 × 体積 = ${_num(density)} × $volume = ${_num(mass)} g',
          hint: '質量 = 密度 × 体積',
        );
      case 'speed':
        final t = range(2, 12);
        final a = range(1, 6);
        final v = a * t;
        if (r.nextBool()) {
          return WbQuestion(
            prompt: '静止していた物体が加速度 ${a}m/s² で $t 秒間加速した。速さは何 m/s になりますか。',
            answer: '$v',
            accept: ['$v m/s', '${v}m/s'],
            explanation: '速さ = 加速度 × 時間 = $a × $t = $v m/s',
            hint: 'v = at',
          );
        }
        final distance = range(3, 30) * 10;
        final time = range(2, 10);
        final speed = distance / time;
        return WbQuestion(
          prompt: '$distance m を $time 秒で進んだときの平均の速さは何 m/s ですか。',
          answer: _num(speed),
          accept: ['${_num(speed)}m/s', '${_num(speed)} m/s'],
          explanation: '速さ = 距離 ÷ 時間 = $distance ÷ $time = ${_num(speed)} m/s',
          hint: '速さ = 距離 ÷ 時間',
        );
      case 'ohm':
        final resistance = range(2, 30);
        final current = range(1, 8) / 2;
        final voltage = resistance * current;
        switch (r.nextInt(3)) {
          case 0:
            return WbQuestion(
              prompt:
                  '${resistance}Ω の抵抗に ${_num(current)}A の電流が流れている。電圧は何Vですか。',
              answer: _num(voltage),
              accept: ['${_num(voltage)}V'],
              explanation:
                  'V = RI = $resistance × ${_num(current)} = ${_num(voltage)} V',
              hint: 'オームの法則 V = RI',
            );
          case 1:
            return WbQuestion(
              prompt: '${_num(voltage)}V の電圧を ${resistance}Ω の抵抗に加えた。電流は何Aですか。',
              answer: _num(current),
              accept: ['${_num(current)}A'],
              explanation:
                  'I = V ÷ R = ${_num(voltage)} ÷ $resistance = ${_num(current)} A',
              hint: 'オームの法則 I = V ÷ R',
            );
          default:
            final power = voltage * current;
            return WbQuestion(
              prompt: '電圧 ${_num(voltage)}V、電流 ${_num(current)}A のときの電力は何Wですか。',
              answer: _num(power),
              accept: ['${_num(power)}W'],
              explanation:
                  'P = VI = ${_num(voltage)} × ${_num(current)} = ${_num(power)} W',
              hint: '電力 P = VI',
            );
        }
      case 'power':
        final voltage = [6, 12, 24, 100][r.nextInt(4)];
        final current = range(1, 10) / 2;
        final power = voltage * current;
        final minutes = range(2, 30);
        if (r.nextBool()) {
          return WbQuestion(
            prompt: '${voltage}V で ${_num(current)}A 流れる装置の電力は何Wですか。',
            answer: _num(power),
            accept: ['${_num(power)}W'],
            explanation:
                'P = VI = $voltage × ${_num(current)} = ${_num(power)} W',
            hint: 'P = VI',
          );
        }
        final energy = power * minutes * 60;
        return WbQuestion(
          prompt: '電力 ${_num(power)}W の装置を $minutes 分間使った。消費した電気エネルギーは何Jですか。',
          answer: _num(energy),
          accept: ['${_num(energy)}J'],
          explanation:
              'エネルギー = 電力 × 時間 = ${_num(power)} × ${minutes * 60} = ${_num(energy)} J',
          hint: '時間は秒に直します。',
        );
      case 'concentration':
        final solute = range(2, 40);
        final water = range(2, 20) * 10;
        final total = solute + water;
        final percent = solute / total * 100;
        if ((percent * 10) % 1 != 0 && r.nextBool()) {
          // Fall back to a clean variant.
          final s2 = [5, 10, 15, 20, 25][r.nextInt(5)];
          final t2 = 100;
          return WbQuestion(
            prompt: '水 ${t2 - s2}g に食塩 ${s2}g を溶かした。質量パーセント濃度は何%ですか。',
            answer: '$s2',
            accept: ['$s2%', '$s2 %'],
            explanation: '濃度 = 溶質 ÷ 溶液 × 100 = $s2 ÷ $t2 × 100 = $s2%',
            hint: '分母は溶液全体の質量です。',
          );
        }
        return WbQuestion(
          prompt: '水 ${water}g に物質 ${solute}g を溶かした。質量パーセント濃度は何%ですか。',
          answer: _num(percent),
          accept: ['${_num(percent)}%'],
          explanation:
              '濃度 = 溶質 ÷ 溶液 × 100 = $solute ÷ $total × 100 = ${_num(percent)}%',
          hint: '分母は溶液全体の質量です。',
        );
      case 'mol':
        final substances = <(String, int)>[
          ('水 H₂O', 18),
          ('二酸化炭素 CO₂', 44),
          ('酸素 O₂', 32),
          ('窒素 N₂', 28),
          ('塩化ナトリウム NaCl', 58),
          ('水酸化ナトリウム NaOH', 40),
          ('炭酸カルシウム CaCO₃', 100),
          ('メタン CH₄', 16),
          ('アンモニア NH₃', 17),
          ('塩化水素 HCl', 36),
        ];
        final (name, molar) = substances[r.nextInt(substances.length)];
        final moles = [0.1, 0.2, 0.25, 0.5, 1.0, 1.5, 2.0][r.nextInt(7)];
        final mass = molar * moles;
        switch (r.nextInt(3)) {
          case 0:
            return WbQuestion(
              prompt:
                  '$name（モル質量 ${molar}g/mol）が ${_num(mass)}g ある。物質量は何molですか。',
              answer: _num(moles),
              accept: ['${_num(moles)}mol'],
              explanation:
                  '物質量 = 質量 ÷ モル質量 = ${_num(mass)} ÷ $molar = ${_num(moles)} mol',
              hint: 'mol = g ÷ (g/mol)',
            );
          case 1:
            return WbQuestion(
              prompt: '$name（モル質量 ${molar}g/mol）${_num(moles)}mol の質量は何gですか。',
              answer: _num(mass),
              accept: ['${_num(mass)}g'],
              explanation:
                  '質量 = 物質量 × モル質量 = ${_num(moles)} × $molar = ${_num(mass)} g',
              hint: 'g = mol × (g/mol)',
            );
          default:
            final volume = moles * 22.4;
            return WbQuestion(
              prompt: '標準状態で気体 ${_num(moles)}mol の体積は何Lですか。',
              answer: _num(volume),
              accept: ['${_num(volume)}L'],
              explanation:
                  '体積 = 物質量 × 22.4 = ${_num(moles)} × 22.4 = ${_num(volume)} L',
              hint: '標準状態では1molで22.4Lです。',
            );
        }
      case 'genetics':
        final crosses = <(String, String, String, String)>[
          ('Aa', 'Aa', '3/4', '優性形質が現れる割合'),
          ('Aa', 'aa', '1/2', '優性形質が現れる割合'),
          ('AA', 'aa', '1', '優性形質が現れる割合'),
          ('Aa', 'Aa', '1/4', '劣性形質が現れる割合'),
          ('Aa', 'aa', '1/2', '劣性形質が現れる割合'),
        ];
        final (p1, p2, ratio, what) = crosses[r.nextInt(crosses.length)];
        final percent = switch (ratio) {
          '3/4' => '75%',
          '1/2' => '50%',
          '1/4' => '25%',
          _ => '100%',
        };
        return WbQuestion(
          prompt: '遺伝子型 $p1 の個体と $p2 の個体を交配した。子に$whatはどれですか（Aが優性）。',
          answer: percent,
          choices: ['25%', '50%', '75%', '100%']..shuffle(r),
          explanation: 'パネット方格で子の遺伝子型を数えると、$whatは $ratio（$percent）です。',
          hint: 'パネット方格を書いてみましょう。',
        );
      case 'earthquake':
        final distance = range(2, 20) * 8;
        final sp = distance ~/ 8;
        if (r.nextBool()) {
          return WbQuestion(
            prompt:
                '初期微動継続時間が $sp 秒だった。震源までの距離はおよそ何kmですか（大森公式: 距離 ≒ 8 × 初期微動継続時間）。',
            answer: '$distance',
            accept: ['${distance}km'],
            explanation: '距離 ≒ 8 × $sp = $distance km',
            hint: '大森公式を使います。',
          );
        }
        final pSpeed = 6;
        final sSpeed = 3;
        final d = range(3, 12) * 6;
        final diff = d ~/ sSpeed - d ~/ pSpeed;
        return WbQuestion(
          prompt:
              'P波の速さ ${pSpeed}km/s、S波の速さ ${sSpeed}km/s とする。震源から ${d}km の地点で、P波とS波の到着時刻の差は何秒ですか。',
          answer: '$diff',
          accept: ['$diff秒'],
          explanation: 'P波 ${d ~/ pSpeed}秒、S波 ${d ~/ sSpeed}秒。その差は $diff 秒です。',
          hint: 'それぞれの到着時刻を求めます。',
        );
      case 'humidity':
        final saturated = [10.0, 12.5, 20.0, 25.0, 30.0][r.nextInt(5)];
        final ratio = [0.4, 0.5, 0.6, 0.8][r.nextInt(4)];
        final actual = saturated * ratio;
        return WbQuestion(
          prompt:
              '飽和水蒸気量が ${_num(saturated)}g/m³ のとき、実際に含まれる水蒸気量が ${_num(actual)}g/m³ だった。湿度は何%ですか。',
          answer: _num(ratio * 100),
          accept: ['${_num(ratio * 100)}%'],
          explanation:
              '湿度 = 実際の水蒸気量 ÷ 飽和水蒸気量 × 100 = ${_num(actual)} ÷ ${_num(saturated)} × 100 = ${_num(ratio * 100)}%',
          hint: '湿度 = 実際 ÷ 飽和 × 100',
        );
      case 'wave':
        final freq = [2, 4, 5, 10, 20, 50, 100, 200, 340][r.nextInt(9)];
        final wavelength = [0.5, 1.0, 1.7, 2.0, 3.4, 5.0][r.nextInt(6)];
        final speed = freq * wavelength;
        if (r.nextBool()) {
          return WbQuestion(
            prompt: '振動数 ${freq}Hz、波長 ${_num(wavelength)}m の波の速さは何 m/s ですか。',
            answer: _num(speed),
            accept: ['${_num(speed)}m/s'],
            explanation:
                '速さ = 振動数 × 波長 = $freq × ${_num(wavelength)} = ${_num(speed)} m/s',
            hint: 'v = fλ',
          );
        }
        final period = 1 / freq;
        return WbQuestion(
          prompt: '振動数 ${freq}Hz の波の周期は何秒ですか。',
          answer: _num(period),
          accept: ['${_num(period)}秒', '1/$freq'],
          explanation: '周期 = 1 ÷ 振動数 = 1 ÷ $freq = ${_num(period)} 秒',
          hint: 'T = 1/f',
        );
      case 'motion':
        final mass = range(1, 10);
        final accel = range(1, 8);
        final force = mass * accel;
        switch (r.nextInt(3)) {
          case 0:
            return WbQuestion(
              prompt: '質量 ${mass}kg の物体に ${force}N の力を加えた。加速度は何 m/s² ですか。',
              answer: '$accel',
              accept: ['$accel m/s²', '${accel}m/s2'],
              explanation: 'a = F ÷ m = $force ÷ $mass = $accel m/s²',
              hint: '運動方程式 F = ma',
            );
          case 1:
            return WbQuestion(
              prompt: '質量 ${mass}kg の物体を加速度 ${accel}m/s² で加速するには何Nの力が必要ですか。',
              answer: '$force',
              accept: ['${force}N'],
              explanation: 'F = ma = $mass × $accel = $force N',
              hint: '運動方程式 F = ma',
            );
          default:
            final height = range(1, 10);
            final energy = mass * 10 * height;
            return WbQuestion(
              prompt:
                  '質量 ${mass}kg の物体が高さ ${height}m の位置にある。重力による位置エネルギー（g=10m/s²）は何Jですか。',
              answer: '$energy',
              accept: ['${energy}J'],
              explanation: 'U = mgh = $mass × 10 × $height = $energy J',
              hint: 'U = mgh',
            );
        }
      case 'ph':
        final exp = range(1, 6);
        final isAcid = r.nextBool();
        if (isAcid) {
          return WbQuestion(
            prompt: '水素イオン濃度が 1.0×10⁻$exp mol/L の水溶液のpHはいくつですか。',
            answer: '$exp',
            accept: ['pH$exp', 'pH $exp'],
            explanation: 'pH = -log₁₀[H⁺] = $exp',
            hint: 'pH = -log₁₀[H⁺]',
          );
        }
        final ph = 14 - exp;
        return WbQuestion(
          prompt: '水酸化物イオン濃度が 1.0×10⁻$exp mol/L の水溶液のpHはいくつですか（25℃）。',
          answer: '$ph',
          accept: ['pH$ph', 'pH $ph'],
          explanation: 'pOH = $exp、pH = 14 - pOH = $ph',
          hint: 'pH + pOH = 14',
        );
      default:
        return null;
    }
  }

  // ---- grading ---------------------------------------------------------------

  static String _normalize(String s) {
    var t = s.trim().toLowerCase();
    // Full-width ASCII to half-width.
    t = t.replaceAllMapped(RegExp(r'[！-～]'), (m) {
      return String.fromCharCode(m.group(0)!.codeUnitAt(0) - 0xFEE0);
    });
    t = t.replaceAll('　', ' ');
    t = t.replaceAll(RegExp(r'\s+'), '');
    t = Romaji.katakanaToHiragana(t);
    // Common unit/notation variants.
    t = t
        .replaceAll('cm3', 'cm³')
        .replaceAll('m/s2', 'm/s²')
        .replaceAll('・', '')
        .replaceAll('、', '')
        .replaceAll('。', '');
    return t;
  }

  static bool grade(WbQuestion q, String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return false;
    if (q.mathProblem != null) {
      return MathProblemGenerator.checkAnswer(q.mathProblem!, trimmed);
    }
    final candidates = [q.answer, ...q.accept];
    final normalizedInput = _normalize(trimmed);
    for (final c in candidates) {
      if (_normalize(c) == normalizedInput) return true;
      // Numeric equivalence (e.g. 0.50 vs 0.5, 75 vs 75.0).
      final a = double.tryParse(_normalize(c).replaceAll('%', ''));
      final b = double.tryParse(normalizedInput.replaceAll('%', ''));
      if (a != null && b != null && (a - b).abs() < 1e-9) return true;
    }
    return false;
  }
}
