/// Workbook （問題集） curriculum tree: grades 中1〜高3 by subject/unit,
/// plus 漢検・数検・英検 by level/field. Pure Dart.
///
/// Every unit is solvable: math units map onto the seeded math
/// generator, kanji units draw from the built-in kanji dictionary and
/// word bank, English units from the built-in vocabulary/grammar data,
/// science calculation units are parametrically generated, and the
/// rest sample the hand-authored question bank (workbook_bank_*.dart).
library;

import '../services/math_problem_generator.dart';

/// One hand-authored bank question. [choices] is pipe-separated and
/// must include the correct answer; empty means free-text input.
/// [answer] may list accepted alternatives pipe-separated (first is
/// the displayed model answer).
class BankQ {
  const BankQ(
    this.q,
    this.answer, [
    this.choices = '',
    this.exp = '',
    this.hint = '',
  ]);
  final String q;
  final String answer;
  final String choices;
  final String exp;
  final String hint;
}

enum WbSource {
  math,
  kanji,
  kanjiWord,
  englishVocab,
  bank,
  scienceCalc,
  listening,
}

class WbUnit {
  const WbUnit({
    required this.id,
    required this.name,
    required this.source,
    this.math = const [],
    this.bankKey,
    this.level = 0,
    this.field = '',
    this.calcKind = '',
  });

  final String id;
  final String name;
  final WbSource source;

  /// (generator unit, difficulty) pairs for [WbSource.math].
  final List<(MathUnit, int)> math;

  /// Key into the merged question bank for [WbSource.bank].
  final String? bankKey;

  /// Kanji school grade / vocab level / exam word level, by source.
  final int level;

  /// Sub-field: kanji reading/writing/radical/compound/idiom/antonym,
  /// english vocab/grammar/reading/listening.
  final String field;

  /// Parametric science calculation kind for [WbSource.scienceCalc].
  final String calcKind;

  /// Human-readable problem supply, e.g. 無限生成 / 全12問.
  String supplyLabel(int bankCount) => switch (source) {
    WbSource.bank => '全$bankCount問',
    _ => '無限生成',
  };
}

class WbSubject {
  const WbSubject(this.name, this.units);
  final String name;
  final List<WbUnit> units;
}

class WbGrade {
  const WbGrade(this.id, this.label, this.subjects);
  final String id;
  final String label;
  final List<WbSubject> subjects;
}

class WbExamLevel {
  const WbExamLevel(this.label, this.note, this.fields);
  final String label;

  /// Rough target, e.g. 中学校卒業程度.
  final String note;
  final List<WbUnit> fields;
}

class WbExam {
  const WbExam(this.id, this.label, this.description, this.levels);
  final String id;
  final String label;
  final String description;
  final List<WbExamLevel> levels;
}

/// A unit with its place in the tree, for recent/weak/recommended lists.
class WbUnitRef {
  const WbUnitRef(this.unit, this.context, this.subject);
  final WbUnit unit;

  /// e.g. 中2 ・ 数学 / 漢検 3級.
  final String context;
  final String subject;
  String get label => '$context ・ ${unit.name}';
}

// ---- terse unit constructors -------------------------------------------

WbUnit _m(String id, String name, List<(MathUnit, int)> math) =>
    WbUnit(id: id, name: name, source: WbSource.math, math: math);
WbUnit _b(String id, String name, String bankKey) =>
    WbUnit(id: id, name: name, source: WbSource.bank, bankKey: bankKey);
WbUnit _k(String id, String name, int grade, String field) => WbUnit(
  id: id,
  name: name,
  source: WbSource.kanji,
  level: grade,
  field: field,
);
WbUnit _kw(String id, String name, int level, String field) => WbUnit(
  id: id,
  name: name,
  source: WbSource.kanjiWord,
  level: level,
  field: field,
);
WbUnit _v(String id, String name, int level) => WbUnit(
  id: id,
  name: name,
  source: WbSource.englishVocab,
  level: level,
  field: 'vocab',
);
WbUnit _listen(String id, String name, int level) => WbUnit(
  id: id,
  name: name,
  source: WbSource.listening,
  level: level,
  field: 'listening',
);
WbUnit _calc(String id, String name, String kind) =>
    WbUnit(id: id, name: name, source: WbSource.scienceCalc, calcKind: kind);

// ---- grade tree ----------------------------------------------------------

final List<WbGrade> workbookGrades = [
  WbGrade('j1', '中学1年', [
    WbSubject('国語', [
      _k('j1-jp-kanji-r', '漢字の読み', 4, 'reading'),
      _k('j1-jp-kanji-w', '漢字の書き取り', 4, 'writing'),
      _b('j1-jp-grammar', '言葉のきまり（文法）', 'jp_grammar1'),
      _b('j1-jp-classic', '古文入門', 'jp_classic1'),
      _b('j1-jp-lit', '文学・表現', 'jp_literature_jh'),
    ]),
    WbSubject('数学', [
      _m('j1-ma-signed', '正負の数', [(MathUnit.signedNumbers, 1)]),
      _m('j1-ma-algebra', '文字と式', [(MathUnit.algebraicExpression, 1)]),
      _m('j1-ma-equation', '一次方程式', [(MathUnit.linearEquation, 1)]),
      _m('j1-ma-proportion', '比例・反比例', [(MathUnit.linearFunction, 1)]),
      _m('j1-ma-plane', '平面図形', [(MathUnit.planeGeometry, 1)]),
      _m('j1-ma-solid', '空間図形', [(MathUnit.solidGeometry, 1)]),
      _m('j1-ma-data', 'データの活用', [(MathUnit.statistics, 1)]),
    ]),
    WbSubject('英語', [
      _v('j1-en-vocab', '英単語', 1),
      _b('j1-en-grammar-a', 'be動詞・一般動詞', 'en_grammar_j1a'),
      _b('j1-en-grammar-b', '疑問詞・代名詞', 'en_grammar_j1b'),
      _listen('j1-en-listen', 'リスニング（単語）', 1),
    ]),
    WbSubject('理科', [
      _b('j1-sc-plant', '植物の生活と種類', 'sci_plant'),
      _b('j1-sc-animal', '動物の分類', 'sci_animal_class'),
      _b('j1-sc-physics', '光・音・力', 'sci_light_sound_force'),
      _calc('j1-sc-density', '密度・質量の計算', 'density'),
      _b('j1-sc-matter', '物質の姿・状態変化', 'sci_matter'),
      _b('j1-sc-earth', '大地の変化', 'sci_earth1'),
      _calc('j1-sc-quake', '地震の計算', 'earthquake'),
    ]),
    WbSubject('社会', [
      _b('j1-so-geo-world', '世界の姿', 'soc_geo_world'),
      _b('j1-so-geo-japan', '日本の姿', 'soc_geo_japan'),
      _b('j1-so-hist-ancient', '古代文明と日本', 'soc_history_ancient'),
    ]),
  ]),
  WbGrade('j2', '中学2年', [
    WbSubject('国語', [
      _k('j2-jp-kanji-r', '漢字の読み', 4, 'compound'),
      _k('j2-jp-kanji-w', '漢字の書き取り', 4, 'writing'),
      _b('j2-jp-grammar', '文法（用言・助詞）', 'jp_grammar2'),
      _b('j2-jp-classic', '古文', 'jp_classic2'),
      _b('j2-jp-lit', '文学・表現', 'jp_literature_jh'),
    ]),
    WbSubject('数学', [
      _m('j2-ma-expr', '式の計算', [
        (MathUnit.algebraicExpression, 2),
        (MathUnit.expansion, 1),
      ]),
      _m('j2-ma-simult', '連立方程式', [(MathUnit.simultaneousEquations, 1)]),
      _m('j2-ma-linear', '一次関数', [(MathUnit.linearFunction, 2)]),
      _m('j2-ma-geometry', '図形の性質', [(MathUnit.planeGeometry, 2)]),
      _m('j2-ma-prob', '確率', [(MathUnit.probability, 1)]),
    ]),
    WbSubject('英語', [
      _v('j2-en-vocab', '英単語', 2),
      _b('j2-en-grammar-a', '過去形・未来表現', 'en_grammar_j2a'),
      _b('j2-en-grammar-b', '助動詞・不定詞・動名詞', 'en_grammar_j2b'),
      _b('j2-en-grammar-c', '比較', 'en_grammar_j2c'),
      _b('j2-en-reading', '長文読解', 'en_reading_j'),
      _listen('j2-en-listen', 'リスニング（単語）', 2),
    ]),
    WbSubject('理科', [
      _b('j2-sc-chem', '化学変化と原子・分子', 'sci_chem_change'),
      _calc('j2-sc-conc', '質量パーセント濃度', 'concentration'),
      _b('j2-sc-animal', '動物の生活と生物の変遷', 'sci_animal_body'),
      _b('j2-sc-electric', '電流とその利用', 'sci_electric'),
      _calc('j2-sc-ohm', 'オームの法則・電力', 'ohm'),
      _b('j2-sc-weather', '気象とその変化', 'sci_weather'),
      _calc('j2-sc-humidity', '湿度の計算', 'humidity'),
    ]),
    WbSubject('社会', [
      _b('j2-so-hist-medieval', '中世の日本', 'soc_history_medieval'),
      _b('j2-so-hist-early', '近世の日本と世界', 'soc_history_early_modern'),
      _b('j2-so-geo-regions', '日本の諸地域', 'soc_geo_regions'),
    ]),
  ]),
  WbGrade('j3', '中学3年', [
    WbSubject('国語', [
      _kw('j3-jp-kanji-r', '漢字・熟語の読み', 5, 'reading'),
      _kw('j3-jp-kanji-w', '漢字・熟語の書き取り', 5, 'writing'),
      _b('j3-jp-grammar', '文法（助動詞・敬語）', 'jp_grammar3'),
      _b('j3-jp-classic', '古文', 'jp_classic3'),
      _b('j3-jp-kanbun', '漢文', 'jp_kanbun_jh'),
    ]),
    WbSubject('数学', [
      _m('j3-ma-expand', '展開・因数分解', [
        (MathUnit.expansion, 2),
        (MathUnit.factorization, 2),
      ]),
      _m('j3-ma-sqrt', '平方根', [(MathUnit.squareRoot, 2)]),
      _m('j3-ma-quadratic-eq', '二次方程式', [(MathUnit.quadraticEquation, 2)]),
      _m('j3-ma-quadratic-fn', '二次関数 y=ax²', [(MathUnit.quadraticFunction, 1)]),
      _m('j3-ma-circle', '相似・円', [(MathUnit.circle, 2)]),
      _m('j3-ma-pythagoras', '三平方の定理', [(MathUnit.pythagoras, 2)]),
      _m('j3-ma-sample', '標本調査・データ', [(MathUnit.statistics, 2)]),
    ]),
    WbSubject('英語', [
      _v('j3-en-vocab', '英単語', 3),
      _b('j3-en-grammar-a', '受動態・現在完了', 'en_grammar_j3a'),
      _b('j3-en-grammar-b', '関係代名詞', 'en_grammar_j3b'),
      _b('j3-en-grammar-c', '分詞・間接疑問文', 'en_grammar_j3c'),
      _b('j3-en-reading', '長文読解', 'en_reading_j'),
      _listen('j3-en-listen', 'リスニング（単語）', 3),
    ]),
    WbSubject('理科', [
      _b('j3-sc-repro', '生命の連続性', 'sci_reproduction'),
      _calc('j3-sc-genetics', '遺伝の確率', 'genetics'),
      _b('j3-sc-ion', '化学変化とイオン', 'sci_ion'),
      _b('j3-sc-motion', '運動とエネルギー', 'sci_motion_energy'),
      _calc('j3-sc-speed', '速さ・加速度の計算', 'speed'),
      _b('j3-sc-space', '地球と宇宙', 'sci_earth_space'),
    ]),
    WbSubject('社会', [
      _b('j3-so-hist-modern', '近代の日本と世界', 'soc_history_modern'),
      _b('j3-so-hist-now', '現代の日本と世界', 'soc_history_contemporary'),
      _b('j3-so-politics', '政治（憲法・国会・内閣）', 'soc_politics'),
      _b('j3-so-economics', '経済', 'soc_economics'),
      _b('j3-so-international', '国際社会', 'soc_international'),
    ]),
  ]),
  WbGrade('h1', '高校1年', [
    WbSubject('現代文', [
      _kw('h1-jp-kanji', '漢字・熟語', 6, 'reading'),
      _b('h1-jp-vocab', '評論・語彙', 'jp_modern_vocab'),
      _b('h1-jp-lit', '文学史', 'jp_modern_literature'),
    ]),
    WbSubject('古文', [
      _b('h1-kobun-vocab', '古文単語', 'jp_kobun_vocab'),
      _b('h1-kobun-grammar', '助動詞・文法', 'jp_kobun_grammar'),
      _b('h1-kobun-works', '作品・文学史', 'jp_kobun_works'),
    ]),
    WbSubject('漢文', [
      _b('h1-kanbun', '句形・語彙', 'jp_kanbun'),
      _b('h1-kanbun-works', '作品', 'jp_kanbun_works'),
    ]),
    WbSubject('数学I', [
      _m('h1-m1-expr', '数と式', [
        (MathUnit.expansion, 3),
        (MathUnit.factorization, 3),
        (MathUnit.squareRoot, 3),
      ]),
      _b('h1-m1-sets', '集合と命題', 'math_sets_logic'),
      _m('h1-m1-inequality', '一次不等式', [(MathUnit.inequality, 2)]),
      _m('h1-m1-quadratic', '二次関数', [(MathUnit.quadraticFunction, 2)]),
      _m('h1-m1-trig', '図形と計量（三角比）', [(MathUnit.trigRatio, 2)]),
      _m('h1-m1-data', 'データの分析', [(MathUnit.statistics, 3)]),
    ]),
    WbSubject('数学A', [
      _m('h1-ma-counting', '場合の数', [(MathUnit.combinatorics, 2)]),
      _m('h1-ma-prob', '確率', [(MathUnit.probability, 2)]),
      _m('h1-ma-geometry', '図形の性質', [
        (MathUnit.planeGeometry, 3),
        (MathUnit.circle, 3),
      ]),
      _b('h1-ma-integer', '整数の性質', 'math_integer'),
    ]),
    WbSubject('英語', [
      _v('h1-en-vocab', '英単語', 4),
      _b('h1-en-grammar', '文法（時制・助動詞・不定詞）', 'en_grammar_h1'),
      _b('h1-en-reading', '長文読解', 'en_reading_h1'),
      _listen('h1-en-listen', 'リスニング（単語）', 4),
    ]),
    WbSubject('物理基礎', [
      _b('h1-ph-mechanics', '運動と力', 'phys_mechanics'),
      _calc('h1-ph-motion', '運動方程式・等加速度', 'motion'),
      _b('h1-ph-heat-wave', '熱・波', 'phys_heat_wave'),
      _calc('h1-ph-wave', '波の計算', 'wave'),
      _b('h1-ph-electric', '電気', 'phys_electric_mag'),
    ]),
    WbSubject('化学基礎', [
      _b('h1-ch-structure', '物質の構成・原子', 'chem_structure'),
      _calc('h1-ch-mol', '物質量（モル）計算', 'mol'),
      _b('h1-ch-reaction', '化学反応・酸と塩基', 'chem_reaction'),
      _calc('h1-ch-ph', 'pH・中和の計算', 'ph'),
    ]),
    WbSubject('生物基礎', [
      _b('h1-bi-cell', '細胞・代謝', 'bio_cell'),
      _b('h1-bi-genetics', '遺伝子とその働き', 'bio_genetics'),
      _b('h1-bi-body', '体内環境', 'bio_body'),
      _b('h1-bi-ecology', '植生・生態系', 'bio_ecology'),
    ]),
    WbSubject('地学基礎', [
      _b('h1-geo-earth', '地球の姿・地殻', 'geo_earth'),
      _b('h1-geo-atmos', '大気・海洋', 'geo_atmosphere_ocean'),
      _b('h1-geo-space', '宇宙・太陽系', 'geo_space'),
    ]),
    WbSubject('地理総合', [_b('h1-so-geo', '地図・気候・産業', 'soc_geo_hs')]),
    WbSubject('歴史総合', [
      _b('h1-so-hist-japan', '日本史（近現代）', 'soc_history_japan_hs'),
      _b('h1-so-hist-world', '世界史（近現代）', 'soc_history_world_hs'),
    ]),
    WbSubject('公共', [_b('h1-so-public', '公共・政治経済の基礎', 'soc_public')]),
  ]),
  WbGrade('h2', '高校2年', [
    WbSubject('現代文', [
      _kw('h2-jp-kanji', '漢字・熟語', 7, 'reading'),
      _b('h2-jp-vocab', '評論・語彙', 'jp_modern_vocab'),
      _b('h2-jp-lit', '文学史', 'jp_modern_literature'),
    ]),
    WbSubject('古文', [
      _b('h2-kobun-vocab', '古文単語', 'jp_kobun_vocab'),
      _b('h2-kobun-grammar', '助動詞・敬語', 'jp_kobun_grammar'),
      _b('h2-kobun-works', '作品・文学史', 'jp_kobun_works'),
    ]),
    WbSubject('漢文', [
      _b('h2-kanbun', '句形・語彙', 'jp_kanbun'),
      _b('h2-kanbun-works', '作品', 'jp_kanbun_works'),
    ]),
    WbSubject('数学II', [
      _b('h2-m2-proof', '式と証明', 'math_proof_expr'),
      _m('h2-m2-complex', '複素数と方程式', [(MathUnit.quadraticEquation, 3)]),
      _b('h2-m2-geometry-eq', '図形と方程式', 'math_geometry_eq'),
      _m('h2-m2-trig', '三角関数', [(MathUnit.trigFunction, 2)]),
      _m('h2-m2-explog', '指数・対数関数', [(MathUnit.expLog, 2)]),
      _m('h2-m2-calculus', '微分・積分の考え', [
        (MathUnit.derivative, 1),
        (MathUnit.integral, 1),
      ]),
    ]),
    WbSubject('数学B', [
      _m('h2-mb-sequence', '数列', [(MathUnit.sequence, 2)]),
      _b('h2-mb-stats', '統計的な推測', 'math_stats_inference'),
      _b('h2-mb-society', '数学と社会生活', 'math_society'),
    ]),
    WbSubject('英語', [
      _v('h2-en-vocab', '英単語', 5),
      _b('h2-en-grammar', '文法（仮定法・分詞構文・関係詞）', 'en_grammar_h2'),
      _b('h2-en-reading', '長文読解', 'en_reading_h2'),
      _listen('h2-en-listen', 'リスニング（単語）', 5),
    ]),
    WbSubject('物理', [
      _b('h2-ph-mechanics', '力学', 'phys_mechanics'),
      _calc('h2-ph-motion', '運動方程式・エネルギー', 'motion'),
      _b('h2-ph-wave', '波動', 'phys_heat_wave'),
      _b('h2-ph-electric', '電磁気', 'phys_electric_mag'),
      _calc('h2-ph-power', '電力・電気量の計算', 'power'),
      _b('h2-ph-atom', '原子', 'phys_atom'),
    ]),
    WbSubject('化学', [
      _b('h2-ch-structure', '物質の状態・構造', 'chem_structure'),
      _calc('h2-ch-mol', '物質量・濃度計算', 'mol'),
      _b('h2-ch-reaction', '反応速度・平衡', 'chem_reaction'),
      _b('h2-ch-inorganic', '無機化学', 'chem_inorganic'),
      _b('h2-ch-organic', '有機化学', 'chem_organic'),
    ]),
    WbSubject('生物', [
      _b('h2-bi-cell', '細胞・分子生物学', 'bio_cell'),
      _b('h2-bi-genetics', '遺伝・進化', 'bio_genetics'),
      _calc('h2-bi-genetics-calc', '遺伝の計算', 'genetics'),
      _b('h2-bi-body', '動物の反応・調節', 'bio_body'),
      _b('h2-bi-ecology', '生態系・環境', 'bio_ecology'),
    ]),
    WbSubject('地学', [
      _b('h2-geo-earth', '固体地球', 'geo_earth'),
      _b('h2-geo-atmos', '大気・海洋', 'geo_atmosphere_ocean'),
      _b('h2-geo-space', '宇宙', 'geo_space'),
    ]),
    WbSubject('地理探究', [_b('h2-so-geo', '地域・産業・環境', 'soc_geo_hs')]),
    WbSubject('日本史探究', [_b('h2-so-hist-japan', '日本史', 'soc_history_japan_hs')]),
    WbSubject('世界史探究', [_b('h2-so-hist-world', '世界史', 'soc_history_world_hs')]),
    WbSubject('政治・経済', [
      _b('h2-so-polieco', '政治・経済', 'soc_politics_economics'),
    ]),
    WbSubject('倫理', [_b('h2-so-ethics', '倫理・思想', 'soc_ethics')]),
  ]),
  WbGrade('h3', '高校3年', [
    WbSubject('現代文', [
      _kw('h3-jp-kanji', '漢字・熟語', 8, 'reading'),
      _b('h3-jp-vocab', '評論・語彙', 'jp_modern_vocab'),
      _b('h3-jp-lit', '文学史', 'jp_modern_literature'),
    ]),
    WbSubject('古文', [
      _b('h3-kobun-vocab', '古文単語', 'jp_kobun_vocab'),
      _b('h3-kobun-grammar', '文法総合', 'jp_kobun_grammar'),
      _b('h3-kobun-works', '作品・文学史', 'jp_kobun_works'),
    ]),
    WbSubject('漢文', [
      _b('h3-kanbun', '句形・語彙', 'jp_kanbun'),
      _b('h3-kanbun-works', '作品', 'jp_kanbun_works'),
    ]),
    WbSubject('数学III', [
      _b('h3-m3-limit', '極限', 'math_limit'),
      _m('h3-m3-derivative', '微分法', [(MathUnit.derivative, 3)]),
      _m('h3-m3-integral', '積分法', [(MathUnit.integral, 3)]),
    ]),
    WbSubject('数学C', [
      _m('h3-mc-vector', 'ベクトル', [(MathUnit.vector, 2)]),
      _b('h3-mc-curve', '平面上の曲線', 'math_curve'),
      _b('h3-mc-complex', '複素数平面', 'math_complex_plane'),
    ]),
    WbSubject('数学I・A・II・B復習', [
      _m('h3-m-review1', '二次関数・三角比', [
        (MathUnit.quadraticFunction, 3),
        (MathUnit.trigRatio, 3),
      ]),
      _m('h3-m-review2', '確率・数列', [
        (MathUnit.probability, 3),
        (MathUnit.sequence, 3),
      ]),
      _m('h3-m-review3', '指数対数・三角関数', [
        (MathUnit.expLog, 3),
        (MathUnit.trigFunction, 3),
      ]),
    ]),
    WbSubject('英語', [
      _v('h3-en-vocab', '英単語', 6),
      _b('h3-en-grammar', '文法総合', 'en_grammar_h3'),
      _b('h3-en-reading', '長文読解', 'en_reading_h3'),
      _listen('h3-en-listen', 'リスニング（単語）', 6),
    ]),
    WbSubject('理科総合', [
      _b('h3-sc-physics', '物理総合', 'phys_mechanics'),
      _b('h3-sc-chemistry', '化学総合', 'chem_organic'),
      _b('h3-sc-biology', '生物総合', 'bio_genetics'),
      _calc('h3-sc-mol', '物質量計算', 'mol'),
      _calc('h3-sc-motion', '力学計算', 'motion'),
    ]),
    WbSubject('社会総合', [
      _b('h3-so-japan', '日本史総合', 'soc_history_japan_hs'),
      _b('h3-so-world', '世界史総合', 'soc_history_world_hs'),
      _b('h3-so-geo', '地理総合', 'soc_geo_hs'),
      _b('h3-so-polieco', '政治・経済総合', 'soc_politics_economics'),
    ]),
  ]),
];

// ---- exam trees ------------------------------------------------------------

List<WbUnit> _kankenFields(String prefix, int dictGrade, int wordLevel) => [
  if (dictGrade > 0) ...[
    _k('$prefix-reading', '読み', dictGrade, 'reading'),
    _k('$prefix-writing', '書き取り', dictGrade, 'writing'),
    _k('$prefix-radical', '部首', dictGrade, 'radical'),
    _k('$prefix-compound', '熟語の読み', dictGrade, 'compound'),
  ] else ...[
    _kw('$prefix-reading', '読み', wordLevel, 'reading'),
    _kw('$prefix-writing', '書き取り', wordLevel, 'writing'),
    _kw('$prefix-meaning', '熟語の意味', wordLevel, 'meaning'),
    _kw('$prefix-antonym', '対義語・類義語', wordLevel, 'antonym'),
    _kw('$prefix-idiom', '四字熟語', wordLevel, 'idiom'),
  ],
];

final List<WbExam> workbookExams = [
  WbExam('kanken', '漢検', '日本漢字能力検定', [
    WbExamLevel('10級', '小学1年修了程度', _kankenFields('kanken10', 1, 1)),
    WbExamLevel('9級', '小学2年修了程度', _kankenFields('kanken9', 2, 2)),
    WbExamLevel('8級', '小学3年修了程度', _kankenFields('kanken8', 3, 3)),
    WbExamLevel('7級', '小学4年修了程度', _kankenFields('kanken7', 4, 4)),
    // Dictionary data covers elementary grades 1-4; 6級+ use the
    // built-in word bank (熟語・四字熟語) at rising levels.
    WbExamLevel('6級', '小学5年修了程度', _kankenFields('kanken6', 0, 4)),
    WbExamLevel('5級', '小学6年修了程度', _kankenFields('kanken5', 0, 5)),
    WbExamLevel('4級', '中学校在学程度', _kankenFields('kanken4', 0, 6)),
    WbExamLevel('3級', '中学校卒業程度', _kankenFields('kanken3', 0, 7)),
    WbExamLevel('準2級', '高校在学程度', _kankenFields('kanken-pre2', 0, 8)),
    WbExamLevel('2級', '高校卒業・大学・一般程度', _kankenFields('kanken2', 0, 9)),
    WbExamLevel('準1級', '大学・一般程度', _kankenFields('kanken-pre1', 0, 10)),
    WbExamLevel('1級', '大学・一般程度（最上級）', _kankenFields('kanken1', 0, 11)),
  ]),
  WbExam('suken', '数検', '実用数学技能検定', [
    for (final (label, note, units)
        in <(String, String, List<(MathUnit, int)>)>[
          ('11級', '小学1年程度', [(MathUnit.arithmetic, 1)]),
          ('10級', '小学2年程度', [(MathUnit.arithmetic, 1)]),
          (
            '9級',
            '小学3年程度',
            [(MathUnit.arithmetic, 2), (MathUnit.decimalFraction, 1)],
          ),
          (
            '8級',
            '小学4年程度',
            [(MathUnit.arithmetic, 2), (MathUnit.decimalFraction, 2)],
          ),
          (
            '7級',
            '小学5年程度',
            [(MathUnit.decimalFraction, 2), (MathUnit.planeGeometry, 1)],
          ),
          (
            '6級',
            '小学6年程度',
            [(MathUnit.decimalFraction, 3), (MathUnit.solidGeometry, 1)],
          ),
          (
            '5級',
            '中学1年程度',
            [
              (MathUnit.signedNumbers, 1),
              (MathUnit.algebraicExpression, 1),
              (MathUnit.linearEquation, 1),
            ],
          ),
          (
            '4級',
            '中学2年程度',
            [
              (MathUnit.simultaneousEquations, 1),
              (MathUnit.linearFunction, 2),
              (MathUnit.probability, 1),
            ],
          ),
          (
            '3級',
            '中学3年程度',
            [
              (MathUnit.expansion, 2),
              (MathUnit.factorization, 2),
              (MathUnit.quadraticEquation, 2),
              (MathUnit.pythagoras, 2),
            ],
          ),
          (
            '準2級',
            '高校1年程度',
            [
              (MathUnit.quadraticFunction, 2),
              (MathUnit.trigRatio, 2),
              (MathUnit.combinatorics, 2),
            ],
          ),
          (
            '2級',
            '高校2年程度',
            [
              (MathUnit.trigFunction, 2),
              (MathUnit.expLog, 2),
              (MathUnit.sequence, 2),
              (MathUnit.derivative, 1),
            ],
          ),
          (
            '準1級',
            '高校3年程度',
            [
              (MathUnit.derivative, 3),
              (MathUnit.integral, 3),
              (MathUnit.vector, 2),
            ],
          ),
          (
            '1級',
            '大学程度',
            [
              (MathUnit.derivative, 3),
              (MathUnit.integral, 3),
              (MathUnit.vector, 3),
              (MathUnit.sequence, 3),
            ],
          ),
        ])
      WbExamLevel(label, note, [
        _m('suken-$label-calc', '計算技能', units),
        _m('suken-$label-applied', '数理技能（応用）', [
          for (final (u, d) in units) (u, (d + 1).clamp(1, 3)),
        ]),
      ]),
  ]),
  WbExam('eiken', '英検', '実用英語技能検定', [
    for (final (label, note, vocab, grammar, reading)
        in <(String, String, int, String, String)>[
          ('5級', '中学初級程度', 1, 'en_grammar_j1a', 'eiken_reading_5'),
          ('4級', '中学中級程度', 2, 'en_grammar_j2b', 'eiken_reading_4'),
          ('3級', '中学卒業程度', 3, 'en_grammar_j3a', 'eiken_reading_3'),
          ('準2級', '高校中級程度', 4, 'en_grammar_h1', 'eiken_reading_pre2'),
          ('2級', '高校卒業程度', 5, 'en_grammar_h2', 'eiken_reading_2'),
          ('準1級', '大学中級程度', 6, 'en_grammar_h3', 'eiken_reading_pre1'),
          ('1級', '大学上級程度', 7, 'en_grammar_h3', 'eiken_reading_1'),
        ])
      WbExamLevel(label, note, [
        _v('eiken-$label-vocab', '語彙', vocab),
        _b('eiken-$label-grammar', '文法・会話', grammar),
        _b('eiken-$label-reading', '読解', reading),
        _listen('eiken-$label-listen', 'リスニング（単語）', vocab),
      ]),
  ]),
];

/// All units flattened with context, keyed by unit id.
Map<String, WbUnitRef> workbookUnitIndex() {
  final map = <String, WbUnitRef>{};
  for (final grade in workbookGrades) {
    for (final subject in grade.subjects) {
      for (final unit in subject.units) {
        map[unit.id] = WbUnitRef(
          unit,
          '${grade.label} ・ ${subject.name}',
          subject.name,
        );
      }
    }
  }
  for (final exam in workbookExams) {
    for (final level in exam.levels) {
      for (final unit in level.fields) {
        map[unit.id] = WbUnitRef(
          unit,
          '${exam.label} ${level.label}',
          exam.label,
        );
      }
    }
  }
  return map;
}
