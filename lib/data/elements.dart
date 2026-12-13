/// Periodic table data: all 118 elements (general factual data,
/// standard atomic weights rounded). Electron configurations are
/// computed by the Madelung (n+l) filling rule with the well-known
/// exceptions, so they stay consistent for every element.
library;

enum ElementCategory {
  alkaliMetal('アルカリ金属'),
  alkalineEarth('アルカリ土類金属'),
  transitionMetal('遷移金属'),
  postTransitionMetal('典型金属'),
  metalloid('半金属'),
  nonmetal('非金属'),
  halogen('ハロゲン'),
  nobleGas('希ガス'),
  lanthanide('ランタノイド'),
  actinide('アクチノイド'),
  unknown('性質未解明');

  const ElementCategory(this.label);
  final String label;
}

class ChemicalElement {
  const ChemicalElement(
    this.atomicNumber,
    this.symbol,
    this.nameJa,
    this.atomicWeight,
    this.period,
    this.group,
    this.category,
    this.note,
  );

  final int atomicNumber;
  final String symbol;
  final String nameJa;

  /// Standard atomic weight (for synthetic elements, mass number of
  /// the longest-lived known isotope).
  final double atomicWeight;
  final int period;

  /// 1..18, or 0 for f-block elements shown in the detached rows.
  final int group;
  final ElementCategory category;

  /// Short property / use memo.
  final String note;

  bool get isFBlock => group == 0;

  /// Column (1..18) and row (1..9) in the usual display grid.
  /// f-block: Ce..Lu on row 8, Th..Lr on row 9, columns 3..17.
  int get gridColumn {
    if (!isFBlock) return group;
    final start = period == 6 ? 58 : 90; // Ce / Th
    return 3 + (atomicNumber - start);
  }

  int get gridRow => isFBlock ? period + 2 : period;

  String get electronConfiguration => electronConfigurationFor(atomicNumber);

  Map<String, dynamic> toJson() => {
    'z': atomicNumber,
    'symbol': symbol,
    'nameJa': nameJa,
    'weight': atomicWeight,
    'period': period,
    'group': group,
    'category': category.name,
  };
}

const List<ChemicalElement> allElements = [
  ChemicalElement(
    1,
    'H',
    '水素',
    1.008,
    1,
    1,
    ElementCategory.nonmetal,
    '最も軽い元素。燃えると水になる。',
  ),
  ChemicalElement(
    2,
    'He',
    'ヘリウム',
    4.003,
    1,
    18,
    ElementCategory.nobleGas,
    '反応しにくい気体。風船や冷却に使う。',
  ),
  ChemicalElement(
    3,
    'Li',
    'リチウム',
    6.94,
    2,
    1,
    ElementCategory.alkaliMetal,
    '最も軽い金属。リチウムイオン電池に使う。',
  ),
  ChemicalElement(
    4,
    'Be',
    'ベリリウム',
    9.012,
    2,
    2,
    ElementCategory.alkalineEarth,
    '軽くて硬い金属。合金に使う。',
  ),
  ChemicalElement(
    5,
    'B',
    'ホウ素',
    10.81,
    2,
    13,
    ElementCategory.metalloid,
    'ホウ酸や耐熱ガラスの原料。',
  ),
  ChemicalElement(
    6,
    'C',
    '炭素',
    12.011,
    2,
    14,
    ElementCategory.nonmetal,
    '有機化合物の骨格。ダイヤモンドや黒鉛になる。',
  ),
  ChemicalElement(
    7,
    'N',
    '窒素',
    14.007,
    2,
    15,
    ElementCategory.nonmetal,
    '空気の約78%を占める気体。',
  ),
  ChemicalElement(
    8,
    'O',
    '酸素',
    15.999,
    2,
    16,
    ElementCategory.nonmetal,
    '呼吸と燃焼に必要。地殻で最も多い元素。',
  ),
  ChemicalElement(
    9,
    'F',
    'フッ素',
    18.998,
    2,
    17,
    ElementCategory.halogen,
    '最も反応性が高い元素。',
  ),
  ChemicalElement(
    10,
    'Ne',
    'ネオン',
    20.180,
    2,
    18,
    ElementCategory.nobleGas,
    '放電で赤く光る。ネオンサインに使う。',
  ),
  ChemicalElement(
    11,
    'Na',
    'ナトリウム',
    22.990,
    3,
    1,
    ElementCategory.alkaliMetal,
    '水と激しく反応する軟らかい金属。食塩の成分。',
  ),
  ChemicalElement(
    12,
    'Mg',
    'マグネシウム',
    24.305,
    3,
    2,
    ElementCategory.alkalineEarth,
    '軽い金属。燃えると強い白い光を出す。',
  ),
  ChemicalElement(
    13,
    'Al',
    'アルミニウム',
    26.982,
    3,
    13,
    ElementCategory.postTransitionMetal,
    '軽くてさびにくい金属。缶や航空機に使う。',
  ),
  ChemicalElement(
    14,
    'Si',
    'ケイ素',
    28.085,
    3,
    14,
    ElementCategory.metalloid,
    '半導体の主原料。地殻で2番目に多い。',
  ),
  ChemicalElement(
    15,
    'P',
    'リン',
    30.974,
    3,
    15,
    ElementCategory.nonmetal,
    'DNAや骨の成分。マッチや肥料に使う。',
  ),
  ChemicalElement(
    16,
    'S',
    '硫黄',
    32.06,
    3,
    16,
    ElementCategory.nonmetal,
    '黄色の固体。硫酸の原料。',
  ),
  ChemicalElement(
    17,
    'Cl',
    '塩素',
    35.45,
    3,
    17,
    ElementCategory.halogen,
    '黄緑色の有毒な気体。消毒に使う。',
  ),
  ChemicalElement(
    18,
    'Ar',
    'アルゴン',
    39.948,
    3,
    18,
    ElementCategory.nobleGas,
    '空気中に約1%含まれる不活性気体。',
  ),
  ChemicalElement(
    19,
    'K',
    'カリウム',
    39.098,
    4,
    1,
    ElementCategory.alkaliMetal,
    '水と激しく反応。肥料や生体に必要。',
  ),
  ChemicalElement(
    20,
    'Ca',
    'カルシウム',
    40.078,
    4,
    2,
    ElementCategory.alkalineEarth,
    '骨や歯、石灰岩の成分。',
  ),
  ChemicalElement(
    21,
    'Sc',
    'スカンジウム',
    44.956,
    4,
    3,
    ElementCategory.transitionMetal,
    '軽量合金に使われる希少な金属。',
  ),
  ChemicalElement(
    22,
    'Ti',
    'チタン',
    47.867,
    4,
    4,
    ElementCategory.transitionMetal,
    '軽くて強くさびにくい金属。',
  ),
  ChemicalElement(
    23,
    'V',
    'バナジウム',
    50.942,
    4,
    5,
    ElementCategory.transitionMetal,
    '鋼を強くする合金元素。',
  ),
  ChemicalElement(
    24,
    'Cr',
    'クロム',
    52.00,
    4,
    6,
    ElementCategory.transitionMetal,
    'ステンレス鋼やめっきに使う。',
  ),
  ChemicalElement(
    25,
    'Mn',
    'マンガン',
    54.938,
    4,
    7,
    ElementCategory.transitionMetal,
    '鋼の製造や乾電池に使う。',
  ),
  ChemicalElement(
    26,
    'Fe',
    '鉄',
    55.845,
    4,
    8,
    ElementCategory.transitionMetal,
    '最も広く使われる金属。血液のヘモグロビンにも含まれる。',
  ),
  ChemicalElement(
    27,
    'Co',
    'コバルト',
    58.933,
    4,
    9,
    ElementCategory.transitionMetal,
    '磁石や電池の材料。',
  ),
  ChemicalElement(
    28,
    'Ni',
    'ニッケル',
    58.693,
    4,
    10,
    ElementCategory.transitionMetal,
    'ステンレス鋼や硬貨、電池に使う。',
  ),
  ChemicalElement(
    29,
    'Cu',
    '銅',
    63.546,
    4,
    11,
    ElementCategory.transitionMetal,
    '電気を通しやすい。電線に使う。',
  ),
  ChemicalElement(
    30,
    'Zn',
    '亜鉛',
    65.38,
    4,
    12,
    ElementCategory.transitionMetal,
    'トタン（亜鉛めっき鋼板）や乾電池に使う。',
  ),
  ChemicalElement(
    31,
    'Ga',
    'ガリウム',
    69.723,
    4,
    13,
    ElementCategory.postTransitionMetal,
    '約30℃で融ける金属。半導体に使う。',
  ),
  ChemicalElement(
    32,
    'Ge',
    'ゲルマニウム',
    72.630,
    4,
    14,
    ElementCategory.metalloid,
    '半導体材料。',
  ),
  ChemicalElement(
    33,
    'As',
    'ヒ素',
    74.922,
    4,
    15,
    ElementCategory.metalloid,
    '有毒な半金属。',
  ),
  ChemicalElement(
    34,
    'Se',
    'セレン',
    78.971,
    4,
    16,
    ElementCategory.nonmetal,
    '光で電気抵抗が変わる。コピー機などに使う。',
  ),
  ChemicalElement(
    35,
    'Br',
    '臭素',
    79.904,
    4,
    17,
    ElementCategory.halogen,
    '常温で液体の赤褐色の元素。',
  ),
  ChemicalElement(
    36,
    'Kr',
    'クリプトン',
    83.798,
    4,
    18,
    ElementCategory.nobleGas,
    'ランプの封入ガスなどに使う。',
  ),
  ChemicalElement(
    37,
    'Rb',
    'ルビジウム',
    85.468,
    5,
    1,
    ElementCategory.alkaliMetal,
    '反応性の高い軟らかい金属。',
  ),
  ChemicalElement(
    38,
    'Sr',
    'ストロンチウム',
    87.62,
    5,
    2,
    ElementCategory.alkalineEarth,
    '炎色反応で赤色を示す。花火に使う。',
  ),
  ChemicalElement(
    39,
    'Y',
    'イットリウム',
    88.906,
    5,
    3,
    ElementCategory.transitionMetal,
    'LEDやレーザーの材料。',
  ),
  ChemicalElement(
    40,
    'Zr',
    'ジルコニウム',
    91.224,
    5,
    4,
    ElementCategory.transitionMetal,
    '原子炉やセラミックスに使う。',
  ),
  ChemicalElement(
    41,
    'Nb',
    'ニオブ',
    92.906,
    5,
    5,
    ElementCategory.transitionMetal,
    '超伝導合金などに使う。',
  ),
  ChemicalElement(
    42,
    'Mo',
    'モリブデン',
    95.95,
    5,
    6,
    ElementCategory.transitionMetal,
    '鋼を強くする。融点が高い。',
  ),
  ChemicalElement(
    43,
    'Tc',
    'テクネチウム',
    98,
    5,
    7,
    ElementCategory.transitionMetal,
    '人工的に作られた最初の元素。医療検査に使う。',
  ),
  ChemicalElement(
    44,
    'Ru',
    'ルテニウム',
    101.07,
    5,
    8,
    ElementCategory.transitionMetal,
    '白金族金属。触媒に使う。',
  ),
  ChemicalElement(
    45,
    'Rh',
    'ロジウム',
    102.91,
    5,
    9,
    ElementCategory.transitionMetal,
    '排ガス浄化触媒に使う貴金属。',
  ),
  ChemicalElement(
    46,
    'Pd',
    'パラジウム',
    106.42,
    5,
    10,
    ElementCategory.transitionMetal,
    '水素をよく吸収する貴金属。触媒に使う。',
  ),
  ChemicalElement(
    47,
    'Ag',
    '銀',
    107.87,
    5,
    11,
    ElementCategory.transitionMetal,
    '電気伝導率が金属で最大。装飾品や電子部品に使う。',
  ),
  ChemicalElement(
    48,
    'Cd',
    'カドミウム',
    112.41,
    5,
    12,
    ElementCategory.transitionMetal,
    '有毒な金属。充電池などに使われた。',
  ),
  ChemicalElement(
    49,
    'In',
    'インジウム',
    114.82,
    5,
    13,
    ElementCategory.postTransitionMetal,
    '透明電極（ITO）の原料。',
  ),
  ChemicalElement(
    50,
    'Sn',
    'スズ',
    118.71,
    5,
    14,
    ElementCategory.postTransitionMetal,
    'はんだやブリキに使う軟らかい金属。',
  ),
  ChemicalElement(
    51,
    'Sb',
    'アンチモン',
    121.76,
    5,
    15,
    ElementCategory.metalloid,
    '難燃剤や合金に使う半金属。',
  ),
  ChemicalElement(
    52,
    'Te',
    'テルル',
    127.60,
    5,
    16,
    ElementCategory.metalloid,
    '太陽電池などに使う半金属。',
  ),
  ChemicalElement(
    53,
    'I',
    'ヨウ素',
    126.90,
    5,
    17,
    ElementCategory.halogen,
    '黒紫色の固体。昇華しやすい。甲状腺に必要。',
  ),
  ChemicalElement(
    54,
    'Xe',
    'キセノン',
    131.29,
    5,
    18,
    ElementCategory.nobleGas,
    '車のヘッドライトやイオンエンジンに使う。',
  ),
  ChemicalElement(
    55,
    'Cs',
    'セシウム',
    132.91,
    6,
    1,
    ElementCategory.alkaliMetal,
    '原子時計に使われる反応性の高い金属。',
  ),
  ChemicalElement(
    56,
    'Ba',
    'バリウム',
    137.33,
    6,
    2,
    ElementCategory.alkalineEarth,
    '炎色反応で黄緑色。胃の造影剤は硫酸バリウム。',
  ),
  ChemicalElement(
    57,
    'La',
    'ランタン',
    138.91,
    6,
    3,
    ElementCategory.lanthanide,
    'ランタノイドの最初の元素。光学ガラスに使う。',
  ),
  ChemicalElement(
    58,
    'Ce',
    'セリウム',
    140.12,
    6,
    0,
    ElementCategory.lanthanide,
    'ランタノイドで最も多い。ライターの火打石に使う。',
  ),
  ChemicalElement(
    59,
    'Pr',
    'プラセオジム',
    140.91,
    6,
    0,
    ElementCategory.lanthanide,
    '磁石やガラスの着色に使う。',
  ),
  ChemicalElement(
    60,
    'Nd',
    'ネオジム',
    144.24,
    6,
    0,
    ElementCategory.lanthanide,
    '強力なネオジム磁石の原料。',
  ),
  ChemicalElement(
    61,
    'Pm',
    'プロメチウム',
    145,
    6,
    0,
    ElementCategory.lanthanide,
    '放射性のランタノイド。',
  ),
  ChemicalElement(
    62,
    'Sm',
    'サマリウム',
    150.36,
    6,
    0,
    ElementCategory.lanthanide,
    'サマリウムコバルト磁石に使う。',
  ),
  ChemicalElement(
    63,
    'Eu',
    'ユウロピウム',
    151.96,
    6,
    0,
    ElementCategory.lanthanide,
    '蛍光体（赤色発光）に使う。',
  ),
  ChemicalElement(
    64,
    'Gd',
    'ガドリニウム',
    157.25,
    6,
    0,
    ElementCategory.lanthanide,
    'MRI造影剤などに使う。',
  ),
  ChemicalElement(
    65,
    'Tb',
    'テルビウム',
    158.93,
    6,
    0,
    ElementCategory.lanthanide,
    '蛍光体（緑色発光）に使う。',
  ),
  ChemicalElement(
    66,
    'Dy',
    'ジスプロシウム',
    162.50,
    6,
    0,
    ElementCategory.lanthanide,
    '磁石の耐熱性を高める。',
  ),
  ChemicalElement(
    67,
    'Ho',
    'ホルミウム',
    164.93,
    6,
    0,
    ElementCategory.lanthanide,
    'レーザーなどに使う。',
  ),
  ChemicalElement(
    68,
    'Er',
    'エルビウム',
    167.26,
    6,
    0,
    ElementCategory.lanthanide,
    '光ファイバー増幅器に使う。',
  ),
  ChemicalElement(
    69,
    'Tm',
    'ツリウム',
    168.93,
    6,
    0,
    ElementCategory.lanthanide,
    '希少なランタノイド。',
  ),
  ChemicalElement(
    70,
    'Yb',
    'イッテルビウム',
    173.05,
    6,
    0,
    ElementCategory.lanthanide,
    '原子時計やレーザーに使う。',
  ),
  ChemicalElement(
    71,
    'Lu',
    'ルテチウム',
    174.97,
    6,
    0,
    ElementCategory.lanthanide,
    'ランタノイドで最も重い。',
  ),
  ChemicalElement(
    72,
    'Hf',
    'ハフニウム',
    178.49,
    6,
    4,
    ElementCategory.transitionMetal,
    '原子炉の制御棒などに使う。',
  ),
  ChemicalElement(
    73,
    'Ta',
    'タンタル',
    180.95,
    6,
    5,
    ElementCategory.transitionMetal,
    'コンデンサに使う耐食性の高い金属。',
  ),
  ChemicalElement(
    74,
    'W',
    'タングステン',
    183.84,
    6,
    6,
    ElementCategory.transitionMetal,
    '金属で最も融点が高い。電球のフィラメントに使われた。',
  ),
  ChemicalElement(
    75,
    'Re',
    'レニウム',
    186.21,
    6,
    7,
    ElementCategory.transitionMetal,
    'ジェットエンジンの合金に使う。',
  ),
  ChemicalElement(
    76,
    'Os',
    'オスミウム',
    190.23,
    6,
    8,
    ElementCategory.transitionMetal,
    '密度が最も大きい元素。',
  ),
  ChemicalElement(
    77,
    'Ir',
    'イリジウム',
    192.22,
    6,
    9,
    ElementCategory.transitionMetal,
    'さびにくい貴金属。隕石の痕跡にもなる。',
  ),
  ChemicalElement(
    78,
    'Pt',
    '白金',
    195.08,
    6,
    10,
    ElementCategory.transitionMetal,
    '触媒や装飾品に使う貴金属。',
  ),
  ChemicalElement(
    79,
    'Au',
    '金',
    196.97,
    6,
    11,
    ElementCategory.transitionMetal,
    'さびない貴金属。電子部品や装飾品に使う。',
  ),
  ChemicalElement(
    80,
    'Hg',
    '水銀',
    200.59,
    6,
    12,
    ElementCategory.transitionMetal,
    '常温で液体の金属。有毒。',
  ),
  ChemicalElement(
    81,
    'Tl',
    'タリウム',
    204.38,
    6,
    13,
    ElementCategory.postTransitionMetal,
    '有毒な金属。',
  ),
  ChemicalElement(
    82,
    'Pb',
    '鉛',
    207.2,
    6,
    14,
    ElementCategory.postTransitionMetal,
    '重くて軟らかい金属。鉛蓄電池に使う。',
  ),
  ChemicalElement(
    83,
    'Bi',
    'ビスマス',
    208.98,
    6,
    15,
    ElementCategory.postTransitionMetal,
    '融点の低い金属。合金や医薬品に使う。',
  ),
  ChemicalElement(
    84,
    'Po',
    'ポロニウム',
    209,
    6,
    16,
    ElementCategory.postTransitionMetal,
    '放射性の元素。キュリー夫人が発見。',
  ),
  ChemicalElement(
    85,
    'At',
    'アスタチン',
    210,
    6,
    17,
    ElementCategory.halogen,
    '放射性で非常に希少なハロゲン。',
  ),
  ChemicalElement(
    86,
    'Rn',
    'ラドン',
    222,
    6,
    18,
    ElementCategory.nobleGas,
    '放射性の気体。',
  ),
  ChemicalElement(
    87,
    'Fr',
    'フランシウム',
    223,
    7,
    1,
    ElementCategory.alkaliMetal,
    '放射性で非常に希少なアルカリ金属。',
  ),
  ChemicalElement(
    88,
    'Ra',
    'ラジウム',
    226,
    7,
    2,
    ElementCategory.alkalineEarth,
    '放射性の元素。キュリー夫人が発見。',
  ),
  ChemicalElement(
    89,
    'Ac',
    'アクチニウム',
    227,
    7,
    3,
    ElementCategory.actinide,
    'アクチノイドの最初の元素。放射性。',
  ),
  ChemicalElement(
    90,
    'Th',
    'トリウム',
    232.04,
    7,
    0,
    ElementCategory.actinide,
    '放射性の金属。核燃料候補。',
  ),
  ChemicalElement(
    91,
    'Pa',
    'プロトアクチニウム',
    231.04,
    7,
    0,
    ElementCategory.actinide,
    '放射性の希少な元素。',
  ),
  ChemicalElement(
    92,
    'U',
    'ウラン',
    238.03,
    7,
    0,
    ElementCategory.actinide,
    '原子力発電の燃料。放射性。',
  ),
  ChemicalElement(
    93,
    'Np',
    'ネプツニウム',
    237,
    7,
    0,
    ElementCategory.actinide,
    '人工の放射性元素。',
  ),
  ChemicalElement(
    94,
    'Pu',
    'プルトニウム',
    244,
    7,
    0,
    ElementCategory.actinide,
    '人工の放射性元素。核燃料になる。',
  ),
  ChemicalElement(
    95,
    'Am',
    'アメリシウム',
    243,
    7,
    0,
    ElementCategory.actinide,
    '煙感知器に使われる人工元素。',
  ),
  ChemicalElement(
    96,
    'Cm',
    'キュリウム',
    247,
    7,
    0,
    ElementCategory.actinide,
    '人工の放射性元素。',
  ),
  ChemicalElement(
    97,
    'Bk',
    'バークリウム',
    247,
    7,
    0,
    ElementCategory.actinide,
    '人工の放射性元素。',
  ),
  ChemicalElement(
    98,
    'Cf',
    'カリホルニウム',
    251,
    7,
    0,
    ElementCategory.actinide,
    '中性子源に使う人工元素。',
  ),
  ChemicalElement(
    99,
    'Es',
    'アインスタイニウム',
    252,
    7,
    0,
    ElementCategory.actinide,
    '人工の放射性元素。',
  ),
  ChemicalElement(
    100,
    'Fm',
    'フェルミウム',
    257,
    7,
    0,
    ElementCategory.actinide,
    '人工の放射性元素。',
  ),
  ChemicalElement(
    101,
    'Md',
    'メンデレビウム',
    258,
    7,
    0,
    ElementCategory.actinide,
    '人工の放射性元素。',
  ),
  ChemicalElement(
    102,
    'No',
    'ノーベリウム',
    259,
    7,
    0,
    ElementCategory.actinide,
    '人工の放射性元素。',
  ),
  ChemicalElement(
    103,
    'Lr',
    'ローレンシウム',
    266,
    7,
    0,
    ElementCategory.actinide,
    '人工の放射性元素。',
  ),
  ChemicalElement(
    104,
    'Rf',
    'ラザホージウム',
    267,
    7,
    4,
    ElementCategory.transitionMetal,
    '人工の超重元素。',
  ),
  ChemicalElement(
    105,
    'Db',
    'ドブニウム',
    268,
    7,
    5,
    ElementCategory.transitionMetal,
    '人工の超重元素。',
  ),
  ChemicalElement(
    106,
    'Sg',
    'シーボーギウム',
    269,
    7,
    6,
    ElementCategory.transitionMetal,
    '人工の超重元素。',
  ),
  ChemicalElement(
    107,
    'Bh',
    'ボーリウム',
    270,
    7,
    7,
    ElementCategory.transitionMetal,
    '人工の超重元素。',
  ),
  ChemicalElement(
    108,
    'Hs',
    'ハッシウム',
    277,
    7,
    8,
    ElementCategory.transitionMetal,
    '人工の超重元素。',
  ),
  ChemicalElement(
    109,
    'Mt',
    'マイトネリウム',
    278,
    7,
    9,
    ElementCategory.unknown,
    '人工の超重元素。性質は未解明が多い。',
  ),
  ChemicalElement(
    110,
    'Ds',
    'ダームスタチウム',
    281,
    7,
    10,
    ElementCategory.unknown,
    '人工の超重元素。性質は未解明が多い。',
  ),
  ChemicalElement(
    111,
    'Rg',
    'レントゲニウム',
    282,
    7,
    11,
    ElementCategory.unknown,
    '人工の超重元素。性質は未解明が多い。',
  ),
  ChemicalElement(
    112,
    'Cn',
    'コペルニシウム',
    285,
    7,
    12,
    ElementCategory.transitionMetal,
    '人工の超重元素。',
  ),
  ChemicalElement(
    113,
    'Nh',
    'ニホニウム',
    286,
    7,
    13,
    ElementCategory.unknown,
    '日本で発見・命名された人工元素。',
  ),
  ChemicalElement(
    114,
    'Fl',
    'フレロビウム',
    289,
    7,
    14,
    ElementCategory.unknown,
    '人工の超重元素。性質は未解明が多い。',
  ),
  ChemicalElement(
    115,
    'Mc',
    'モスコビウム',
    290,
    7,
    15,
    ElementCategory.unknown,
    '人工の超重元素。性質は未解明が多い。',
  ),
  ChemicalElement(
    116,
    'Lv',
    'リバモリウム',
    293,
    7,
    16,
    ElementCategory.unknown,
    '人工の超重元素。性質は未解明が多い。',
  ),
  ChemicalElement(
    117,
    'Ts',
    'テネシン',
    294,
    7,
    17,
    ElementCategory.unknown,
    '人工の超重元素。性質は未解明が多い。',
  ),
  ChemicalElement(
    118,
    'Og',
    'オガネソン',
    294,
    7,
    18,
    ElementCategory.unknown,
    '人工の超重元素。性質は未解明が多い。',
  ),
];

final Map<String, ChemicalElement> elementBySymbol = {
  for (final e in allElements) e.symbol: e,
};

ChemicalElement? elementByNumber(int z) =>
    (z >= 1 && z <= allElements.length) ? allElements[z - 1] : null;

/// Search by symbol (case-insensitive), Japanese name, or number.
List<ChemicalElement> searchElements(String query) {
  final q = query.trim();
  if (q.isEmpty) return allElements;
  final lower = q.toLowerCase();
  return allElements.where((e) {
    return e.symbol.toLowerCase() == lower ||
        e.symbol.toLowerCase().startsWith(lower) ||
        e.nameJa.contains(q) ||
        '${e.atomicNumber}' == q;
  }).toList();
}

// ---- Electron configuration -------------------------------------------

const _subshellOrder = <(int, String, int)>[
  (1, 's', 2),
  (2, 's', 2),
  (2, 'p', 6),
  (3, 's', 2),
  (3, 'p', 6),
  (4, 's', 2),
  (3, 'd', 10),
  (4, 'p', 6),
  (5, 's', 2),
  (4, 'd', 10),
  (5, 'p', 6),
  (6, 's', 2),
  (4, 'f', 14),
  (5, 'd', 10),
  (6, 'p', 6),
  (7, 's', 2),
  (5, 'f', 14),
  (6, 'd', 10),
  (7, 'p', 6),
];

/// Known deviations from the Madelung rule, as full subshell counts
/// for the subshells that differ (key: '4s' etc.).
const _configExceptions = <int, Map<String, int>>{
  24: {'4s': 1, '3d': 5}, // Cr
  29: {'4s': 1, '3d': 10}, // Cu
  41: {'5s': 1, '4d': 4}, // Nb
  42: {'5s': 1, '4d': 5}, // Mo
  44: {'5s': 1, '4d': 7}, // Ru
  45: {'5s': 1, '4d': 8}, // Rh
  46: {'5s': 0, '4d': 10}, // Pd
  47: {'5s': 1, '4d': 10}, // Ag
  57: {'4f': 0, '5d': 1}, // La
  58: {'4f': 1, '5d': 1}, // Ce
  64: {'4f': 7, '5d': 1}, // Gd
  78: {'6s': 1, '5d': 9}, // Pt
  79: {'6s': 1, '5d': 10}, // Au
  89: {'5f': 0, '6d': 1}, // Ac
  90: {'5f': 0, '6d': 2}, // Th
  91: {'5f': 2, '6d': 1}, // Pa
  92: {'5f': 3, '6d': 1}, // U
  93: {'5f': 4, '6d': 1}, // Np
  96: {'5f': 7, '6d': 1}, // Cm
  103: {'6d': 0, '7p': 1}, // Lr (predicted)
};

const _nobleGases = <int, String>{
  2: 'He',
  10: 'Ne',
  18: 'Ar',
  36: 'Kr',
  54: 'Xe',
  86: 'Rn',
};

String _superscript(int n) {
  const digits = '⁰¹²³⁴⁵⁶⁷⁸⁹';
  return '$n'.split('').map((c) => digits[int.parse(c)]).join();
}

/// Subshell occupancy map, e.g. {'1s': 2, '2s': 2, '2p': 6, ...}.
Map<String, int> subshellOccupancy(int z) {
  final occ = <String, int>{};
  var left = z;
  for (final (n, l, cap) in _subshellOrder) {
    if (left <= 0) break;
    final take = left < cap ? left : cap;
    occ['$n$l'] = take;
    left -= take;
  }
  final ex = _configExceptions[z];
  if (ex != null) {
    ex.forEach((k, v) {
      if (v == 0) {
        occ.remove(k);
      } else {
        occ[k] = v;
      }
    });
  }
  return occ;
}

/// Noble-gas shorthand, e.g. Fe -> '[Ar] 4s² 3d⁶'.
/// For Z >= 104 the configuration is a prediction.
String electronConfigurationFor(int z) {
  if (z < 1 || z > 118) return '';
  final occ = subshellOccupancy(z);
  var core = 0;
  for (final n in _nobleGases.keys) {
    if (n < z) core = n;
  }
  final coreOcc = core == 0 ? <String, int>{} : subshellOccupancy(core);
  final parts = <String>[];
  if (core > 0) parts.add('[${_nobleGases[core]}]');
  for (final (n, l, _) in _subshellOrder) {
    final key = '$n$l';
    final count = occ[key] ?? 0;
    if (count > 0 && count != (coreOcc[key] ?? 0)) {
      parts.add('$key${_superscript(count)}');
    }
  }
  final suffix = z >= 104 ? '（推定）' : '';
  return '${parts.join(' ')}$suffix';
}

/// Electrons per shell (K, L, M, ...), e.g. Na -> [2, 8, 1].
List<int> shellElectrons(int z) {
  final occ = subshellOccupancy(z);
  final shells = <int, int>{};
  occ.forEach((key, count) {
    final n = int.parse(key[0]);
    shells[n] = (shells[n] ?? 0) + count;
  });
  final maxN = shells.keys.fold(0, (a, b) => a > b ? a : b);
  return [for (var n = 1; n <= maxN; n++) shells[n] ?? 0];
}

/// Note-insertion payload for a selection of elements.
/// kind='periodic'; consumed by the editor when it supports it.
Map<String, dynamic> periodicNoteData(List<ChemicalElement> selected) => {
  'kind': 'periodic',
  'title': '周期表',
  'elements': selected.map((e) => e.toJson()).toList(),
  'symbols': selected.map((e) => e.symbol).toList(),
};
