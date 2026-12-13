/// Phase-3 subject tools: physics, biology/earth science, social studies,
/// music, Japanese and diagram tools. Every screen is fully operable
/// offline (real calculations / drawing / editing, no dummy buttons).
///
/// Note insertion: screens accept [SubjectInsertCallback]; when given, an
/// 「挿入」 button returns `(kind, data)` for a DynamicObject. Data maps
/// are plain JSON (all keys optional on read, unknown keys ignored) so
/// older/newer versions stay compatible. [SubjectObjectCanvas] renders a
/// stored object inside the editor and [buildSpecialistTool] re-opens the
/// matching editor screen for re-editing.
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/elements.dart';
import '../models/models.dart';
import '../services/library_provider.dart';
import 'chem_screen.dart';
import 'graph_tool.dart';
import 'kanji_screen.dart';
import 'math_calc_screen.dart';
import 'periodic_screen.dart';
import 'stats_tool.dart';
import 'tts_screen.dart';
import 'zoomable_canvas.dart';

typedef SubjectInsertCallback = void Function(
  String kind,
  Map<String, dynamic> data,
);

const List<int> subjectPalette = [
  0xFF1565C0,
  0xFFC62828,
  0xFF2E7D32,
  0xFFEF6C00,
  0xFF6A1B9A,
  0xFF00838F,
  0xFFAD1457,
  0xFF558B2F,
  0xFF283593,
  0xFFD84315,
];

/// DynamicObject kinds handled by the specialist tools (tap to re-edit).
const Set<String> specialistObjectKinds = {
  'graph',
  'stats',
  'periodic',
  'sheet',
  'force',
  'motion',
  'physics',
  'circuit',
  'wave',
  'punnett',
  'foodchain',
  'strata',
  'solar',
  'moon',
  'timeline',
  'relation',
  'map',
  'music',
  'chord',
  'vertical',
  'ruby',
  'flowchart',
  'mindmap',
  'truthtable',
  'pyramid',
  'supplydemand',
};

/// (kind, label, icon) entries for the editor's specialist-tool menu.
const List<(String, String, IconData)> specialistToolMenu = [
  ('graph', '関数グラフ', Icons.show_chart_outlined),
  ('stats', '統計グラフ', Icons.bar_chart_outlined),
  ('periodic', '周期表', Icons.grid_view_outlined),
  ('sheet', '表計算', Icons.table_chart_outlined),
  ('force', '力の作図', Icons.open_with_outlined),
  ('motion', '運動グラフ', Icons.trending_up_outlined),
  ('physics', '物理公式計算', Icons.bolt_outlined),
  ('circuit', '電気回路図', Icons.electrical_services_outlined),
  ('wave', '波形・干渉', Icons.waves_outlined),
  ('punnett', '遺伝の組み合わせ表', Icons.grid_on_outlined),
  ('foodchain', '食物連鎖図', Icons.eco_outlined),
  ('strata', '地層図', Icons.layers_outlined),
  ('solar', '太陽系モデル', Icons.public_outlined),
  ('moon', '月の満ち欠け', Icons.nightlight_outlined),
  ('timeline', '年表', Icons.timeline_outlined),
  ('relation', '人物相関図', Icons.hub_outlined),
  ('map', '白地図色分け', Icons.map_outlined),
  ('music', '音符入力（五線譜）', Icons.music_note_outlined),
  ('chord', 'コード表', Icons.piano_outlined),
  ('vertical', '縦書き', Icons.vertical_align_top_outlined),
  ('ruby', 'ルビ付き文章', Icons.text_fields_outlined),
  ('flowchart', 'フローチャート', Icons.account_tree_outlined),
  ('mindmap', 'マインドマップ', Icons.bubble_chart_outlined),
  ('truthtable', '真理値表', Icons.fact_check_outlined),
  ('pyramid', '人口ピラミッド', Icons.people_outlined),
  ('supplydemand', '需要・供給曲線', Icons.swap_horiz_outlined),
];

/// Builds the editor screen for a stored DynamicObject [kind], or null
/// when the kind is not a specialist tool.
Widget? buildSpecialistTool(
  String kind, {
  Map<String, dynamic>? initialData,
  SubjectInsertCallback? onInsert,
}) {
  void Function(Map<String, dynamic>)? wrap(String k) =>
      onInsert == null ? null : (data) => onInsert(k, data);
  return switch (kind) {
    'graph' => GraphToolScreen(
      initialData: initialData,
      onInsert: wrap('graph'),
    ),
    'stats' => StatsToolScreen(
      initialData: initialData,
      onInsert: wrap('stats'),
    ),
    'periodic' => PeriodicScreen(onInsertToNote: wrap('periodic')),
    'sheet' => SheetToolScreen(onInsert: onInsert, initialData: initialData),
    'force' => ForceToolScreen(onInsert: onInsert, initialData: initialData),
    'motion' => MotionGraphScreen(onInsert: onInsert, initialData: initialData),
    'physics' => PhysicsFormulaScreen(
      onInsert: onInsert,
      initialData: initialData,
    ),
    'circuit' => CircuitToolScreen(
      onInsert: onInsert,
      initialData: initialData,
    ),
    'wave' => WaveToolScreen(onInsert: onInsert, initialData: initialData),
    'punnett' => PunnettScreen(onInsert: onInsert, initialData: initialData),
    'foodchain' => FoodChainScreen(
      onInsert: onInsert,
      initialData: initialData,
    ),
    'strata' => StrataScreen(onInsert: onInsert, initialData: initialData),
    'solar' => SolarSystemScreen(onInsert: onInsert, initialData: initialData),
    'moon' => MoonPhaseScreen(onInsert: onInsert, initialData: initialData),
    'timeline' => TimelineToolScreen(
      onInsert: onInsert,
      initialData: initialData,
    ),
    'relation' => RelationDiagramScreen(
      onInsert: onInsert,
      initialData: initialData,
    ),
    'map' => PrefectureMapScreen(onInsert: onInsert, initialData: initialData),
    'music' => MusicStaffScreen(onInsert: onInsert, initialData: initialData),
    'chord' => ChordToolScreen(onInsert: onInsert, initialData: initialData),
    'vertical' => VerticalTextScreen(
      onInsert: onInsert,
      initialData: initialData,
    ),
    'ruby' => RubyTextScreen(onInsert: onInsert, initialData: initialData),
    'flowchart' => FlowchartScreen(
      onInsert: onInsert,
      initialData: initialData,
    ),
    'mindmap' => MindMapScreen(onInsert: onInsert, initialData: initialData),
    'truthtable' => TruthTableScreen(
      onInsert: onInsert,
      initialData: initialData,
    ),
    'pyramid' => PopulationPyramidScreen(
      onInsert: onInsert,
      initialData: initialData,
    ),
    'supplydemand' => SupplyDemandScreen(
      onInsert: onInsert,
      initialData: initialData,
    ),
    _ => null,
  };
}

/// Builds a tool screen by tools-catalog id (null = not handled here;
/// the caller handles calculator / ChatGPT / tab / hint entries).
Widget? buildSubjectTool(String id) => switch (id) {
  'math-calc' => const MathCalcScreen(),
  'function-graph' => const GraphToolScreen(),
  'stats-graph' => const StatsToolScreen(),
  'periodic' => const PeriodicScreen(),
  'mol' => const ChemScreen(),
  'physics' => const ForceToolScreen(),
  'motion-graph' => const MotionGraphScreen(),
  'physics-formula' => const PhysicsFormulaScreen(),
  'unit-convert' => const UnitConverterScreen(),
  'physics-constants' => const PhysicalConstantsScreen(),
  'circuit' => const CircuitToolScreen(),
  'wave' => const WaveToolScreen(),
  'punnett' => const PunnettScreen(),
  'food-chain' => const FoodChainScreen(),
  'strata' => const StrataScreen(),
  'solar-system' => const SolarSystemScreen(),
  'moon-phase' => const MoonPhaseScreen(),
  'weather-symbols' => const WeatherSymbolsScreen(),
  'timeline' => const TimelineToolScreen(),
  'relation' => const RelationDiagramScreen(),
  'prefecture-map' => const PrefectureMapScreen(),
  'music-staff' => const MusicStaffScreen(),
  'chord' => const ChordToolScreen(),
  'metronome' => const MetronomeScreen(),
  'vertical-text' => const VerticalTextScreen(),
  'ruby-text' => const RubyTextScreen(),
  'kobun' => const KobunVocabScreen(),
  'sheet' => const SheetToolScreen(),
  'flowchart' => const FlowchartScreen(),
  'mindmap' => const MindMapScreen(),
  'truth-table' => const TruthTableScreen(),
  'population-pyramid' => const PopulationPyramidScreen(),
  'supply-demand' => const SupplyDemandScreen(),
  'kanji' => const KanjiScreen(),
  'english-dict' => const EnglishDictScreen(),
  'tts' => const TtsScreen(),
  _ => null,
};

// ---------------------------------------------------------------------------
// Shared formatting / parsing helpers
// ---------------------------------------------------------------------------

String fmtNum(num v, {int digits = 4}) {
  if (!v.isFinite) return '—';
  if (v == v.roundToDouble() && v.abs() < 1e15) return '${v.toInt()}';
  var s = v.toStringAsPrecision(digits + 2);
  if (s.contains('e') || s.contains('E')) return s;
  s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  return s;
}

double? parseNumText(String text) =>
    double.tryParse(text.trim().replaceAll(',', ''));

List<String> _strList(Object? v) => [
  if (v is List)
    for (final e in v) '$e',
];

List<Map<String, dynamic>> _mapList(Object? v) => [
  if (v is List)
    for (final e in v)
      if (e is Map) Map<String, dynamic>.from(e),
];

double _numOf(Object? v, double fallback) =>
    v is num ? v.toDouble() : (parseNumText('$v') ?? fallback);

// ---------------------------------------------------------------------------
// Physics: forces, motion, formulas, units, constants, circuits, waves
// ---------------------------------------------------------------------------

class ForceVector {
  const ForceVector(this.magnitude, this.angleDeg);
  final double magnitude;

  /// Degrees from the +x axis, counter-clockwise.
  final double angleDeg;
  double get fx => magnitude * math.cos(angleDeg * math.pi / 180);
  double get fy => magnitude * math.sin(angleDeg * math.pi / 180);
  Map<String, dynamic> toJson() => {'magnitude': magnitude, 'angle': angleDeg};
  factory ForceVector.fromJson(Map<String, dynamic> j) =>
      ForceVector(_numOf(j['magnitude'], 0), _numOf(j['angle'], 0));
}

/// Component decomposition of a force.
(double, double) decomposeForce(double magnitude, double angleDeg) =>
    ForceVector(magnitude, angleDeg).let((v) => (v.fx, v.fy));

extension<T> on T {
  R let<R>(R Function(T) f) => f(this);
}

/// Resultant (合力) of several forces.
ForceVector resultantForce(List<ForceVector> forces) {
  var fx = 0.0, fy = 0.0;
  for (final f in forces) {
    fx += f.fx;
    fy += f.fy;
  }
  final mag = math.sqrt(fx * fx + fy * fy);
  final angle = mag < 1e-12 ? 0.0 : math.atan2(fy, fx) * 180 / math.pi;
  return ForceVector(mag, angle);
}

/// Uniformly accelerated motion at time [t]: velocity and displacement.
({double v, double x}) motionAt({
  required double v0,
  required double a,
  required double t,
}) => (v: v0 + a * t, x: v0 * t + 0.5 * a * t * t);

class PhysicsFormula {
  const PhysicsFormula(
    this.id,
    this.category,
    this.name,
    this.formula,
    this.inputs,
    this.defaults,
    this.unit,
  );
  final String id;
  final String category;
  final String name;
  final String formula;

  /// Input labels with units, e.g. `質量 m [kg]`.
  final List<String> inputs;
  final List<double> defaults;
  final String unit;
}

const List<PhysicsFormula> physicsFormulas = [
  PhysicsFormula(
    'v-at',
    '力学',
    '速度（等加速度）',
    'v = v₀ + at',
    ['初速度 v₀ [m/s]', '加速度 a [m/s²]', '時間 t [s]'],
    [0, 2, 3],
    'm/s',
  ),
  PhysicsFormula(
    'x-at',
    '力学',
    '変位（等加速度）',
    'x = v₀t + ½at²',
    ['初速度 v₀ [m/s]', '加速度 a [m/s²]', '時間 t [s]'],
    [0, 2, 3],
    'm',
  ),
  PhysicsFormula(
    'f-ma',
    '力学',
    '運動方程式',
    'F = ma',
    ['質量 m [kg]', '加速度 a [m/s²]'],
    [2, 3],
    'N',
  ),
  PhysicsFormula(
    'weight',
    '力学',
    '重力',
    'W = mg',
    ['質量 m [kg]', '重力加速度 g [m/s²]'],
    [5, 9.8],
    'N',
  ),
  PhysicsFormula(
    'momentum',
    '力学',
    '運動量',
    'p = mv',
    ['質量 m [kg]', '速度 v [m/s]'],
    [2, 3],
    'kg·m/s',
  ),
  PhysicsFormula(
    'kinetic',
    '力学',
    '運動エネルギー',
    'K = ½mv²',
    ['質量 m [kg]', '速度 v [m/s]'],
    [2, 3],
    'J',
  ),
  PhysicsFormula(
    'potential',
    '力学',
    '位置エネルギー',
    'U = mgh',
    ['質量 m [kg]', '高さ h [m]', '重力加速度 g [m/s²]'],
    [2, 5, 9.8],
    'J',
  ),
  PhysicsFormula(
    'work',
    '力学',
    '仕事',
    'W = Fs cosθ',
    ['力 F [N]', '距離 s [m]', '角度 θ [°]'],
    [10, 2, 0],
    'J',
  ),
  PhysicsFormula(
    'power',
    '力学',
    '仕事率',
    'P = W / t',
    ['仕事 W [J]', '時間 t [s]'],
    [100, 5],
    'W',
  ),
  PhysicsFormula(
    'pressure',
    '力学',
    '圧力',
    'p = F / S',
    ['力 F [N]', '面積 S [m²]'],
    [100, 0.5],
    'Pa',
  ),
  PhysicsFormula(
    'density',
    '力学',
    '密度',
    'ρ = m / V',
    ['質量 m [kg]', '体積 V [m³]'],
    [2, 0.001],
    'kg/m³',
  ),
  PhysicsFormula(
    'buoyancy',
    '力学',
    '浮力',
    'F = ρVg',
    ['液体の密度 ρ [kg/m³]', '押しのけた体積 V [m³]', '重力加速度 g [m/s²]'],
    [1000, 0.001, 9.8],
    'N',
  ),
  PhysicsFormula(
    'pendulum',
    '力学',
    '単振り子の周期',
    'T = 2π√(l/g)',
    ['長さ l [m]', '重力加速度 g [m/s²]'],
    [1, 9.8],
    's',
  ),
  PhysicsFormula(
    'spring',
    '力学',
    'ばねの力（フックの法則）',
    'F = kx',
    ['ばね定数 k [N/m]', '伸び x [m]'],
    [100, 0.05],
    'N',
  ),
  PhysicsFormula(
    'elastic',
    '力学',
    '弾性エネルギー',
    'U = ½kx²',
    ['ばね定数 k [N/m]', '伸び x [m]'],
    [100, 0.1],
    'J',
  ),
  PhysicsFormula(
    'ohm',
    '電気',
    'オームの法則（電圧）',
    'V = RI',
    ['抵抗 R [Ω]', '電流 I [A]'],
    [10, 0.5],
    'V',
  ),
  PhysicsFormula(
    'elec-power',
    '電気',
    '電力',
    'P = VI',
    ['電圧 V [V]', '電流 I [A]'],
    [100, 2],
    'W',
  ),
  PhysicsFormula(
    'joule',
    '電気',
    'ジュール熱',
    'Q = I²Rt',
    ['電流 I [A]', '抵抗 R [Ω]', '時間 t [s]'],
    [2, 10, 60],
    'J',
  ),
  PhysicsFormula(
    'charge',
    '電気',
    '電気量',
    'Q = It',
    ['電流 I [A]', '時間 t [s]'],
    [0.5, 60],
    'C',
  ),
  PhysicsFormula(
    'coulomb',
    '電気',
    'クーロンの法則',
    'F = kq₁q₂/r²',
    ['電荷 q₁ [C]', '電荷 q₂ [C]', '距離 r [m]'],
    [1e-6, 1e-6, 0.1],
    'N',
  ),
  PhysicsFormula(
    'capacitor',
    '電気',
    'コンデンサーの電気量',
    'Q = CV',
    ['電気容量 C [F]', '電圧 V [V]'],
    [1e-5, 10],
    'C',
  ),
  PhysicsFormula(
    'capacitor-e',
    '電気',
    'コンデンサーのエネルギー',
    'U = ½CV²',
    ['電気容量 C [F]', '電圧 V [V]'],
    [1e-5, 10],
    'J',
  ),
  PhysicsFormula(
    'wave-speed',
    '波動',
    '波の速さ',
    'v = fλ',
    ['振動数 f [Hz]', '波長 λ [m]'],
    [440, 0.78],
    'm/s',
  ),
  PhysicsFormula('period', '波動', '周期', 'T = 1 / f', ['振動数 f [Hz]'], [50], 's'),
  PhysicsFormula(
    'refraction',
    '波動',
    '屈折率',
    'n = c / v',
    ['真空中の光速 c [m/s]', '媒質中の光速 v [m/s]'],
    [3.0e8, 2.0e8],
    '',
  ),
  PhysicsFormula(
    'lens',
    '波動',
    'レンズの公式（像距離）',
    '1/a + 1/b = 1/f',
    ['物体距離 a [m]', '焦点距離 f [m]'],
    [0.3, 0.1],
    'm',
  ),
  PhysicsFormula(
    'doppler',
    '波動',
    'ドップラー効果（観測者接近）',
    "f' = f(V+vₒ)/(V−vₛ)",
    ['音源の振動数 f [Hz]', '音速 V [m/s]', '観測者の速さ vₒ [m/s]', '音源の速さ vₛ [m/s]'],
    [440, 340, 0, 20],
    'Hz',
  ),
];

PhysicsFormula physicsFormulaById(String id) => physicsFormulas.firstWhere(
  (f) => f.id == id,
  orElse: () => physicsFormulas.first,
);

/// Computes a physics formula, returning the value and 途中式.
({double value, String steps}) computePhysicsFormula(
  String id,
  List<double> v,
) {
  double g(int i) => i < v.length ? v[i] : 0;
  final f = physicsFormulaById(id);
  final value = switch (id) {
    'v-at' => g(0) + g(1) * g(2),
    'x-at' => g(0) * g(2) + 0.5 * g(1) * g(2) * g(2),
    'f-ma' || 'weight' || 'momentum' || 'spring' => g(0) * g(1),
    'kinetic' || 'elastic' => 0.5 * g(0) * g(1) * g(1),
    'potential' => g(0) * g(2) * g(1),
    'work' => g(0) * g(1) * math.cos(g(2) * math.pi / 180),
    'power' || 'pressure' || 'density' || 'refraction' => g(0) / g(1),
    'period' => 1 / g(0),
    'buoyancy' => g(0) * g(1) * g(2),
    'pendulum' => 2 * math.pi * math.sqrt(g(0) / g(1)),
    'ohm' ||
    'elec-power' ||
    'charge' ||
    'capacitor' ||
    'wave-speed' => g(0) * g(1),
    'joule' => g(0) * g(0) * g(1) * g(2),
    'coulomb' => 8.988e9 * g(0) * g(1) / (g(2) * g(2)),
    'capacitor-e' => 0.5 * g(0) * g(1) * g(1),
    'lens' => 1 / (1 / g(1) - 1 / g(0)),
    'doppler' => g(0) * (g(1) + g(2)) / (g(1) - g(3)),
    _ => double.nan,
  };
  final subs = [
    for (var i = 0; i < f.inputs.length; i++)
      '${f.inputs[i].split(' ').skip(1).join(' ')} = ${fmtNum(g(i))}',
  ].join('、');
  return (
    value: value,
    steps: '${f.formula}\n$subs\n= ${fmtNum(value)} ${f.unit}'.trim(),
  );
}

/// Unit factors to the SI base unit, by category.
const Map<String, Map<String, double>> unitCategories = {
  '長さ': {
    'mm': 0.001,
    'cm': 0.01,
    'm': 1,
    'km': 1000,
    'インチ': 0.0254,
    'フィート': 0.3048,
    'マイル': 1609.344,
  },
  '質量': {'mg': 1e-6, 'g': 0.001, 'kg': 1, 't': 1000, 'ポンド': 0.45359237},
  '時間': {'ms': 0.001, '秒': 1, '分': 60, '時間': 3600, '日': 86400},
  '速さ': {'m/s': 1, 'km/h': 1 / 3.6, 'mph': 0.44704, 'ノット': 0.514444},
  'エネルギー': {'J': 1, 'kJ': 1000, 'cal': 4.184, 'kcal': 4184, 'kWh': 3.6e6},
  '圧力': {'Pa': 1, 'hPa': 100, 'kPa': 1000, 'atm': 101325, 'mmHg': 133.322},
  '面積': {'cm²': 1e-4, 'm²': 1, 'a': 100, 'ha': 1e4, 'km²': 1e6, '坪': 3.30579},
  '体積': {'mL': 1e-6, 'cm³': 1e-6, 'L': 0.001, 'm³': 1},
};

double convertUnit(double value, String category, String from, String to) {
  final table = unitCategories[category];
  if (table == null || !table.containsKey(from) || !table.containsKey(to)) {
    throw FormatException('単位が見つかりません: $category $from→$to');
  }
  return value * table[from]! / table[to]!;
}

double convertTemperature(double value, String from, String to) {
  final celsius = switch (from) {
    '℃' => value,
    '℉' => (value - 32) * 5 / 9,
    'K' => value - 273.15,
    _ => throw FormatException('温度の単位が不正です: $from'),
  };
  return switch (to) {
    '℃' => celsius,
    '℉' => celsius * 9 / 5 + 32,
    'K' => celsius + 273.15,
    _ => throw FormatException('温度の単位が不正です: $to'),
  };
}

const List<(String, String, String, String)> physicalConstants = [
  ('真空中の光速', 'c', '2.998×10⁸', 'm/s'),
  ('重力加速度（標準）', 'g', '9.807', 'm/s²'),
  ('万有引力定数', 'G', '6.674×10⁻¹¹', 'N·m²/kg²'),
  ('プランク定数', 'h', '6.626×10⁻³⁴', 'J·s'),
  ('電気素量', 'e', '1.602×10⁻¹⁹', 'C'),
  ('電子の質量', 'mₑ', '9.109×10⁻³¹', 'kg'),
  ('陽子の質量', 'mₚ', '1.673×10⁻²⁷', 'kg'),
  ('アボガドロ定数', 'Nₐ', '6.022×10²³', '/mol'),
  ('気体定数', 'R', '8.314', 'J/(mol·K)'),
  ('ボルツマン定数', 'k', '1.381×10⁻²³', 'J/K'),
  ('クーロン定数', 'k', '8.988×10⁹', 'N·m²/C²'),
  ('音速（15℃の空気）', 'V', '340', 'm/s'),
  ('標準大気圧', 'atm', '1.013×10⁵', 'Pa'),
  ('水の密度（4℃）', 'ρ', '1.000×10³', 'kg/m³'),
  ('地球の半径', 'R', '6.371×10⁶', 'm'),
  ('地球の質量', 'M', '5.972×10²⁴', 'kg'),
  ('太陽の質量', 'M☉', '1.989×10³⁰', 'kg'),
  ('天文単位', 'au', '1.496×10¹¹', 'm'),
];

double seriesResistance(List<double> resistors) =>
    resistors.fold(0.0, (a, b) => a + b);

double parallelResistance(List<double> resistors) {
  if (resistors.isEmpty) return 0;
  if (resistors.any((r) => r == 0)) return 0;
  final inv = resistors.fold(0.0, (a, r) => a + 1 / r);
  return inv == 0 ? 0 : 1 / inv;
}

/// Displacement of a sinusoidal wave at position [x].
double waveDisplacement(
  double x, {
  required double amplitude,
  required double wavelength,
  double phaseDeg = 0,
}) =>
    amplitude *
    math.sin(2 * math.pi * x / wavelength + phaseDeg * math.pi / 180);

// ---------------------------------------------------------------------------
// Biology / earth science logic
// ---------------------------------------------------------------------------

class PunnettResult {
  const PunnettResult({
    required this.gametes1,
    required this.gametes2,
    required this.grid,
    required this.genotypeCounts,
    required this.phenotypeCounts,
  });
  final List<String> gametes1;
  final List<String> gametes2;

  /// grid[row][col] genotype strings.
  final List<List<String>> grid;
  final Map<String, int> genotypeCounts;
  final Map<String, int> phenotypeCounts;

  String _ratio(Map<String, int> counts) {
    if (counts.isEmpty) return '';
    final g = counts.values.reduce((a, b) => a.gcd(b));
    return counts.entries.map((e) => '${e.key} ${e.value ~/ g}').join(' : ');
  }

  String get genotypeRatio => _ratio(genotypeCounts);
  String get phenotypeRatio => _ratio(phenotypeCounts);
}

List<List<String>> _allelePairs(String genotype) {
  final g = genotype.trim();
  if (g.length != 2 && g.length != 4) {
    throw const FormatException('遺伝子型は Aa や AaBb の形で入力してください');
  }
  final pairs = <List<String>>[];
  for (var i = 0; i < g.length; i += 2) {
    final a = g[i], b = g[i + 1];
    if (a.toLowerCase() != b.toLowerCase() ||
        !RegExp(r'[A-Za-z]').hasMatch(a)) {
      throw FormatException('「$a$b」は同じ遺伝子の対立遺伝子ではありません');
    }
    pairs.add([a, b]);
  }
  return pairs;
}

List<String> _gametes(String genotype) {
  var result = [''];
  for (final pair in _allelePairs(genotype)) {
    result = [
      for (final prefix in result)
        for (final allele in pair) '$prefix$allele',
    ];
  }
  return result;
}

String _normalizeGenotype(String a, String b) {
  final buf = StringBuffer();
  for (var i = 0; i < a.length; i++) {
    final pair = [a[i], b[i]]
      ..sort((x, y) {
        final xDom = x == x.toUpperCase(), yDom = y == y.toUpperCase();
        if (xDom != yDom) return xDom ? -1 : 1;
        return x.compareTo(y);
      });
    buf.writeAll(pair);
  }
  return buf.toString();
}

/// Punnett square for one or two genes (e.g. Aa × Aa, AaBb × AaBb).
PunnettResult punnettSquare(String parent1, String parent2) {
  if (parent1.trim().length != parent2.trim().length) {
    throw const FormatException('両親の遺伝子型の長さをそろえてください');
  }
  final g1 = _gametes(parent1);
  final g2 = _gametes(parent2);
  final grid = <List<String>>[];
  final genotypeCounts = <String, int>{};
  final phenotypeCounts = <String, int>{};
  for (final a in g1) {
    final row = <String>[];
    for (final b in g2) {
      final child = _normalizeGenotype(a, b);
      row.add(child);
      genotypeCounts[child] = (genotypeCounts[child] ?? 0) + 1;
      final phenotype = [
        for (var i = 0; i < child.length; i += 2)
          (child[i] == child[i].toUpperCase() ||
                  child[i + 1] == child[i + 1].toUpperCase())
              ? '${child[i].toUpperCase()}_'
              : '${child[i]}${child[i + 1]}',
      ].join();
      phenotypeCounts[phenotype] = (phenotypeCounts[phenotype] ?? 0) + 1;
    }
    grid.add(row);
  }
  return PunnettResult(
    gametes1: g1,
    gametes2: g2,
    grid: grid,
    genotypeCounts: genotypeCounts,
    phenotypeCounts: phenotypeCounts,
  );
}

const double synodicMonthDays = 29.53058867;

/// Moon age (days since new moon) for [date], 0..29.53.
double moonAge(DateTime date) {
  final reference = DateTime.utc(2000, 1, 6, 18, 14);
  final days =
      date.toUtc().difference(reference).inMicroseconds /
      Duration.microsecondsPerDay;
  final age = days % synodicMonthDays;
  return age < 0 ? age + synodicMonthDays : age;
}

double moonIllumination(double age) =>
    (1 - math.cos(2 * math.pi * age / synodicMonthDays)) / 2;

String moonPhaseName(double age) {
  final a = age % synodicMonthDays;
  if (a < 1.5 || a > synodicMonthDays - 1.5) return '新月';
  if (a < 6) return '三日月〜上弦前';
  if (a < 9) return '上弦の月';
  if (a < 13) return '満月前（十三夜など）';
  if (a < 16.5) return '満月';
  if (a < 20.5) return '満月後〜下弦前';
  if (a < 23.5) return '下弦の月';
  return '下弦後〜新月前';
}

class Planet {
  const Planet(
    this.name,
    this.radiusKm,
    this.distanceAu,
    this.periodDays,
    this.colorValue,
    this.note,
  );
  final String name;
  final double radiusKm;
  final double distanceAu;
  final double periodDays;
  final int colorValue;
  final String note;
}

const List<Planet> planets = [
  Planet('水星', 2440, 0.39, 88, 0xFFB0A090, '太陽に最も近く、昼夜の温度差が大きい'),
  Planet('金星', 6052, 0.72, 225, 0xFFE8C87A, '厚い二酸化炭素の大気で表面は約460℃'),
  Planet('地球', 6371, 1.00, 365.25, 0xFF4C9BE8, '液体の水と生命が存在する'),
  Planet('火星', 3390, 1.52, 687, 0xFFD96C3D, '酸化鉄で赤く見える。オリンポス山がある'),
  Planet('木星', 69911, 5.20, 4333, 0xFFD9B48A, '太陽系最大。大赤斑は巨大な渦'),
  Planet('土星', 58232, 9.58, 10759, 0xFFE3D29B, '氷の粒からなる大きな環を持つ'),
  Planet('天王星', 25362, 19.2, 30687, 0xFF8FD8D8, '自転軸が大きく傾いている'),
  Planet('海王星', 24622, 30.1, 60190, 0xFF4C6FE8, '太陽系で最も速い風が吹く'),
];

const List<(String, String, String)> weatherSymbols = [
  ('☀', '快晴', '雲量1割以下'),
  ('🌤', '晴れ', '雲量2〜8割'),
  ('☁', 'くもり', '雲量9割以上'),
  ('🌧', '雨', '雨が降っている'),
  ('⛈', '雷雨', '雷を伴う雨'),
  ('❄', '雪', '雪が降っている'),
  ('🌨', 'みぞれ', '雨と雪が混ざる'),
  ('🌫', '霧', '見通し1km未満'),
  ('◎', '台風', '熱帯低気圧が発達したもの'),
  ('◉', '低気圧', '周囲より気圧が低い中心'),
  ('○', '高気圧', '周囲より気圧が高い中心'),
  ('〰', '温暖前線', '赤い半円が進行方向（暖気が寒気に乗り上げる）'),
  ('▲', '寒冷前線', '青い三角が進行方向（寒気が暖気を押し上げる）'),
  ('●▲', '停滞前線', '半円と三角が交互（梅雨前線など）'),
  ('↗', '風向・風力', '矢羽根の向きが風の吹いてくる方向、羽根の数で風力'),
  ('≋', '等圧線', '気圧の等しい点を結んだ線。間隔が狭いほど風が強い'),
];

// ---------------------------------------------------------------------------
// Social studies data
// ---------------------------------------------------------------------------

class Prefecture {
  const Prefecture(this.name, this.col, this.row, this.region);
  final String name;

  /// Tile-map grid position (simplified layout, not to scale).
  final int col;
  final int row;
  final String region;
}

const List<Prefecture> prefectures = [
  Prefecture('北海道', 13, 0, '北海道'),
  Prefecture('青森', 12, 1, '東北'),
  Prefecture('岩手', 12, 2, '東北'),
  Prefecture('宮城', 12, 3, '東北'),
  Prefecture('秋田', 11, 2, '東北'),
  Prefecture('山形', 11, 3, '東北'),
  Prefecture('福島', 12, 4, '東北'),
  Prefecture('茨城', 12, 5, '関東'),
  Prefecture('栃木', 11, 5, '関東'),
  Prefecture('群馬', 10, 5, '関東'),
  Prefecture('埼玉', 10, 6, '関東'),
  Prefecture('千葉', 11, 7, '関東'),
  Prefecture('東京', 10, 7, '関東'),
  Prefecture('神奈川', 10, 8, '関東'),
  Prefecture('新潟', 10, 4, '中部'),
  Prefecture('富山', 8, 5, '中部'),
  Prefecture('石川', 7, 5, '中部'),
  Prefecture('福井', 7, 6, '中部'),
  Prefecture('山梨', 9, 6, '中部'),
  Prefecture('長野', 9, 5, '中部'),
  Prefecture('岐阜', 8, 6, '中部'),
  Prefecture('静岡', 9, 7, '中部'),
  Prefecture('愛知', 8, 7, '中部'),
  Prefecture('三重', 7, 8, '近畿'),
  Prefecture('滋賀', 6, 6, '近畿'),
  Prefecture('京都', 5, 6, '近畿'),
  Prefecture('大阪', 5, 7, '近畿'),
  Prefecture('兵庫', 4, 6, '近畿'),
  Prefecture('奈良', 6, 7, '近畿'),
  Prefecture('和歌山', 5, 8, '近畿'),
  Prefecture('鳥取', 3, 6, '中国'),
  Prefecture('島根', 2, 6, '中国'),
  Prefecture('岡山', 3, 7, '中国'),
  Prefecture('広島', 2, 7, '中国'),
  Prefecture('山口', 1, 7, '中国'),
  Prefecture('徳島', 4, 9, '四国'),
  Prefecture('香川', 4, 8, '四国'),
  Prefecture('愛媛', 3, 8, '四国'),
  Prefecture('高知', 3, 9, '四国'),
  Prefecture('福岡', 1, 8, '九州'),
  Prefecture('佐賀', 1, 9, '九州'),
  Prefecture('長崎', 0, 9, '九州'),
  Prefecture('熊本', 1, 10, '九州'),
  Prefecture('大分', 2, 9, '九州'),
  Prefecture('宮崎', 2, 10, '九州'),
  Prefecture('鹿児島', 1, 11, '九州'),
  Prefecture('沖縄', 0, 12, '九州'),
];

// ---------------------------------------------------------------------------
// Music logic
// ---------------------------------------------------------------------------

const List<String> _solfege = ['ド', 'レ', 'ミ', 'ファ', 'ソ', 'ラ', 'シ'];
const List<String> _noteLetters = ['C', 'D', 'E', 'F', 'G', 'A', 'B'];
const List<int> _semitones = [0, 2, 4, 5, 7, 9, 11];

/// Diatonic step where 0 = C4 (ド), 2 = E4 (bottom staff line).
String noteNameForStep(int step) {
  final idx = ((step % 7) + 7) % 7;
  final octave = 4 + (step - idx) ~/ 7;
  return '${_solfege[idx]}（${_noteLetters[idx]}$octave）';
}

double noteFrequencyForStep(int step) {
  final idx = ((step % 7) + 7) % 7;
  final octave = 4 + (step - idx) ~/ 7;
  final midi = 12 * (octave + 1) + _semitones[idx];
  return 440 * math.pow(2, (midi - 69) / 12).toDouble();
}

/// Generates a 16-bit mono WAV sine tone (with fade envelope) in memory.
Uint8List toneWavBytes(
  double frequency, {
  double seconds = 0.6,
  int sampleRate = 22050,
  double volume = 0.5,
}) {
  final count = (seconds * sampleRate).round();
  final data = ByteData(44 + count * 2);
  void writeAscii(int offset, String s) {
    for (var i = 0; i < s.length; i++) {
      data.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  writeAscii(0, 'RIFF');
  data.setUint32(4, 36 + count * 2, Endian.little);
  writeAscii(8, 'WAVE');
  writeAscii(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little); // PCM
  data.setUint16(22, 1, Endian.little); // mono
  data.setUint32(24, sampleRate, Endian.little);
  data.setUint32(28, sampleRate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  writeAscii(36, 'data');
  data.setUint32(40, count * 2, Endian.little);
  for (var i = 0; i < count; i++) {
    final t = i / sampleRate;
    final envelope = math.min(
      1.0,
      math.min(i, count - i) / (0.02 * sampleRate),
    );
    final sample =
        (math.sin(2 * math.pi * frequency * t) * volume * envelope * 32767)
            .round()
            .clamp(-32768, 32767);
    data.setInt16(44 + i * 2, sample, Endian.little);
  }
  return data.buffer.asUint8List();
}

double bpmIntervalMs(double bpm) => 60000 / bpm;

const List<String> sharpNoteNames = [
  'C',
  'C♯',
  'D',
  'D♯',
  'E',
  'F',
  'F♯',
  'G',
  'G♯',
  'A',
  'A♯',
  'B',
];

const Map<String, List<int>> chordTypes = {
  'メジャー': [0, 4, 7],
  'マイナー': [0, 3, 7],
  '7': [0, 4, 7, 10],
  'maj7': [0, 4, 7, 11],
  'm7': [0, 3, 7, 10],
  'sus4': [0, 5, 7],
  'dim': [0, 3, 6],
  'aug': [0, 4, 8],
  'add9': [0, 4, 7, 14],
};

List<String> chordNotes(String root, String type) {
  final rootIndex = sharpNoteNames.indexOf(root);
  final intervals = chordTypes[type];
  if (rootIndex < 0 || intervals == null) {
    throw FormatException('コードが見つかりません: $root $type');
  }
  return [for (final i in intervals) sharpNoteNames[(rootIndex + i) % 12]];
}

/// Guitar open-chord fingerings, 6th string → 1st string (-1 = mute).
const Map<String, List<int>> guitarChords = {
  'C': [-1, 3, 2, 0, 1, 0],
  'G': [3, 2, 0, 0, 0, 3],
  'D': [-1, -1, 0, 2, 3, 2],
  'A': [-1, 0, 2, 2, 2, 0],
  'E': [0, 2, 2, 1, 0, 0],
  'Am': [-1, 0, 2, 2, 1, 0],
  'Em': [0, 2, 2, 0, 0, 0],
  'Dm': [-1, -1, 0, 2, 3, 1],
  'F': [1, 3, 3, 2, 1, 1],
  'Bm': [-1, 2, 4, 4, 3, 2],
  'G7': [3, 2, 0, 0, 0, 1],
  'Cadd9': [-1, 3, 2, 0, 3, 3],
};

// ---------------------------------------------------------------------------
// Japanese: ruby parsing and classical vocabulary
// ---------------------------------------------------------------------------

/// Parses `漢字[かんじ]` ruby notation. The base is the trailing run of
/// kanji before the bracket; other text stays plain.
List<({String base, String? ruby})> parseRuby(String text) {
  final result = <({String base, String? ruby})>[];
  var i = 0;
  var plain = StringBuffer();
  void flushPlain() {
    if (plain.isNotEmpty) {
      result.add((base: plain.toString(), ruby: null));
      plain = StringBuffer();
    }
  }

  bool isKanji(String ch) {
    final c = ch.codeUnitAt(0);
    return (c >= 0x4E00 && c <= 0x9FFF) || c == 0x3005; // 々
  }

  while (i < text.length) {
    if (text[i] == '[') {
      final close = text.indexOf(']', i);
      if (close > i + 1) {
        final plainText = plain.toString();
        var start = plainText.length;
        while (start > 0 && isKanji(plainText[start - 1])) {
          start--;
        }
        if (start < plainText.length) {
          final before = plainText.substring(0, start);
          if (before.isNotEmpty) result.add((base: before, ruby: null));
          result.add((
            base: plainText.substring(start),
            ruby: text.substring(i + 1, close),
          ));
          plain = StringBuffer();
          i = close + 1;
          continue;
        }
      }
    }
    plain.write(text[i]);
    i++;
  }
  flushPlain();
  return result;
}

class KobunWord {
  const KobunWord(this.word, this.meaning, this.example);
  final String word;
  final String meaning;
  final String example;
}

const List<KobunWord> kobunVocabulary = [
  KobunWord('あはれ', 'しみじみとした趣・感動', 'もののあはれ'),
  KobunWord('をかし', '趣がある・おもしろい', 'いとをかし'),
  KobunWord('いと', 'とても・たいへん', 'いとをかし'),
  KobunWord('いみじ', 'たいへん・すばらしい／ひどい', 'いみじう泣く'),
  KobunWord('やむごとなし', '高貴である・格別である', 'やむごとなき人'),
  KobunWord('あてなり', '上品である・貴い', 'あてなる人'),
  KobunWord('つきづきし', '似つかわしい・ふさわしい', 'つきづきしき姿'),
  KobunWord('らうたし', 'かわいらしい・いとしい', 'らうたげなる子'),
  KobunWord('うつくし', 'かわいらしい', 'うつくしきもの'),
  KobunWord('かなし', 'いとしい・かわいい（古義）', 'かなしき子'),
  KobunWord('おぼつかなし', '不安だ・気がかりだ', 'おぼつかなき心地'),
  KobunWord('こころもとなし', '待ち遠しい・不安だ', 'こころもとなく待つ'),
  KobunWord('あさまし', '驚きあきれる・情けない', 'あさましきこと'),
  KobunWord('めざまし', '目を見張るほどすばらしい／不快だ', 'めざましき才'),
  KobunWord('ゆゆし', '不吉だ・忌まわしい／すばらしい', 'ゆゆしきこと'),
  KobunWord('かたじけなし', '恐れ多い・ありがたい', 'かたじけなき仰せ'),
  KobunWord('ありがたし', 'めったにない・貴重だ', 'ありがたきもの'),
  KobunWord('おどろく', '目を覚ます・はっと気づく', '夢よりおどろく'),
  KobunWord('おぼゆ', '思われる・思い出される', 'おぼゆること'),
  KobunWord('おもほゆ', '思われる（おぼゆの古形）', 'おもほゆる人'),
  KobunWord('きこゆ', '聞こえる・申し上げる', 'きこゆるままに'),
  KobunWord('まうす', '申し上げる（謙譲）', 'まうしけるは'),
  KobunWord('たまふ', 'お与えになる／〜なさる（尊敬）', 'のたまふ'),
  KobunWord('のたまふ', 'おっしゃる（尊敬）', 'とのたまひけり'),
  KobunWord('おはす', 'いらっしゃる（尊敬）', 'おはしける'),
  KobunWord('います', 'いらっしゃる（尊敬）', 'います神'),
  KobunWord('まかる', '退出する・参上する（謙譲）', 'まかり出づ'),
  KobunWord('まゐる', '参上する・差し上げる（謙譲）', 'まゐりたり'),
  KobunWord('つかうまつる', 'お仕えする・差し上げる（謙譲）', 'つかうまつる人'),
  KobunWord('あそばす', 'なさる・お楽しみになる（尊敬）', '御覧あそばす'),
  KobunWord('けり', '〜た（過去・詠嘆の助動詞）', 'ありけり'),
  KobunWord('つ・ぬ', '〜てしまった（完了の助動詞）', '行きつ・咲きぬ'),
  KobunWord('たり・り', '〜ている・〜た（存続・完了）', '咲きたり'),
  KobunWord('む', '〜だろう・〜しよう（推量・意志）', '行かむ'),
  KobunWord('らむ', '〜ているだろう（現在推量）', '咲くらむ'),
  KobunWord('けむ', '〜たのだろう（過去推量）', '行きけむ'),
  KobunWord('べし', '〜はずだ・〜べきだ（推量・当然）', '行くべし'),
  KobunWord('まじ', '〜ないだろう・〜てはいけない（打消推量・禁止）', '行くまじ'),
  KobunWord('じ', '〜ないだろう（打消推量）', '知らじ'),
  KobunWord('ず', '〜ない（打消）', '知らず'),
  KobunWord('や・か', '〜か（疑問・反語）', '知るや・知るか'),
  KobunWord('こそ', '〜こそ（強調・係り結び已然形）', '花こそ咲け'),
  KobunWord('ぞ・なむ', '〜ぞ（強調・係り結び連体形）', '花ぞ咲く'),
  KobunWord('はべり', 'あります・おります（丁寧）', 'はべりける'),
  KobunWord('さぶらふ', 'お仕えする・おります（謙譲・丁寧）', 'さぶらふ人'),
  KobunWord('いかで', 'どうして・なんとかして', 'いかで知らむ'),
  KobunWord('なでふ', 'どうして・何という', 'なでふことぞ'),
  KobunWord('いかに', 'どのように・どれほど', 'いかにせむ'),
  KobunWord('かく', 'このように', 'かく言ひけり'),
  KobunWord('さ', 'そのように', 'さ言ふ'),
  KobunWord('しか', 'そのように・そう', 'しか言ひて'),
  KobunWord('つとめて', '早朝・翌朝', 'つとめて起く'),
  KobunWord('あした', '朝・翌日', 'あしたの露'),
  KobunWord('ゆふべ', '夕方', 'ゆふべの空'),
  KobunWord('よもすがら', '一晩中', 'よもすがら泣く'),
  KobunWord('ひねもす', '一日中', 'ひねもす遊ぶ'),
  KobunWord('やがて', 'そのまま・すぐに', 'やがて帰る'),
  KobunWord('すなはち', 'すぐに・そのまま', 'すなはち行く'),
  KobunWord('げに', '本当に・なるほど', 'げにさなり'),
  KobunWord('まこと', '本当・真実', 'まことの心'),
  KobunWord('うたて', 'ますます・いっそう／不快に', 'うたて思ふ'),
  KobunWord('なかなか', 'かえって・中途半端に', 'なかなか思ふ'),
  KobunWord('さすがに', 'そうはいってもやはり', 'さすがに悲し'),
  KobunWord('よし', 'たとえ〜でも（譲歩）', 'よし行くとも'),
  KobunWord('たとひ', 'たとえ', 'たとひ死すとも'),
  KobunWord('あな', 'ああ（感動）', 'あなうれし'),
  KobunWord('やよ', 'おい・ねえ（呼びかけ）', 'やよ、聞け'),
  KobunWord('いざ', 'さあ（誘い）', 'いざ行かむ'),
  KobunWord('さらば', 'それならば・では', 'さらば帰らむ'),
  KobunWord('されど', 'しかし・そうではあるが', 'されど知らず'),
  KobunWord('しかるに', 'ところが・それなのに', 'しかるに来ず'),
  KobunWord('つひに', 'とうとう・最後に', 'つひに死す'),
  KobunWord('やうやう', 'だんだん・少しずつ', 'やうやう白くなりゆく'),
  KobunWord('しだいに', '次第に・だんだん', 'しだいに近づく'),
  KobunWord('かたみに', '互いに', 'かたみに思ふ'),
  KobunWord('たがひに', '互いに', 'たがひに見る'),
  KobunWord('おのづから', '自然に・ひとりでに', 'おのづから知る'),
  KobunWord('みづから', '自分で・自分自身', 'みづから行く'),
  KobunWord('おのおの', 'それぞれ', 'おのおの帰る'),
  KobunWord('もろもろ', 'いろいろ・さまざま', 'もろもろの人'),
  KobunWord('あまた', 'たくさん・大勢', 'あまたの人'),
  KobunWord('すこし', '少し・ちょっと', 'すこし歩く'),
  KobunWord('いささか', '少し・わずか', 'いささか思ふ'),
  KobunWord('ちと', '少し・ちょっと', 'ちと待て'),
];

// ---------------------------------------------------------------------------
// Diagrams logic: spreadsheet, truth table, supply/demand
// ---------------------------------------------------------------------------

/// (column, row) zero-based for a reference like `B3`, or null.
(int, int)? cellRefToIndex(String ref) {
  final m = RegExp(r'^([A-Za-z]+)([0-9]+)$').firstMatch(ref.trim());
  if (m == null) return null;
  var col = 0;
  for (final ch in m.group(1)!.toUpperCase().codeUnits) {
    col = col * 26 + (ch - 64);
  }
  final row = int.parse(m.group(2)!);
  if (col < 1 || row < 1) return null;
  return (col - 1, row - 1);
}

String cellName(int col, int row) {
  var c = col + 1;
  var letters = '';
  while (c > 0) {
    final rem = (c - 1) % 26;
    letters = String.fromCharCode(65 + rem) + letters;
    c = (c - 1) ~/ 26;
  }
  return '$letters${row + 1}';
}

/// Evaluates a sheet of raw cell strings. Cells starting with `=` are
/// formulas: arithmetic with cell references (`=A1+B2*3`, parentheses,
/// `^`) and `SUM/AVERAGE/MAX/MIN/COUNT` over ranges (`=SUM(A1:A3)`) or
/// comma-separated arguments. Returns display strings; errors are shown
/// as `#エラー` / `#循環` instead of throwing.
List<List<String>> evaluateSheet(List<List<String>> cells) {
  final rows = cells.length;
  final cols = rows == 0 ? 0 : cells.map((r) => r.length).reduce(math.max);
  final cache = <(int, int), double?>{};
  final visiting = <(int, int)>{};

  String rawAt(int col, int row) =>
      (row < rows && col < cells[row].length) ? cells[row][col].trim() : '';

  double? numericAt(int col, int row) {
    final key = (col, row);
    if (cache.containsKey(key)) return cache[key];
    if (!visiting.add(key)) throw const FormatException('#循環');
    try {
      final raw = rawAt(col, row);
      double? value;
      if (raw.isEmpty) {
        value = null;
      } else if (raw.startsWith('=')) {
        value = _SheetFormula(raw.substring(1), numericAt).evaluate();
      } else {
        value = parseNumText(raw);
      }
      cache[key] = value;
      return value;
    } finally {
      visiting.remove(key);
    }
  }

  return [
    for (var r = 0; r < rows; r++)
      [
        for (var c = 0; c < cols; c++)
          () {
            final raw = rawAt(c, r);
            if (!raw.startsWith('=')) return raw;
            try {
              final v = numericAt(c, r);
              return v == null ? '' : fmtNum(v);
            } on FormatException catch (e) {
              return e.message.startsWith('#') ? e.message : '#エラー';
            }
          }(),
      ],
  ];
}

class _SheetFormula {
  _SheetFormula(this.source, this.numericAt);
  final String source;
  final double? Function(int col, int row) numericAt;
  int _pos = 0;

  double evaluate() {
    final v = _expr();
    _skip();
    if (_pos != source.length) throw const FormatException('#エラー');
    return v;
  }

  void _skip() {
    while (_pos < source.length && source[_pos] == ' ') {
      _pos++;
    }
  }

  bool _eat(String s) {
    _skip();
    if (source.startsWith(s, _pos)) {
      _pos += s.length;
      return true;
    }
    return false;
  }

  double _expr() {
    var v = _term();
    while (true) {
      if (_eat('+')) {
        v += _term();
      } else if (_eat('-')) {
        v -= _term();
      } else {
        return v;
      }
    }
  }

  double _term() {
    var v = _factor();
    while (true) {
      if (_eat('*')) {
        v *= _factor();
      } else if (_eat('/')) {
        final d = _factor();
        if (d == 0) throw const FormatException('#ゼロ除算');
        v /= d;
      } else {
        return v;
      }
    }
  }

  double _factor() {
    var v = _atom();
    if (_eat('^')) {
      v = math.pow(v, _factor()).toDouble();
    }
    return v;
  }

  double _atom() {
    _skip();
    if (_eat('-')) return -_atom();
    if (_eat('+')) return _atom();
    if (_eat('(')) {
      final v = _expr();
      if (!_eat(')')) throw const FormatException('#エラー');
      return v;
    }
    final rest = source.substring(_pos);
    final fn = RegExp(
      r'^(SUM|AVERAGE|AVG|MAX|MIN|COUNT)\s*\(',
      caseSensitive: false,
    ).firstMatch(rest);
    if (fn != null) {
      _pos += fn.end;
      final values = <double>[];
      while (true) {
        _skip();
        final range = RegExp(r'^([A-Za-z]+[0-9]+)\s*:\s*([A-Za-z]+[0-9]+)')
            .firstMatch(source.substring(_pos));
        if (range != null) {
          _pos += range.end;
          final a = cellRefToIndex(range.group(1)!)!;
          final b = cellRefToIndex(range.group(2)!)!;
          for (var r = math.min(a.$2, b.$2); r <= math.max(a.$2, b.$2); r++) {
            for (var c = math.min(a.$1, b.$1); c <= math.max(a.$1, b.$1); c++) {
              final v = numericAt(c, r);
              if (v != null) values.add(v);
            }
          }
        } else {
          values.add(_expr());
        }
        if (_eat(',')) continue;
        if (_eat(')')) break;
        throw const FormatException('#エラー');
      }
      return switch (fn.group(1)!.toUpperCase()) {
        'SUM' => values.fold(0.0, (a, b) => a + b),
        'AVERAGE' || 'AVG' =>
          values.isEmpty
              ? throw const FormatException('#エラー')
              : values.fold(0.0, (a, b) => a + b) / values.length,
        'MAX' =>
          values.isEmpty
              ? throw const FormatException('#エラー')
              : values.reduce(math.max),
        'MIN' =>
          values.isEmpty
              ? throw const FormatException('#エラー')
              : values.reduce(math.min),
        'COUNT' => values.length.toDouble(),
        _ => throw const FormatException('#エラー'),
      };
    }
    final ref = RegExp(r'^[A-Za-z]+[0-9]+').firstMatch(rest);
    if (ref != null) {
      _pos += ref.end;
      final idx = cellRefToIndex(ref.group(0)!)!;
      return numericAt(idx.$1, idx.$2) ?? 0;
    }
    final numMatch = RegExp(r'^[0-9]*\.?[0-9]+').firstMatch(rest);
    if (numMatch != null) {
      _pos += numMatch.end;
      return double.parse(numMatch.group(0)!);
    }
    throw const FormatException('#エラー');
  }
}

Map<String, dynamic> sheetObjectData(List<List<String>> cells) => {
  'title': '表計算',
  'cells': cells,
};

List<List<String>> parseSheetCells(Map<String, dynamic> data) => [
  if (data['cells'] is List)
    for (final row in data['cells'] as List)
      if (row is List) [for (final e in row) '$e'],
];

class TruthTableResult {
  const TruthTableResult(this.variables, this.rows, this.results);
  final List<String> variables;

  /// rows[i] = variable values for assignment i.
  final List<List<bool>> rows;
  final List<bool> results;
}

/// Evaluates a boolean expression over single-letter variables.
/// Operators: `!`/`~`/`¬` NOT, `&`/`∧` AND, `|`/`∨` OR, `^` XOR,
/// `->`/`→` implication, `<->`/`↔` equivalence, parentheses.
TruthTableResult evaluateTruthTable(String expression) {
  final parser = _BoolParser(expression);
  final ast = parser.parse();
  final variables = parser.variables.toList()..sort();
  if (variables.isEmpty) {
    throw const FormatException('変数（A、Bなど）を含む論理式を入力してください');
  }
  if (variables.length > 6) {
    throw const FormatException('変数は6個までです');
  }
  final rows = <List<bool>>[];
  final results = <bool>[];
  for (var mask = 0; mask < (1 << variables.length); mask++) {
    final env = <String, bool>{};
    final row = <bool>[];
    for (var i = 0; i < variables.length; i++) {
      final value = (mask >> (variables.length - 1 - i)) & 1 == 1;
      env[variables[i]] = value;
      row.add(value);
    }
    rows.add(row);
    results.add(ast(env));
  }
  return TruthTableResult(variables, rows, results);
}

class _BoolParser {
  _BoolParser(String source)
    : source = source
          .replaceAll('∧', '&')
          .replaceAll('∨', '|')
          .replaceAll('¬', '!')
          .replaceAll('→', '->')
          .replaceAll('↔', '<->')
          .replaceAll(' ', '');
  final String source;
  final Set<String> variables = {};
  int _pos = 0;

  bool Function(Map<String, bool>) parse() {
    if (source.isEmpty) throw const FormatException('論理式を入力してください');
    final f = _equiv();
    if (_pos != source.length) {
      throw FormatException('論理式を解釈できません: ${source.substring(_pos)}');
    }
    return f;
  }

  bool _eat(String s) {
    if (source.startsWith(s, _pos)) {
      _pos += s.length;
      return true;
    }
    return false;
  }

  bool Function(Map<String, bool>) _equiv() {
    var left = _implies();
    while (_eat('<->')) {
      final l = left, r = _implies();
      left = (env) => l(env) == r(env);
    }
    return left;
  }

  bool Function(Map<String, bool>) _implies() {
    final left = _or();
    if (_eat('->')) {
      final right = _implies();
      return (env) => !left(env) || right(env);
    }
    return left;
  }

  bool Function(Map<String, bool>) _or() {
    var left = _xor();
    while (_eat('|')) {
      final l = left, r = _xor();
      left = (env) => l(env) || r(env);
    }
    return left;
  }

  bool Function(Map<String, bool>) _xor() {
    var left = _and();
    while (_eat('^')) {
      final l = left, r = _and();
      left = (env) => l(env) != r(env);
    }
    return left;
  }

  bool Function(Map<String, bool>) _and() {
    var left = _atom();
    while (_eat('&')) {
      final l = left, r = _atom();
      left = (env) => l(env) && r(env);
    }
    return left;
  }

  bool Function(Map<String, bool>) _atom() {
    if (_eat('!') || _eat('~')) {
      final inner = _atom();
      return (env) => !inner(env);
    }
    if (_eat('(')) {
      final inner = _equiv();
      if (!_eat(')')) throw const FormatException('括弧が閉じていません');
      return inner;
    }
    if (_pos < source.length && RegExp(r'[A-Za-z]').hasMatch(source[_pos])) {
      final name = source[_pos++].toUpperCase();
      variables.add(name);
      return (env) => env[name] ?? false;
    }
    if (_eat('1')) return (_) => true;
    if (_eat('0')) return (_) => false;
    throw FormatException(
      '論理式を解釈できません: ${_pos < source.length ? source.substring(_pos) : ''}',
    );
  }
}

/// Demand P = a − bQ, supply P = c + dQ equilibrium and surpluses.
({
  double price,
  double quantity,
  double consumerSurplus,
  double producerSurplus,
})
supplyDemandEquilibrium({
  required double demandIntercept,
  required double demandSlope,
  required double supplyIntercept,
  required double supplySlope,
}) {
  final denom = demandSlope + supplySlope;
  final quantity = denom == 0
      ? 0.0
      : (demandIntercept - supplyIntercept) / denom;
  final price = demandIntercept - demandSlope * quantity;
  return (
    price: price,
    quantity: quantity,
    consumerSurplus: 0.5 * (demandIntercept - price) * quantity,
    producerSurplus: 0.5 * (price - supplyIntercept) * quantity,
  );
}

// ---------------------------------------------------------------------------
// Shared UI helpers
// ---------------------------------------------------------------------------

class _ToolScaffold extends StatelessWidget {
  const _ToolScaffold({
    required this.title,
    required this.child,
    this.onInsert,
  });
  final String title;
  final Widget child;
  final VoidCallback? onInsert;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (onInsert != null)
            TextButton.icon(
              onPressed: onInsert,
              icon: const Icon(Icons.note_add_outlined),
              label: const Text('ノートに挿入'),
            ),
        ],
      ),
      body: child,
    );
  }
}

Widget _page(List<Widget> children) => ListView(
  padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
  children: children,
);

Widget _section(String title) => Padding(
  padding: const EdgeInsets.only(top: 18, bottom: 8),
  child: Text(
    title,
    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
  ),
);

Widget _resultCard(String text) => Card(
  child: Padding(
    padding: const EdgeInsets.all(14),
    child: SelectableText(text, style: const TextStyle(fontSize: 15)),
  ),
);

/// Drawing canvas card with pinch / pan / button zoom, so diagrams
/// stay readable in a small floating window too.
Widget _canvasCard(Widget child, {double height = 280}) => Card(
  clipBehavior: Clip.antiAlias,
  child: SizedBox(
    height: height,
    width: double.infinity,
    child: ZoomableCanvas(child: child),
  ),
);

class _NumField extends StatelessWidget {
  const _NumField(this.controller, this.label, {this.onChanged});
  final TextEditingController controller;
  final String label;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    final field = TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(
        decimal: true,
        signed: true,
      ),
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
      onChanged: (_) => onChanged?.call(),
    );
    return field;
  }
}

Widget _choiceRow<T>(
  List<(T, String)> options,
  T selected,
  ValueChanged<T> onSelect,
) => Wrap(
  spacing: 8,
  runSpacing: 8,
  children: [
    for (final (value, label) in options)
      ChoiceChip(
        label: Text(label),
        selected: value == selected,
        onSelected: (_) => onSelect(value),
      ),
  ],
);

void _snack(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

void _drawText(
  Canvas canvas,
  String text,
  Offset offset, {
  double fontSize = 12,
  Color color = Colors.black87,
  TextAlign align = TextAlign.left,
  FontWeight weight = FontWeight.normal,
}) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(fontSize: fontSize, color: color, fontWeight: weight),
    ),
    textDirection: TextDirection.ltr,
    textAlign: align,
  )..layout();
  final dx = switch (align) {
    TextAlign.center => offset.dx - painter.width / 2,
    TextAlign.right => offset.dx - painter.width,
    _ => offset.dx,
  };
  painter.paint(canvas, Offset(dx, offset.dy - painter.height / 2));
}

void _drawArrow(Canvas canvas, Offset from, Offset to, Color color, double w) {
  final paint = Paint()
    ..color = color
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round;
  canvas.drawLine(from, to, paint);
  final angle = math.atan2(to.dy - from.dy, to.dx - from.dx);
  const head = 11.0;
  for (final spread in [2.65, -2.65]) {
    canvas.drawLine(
      to,
      to + Offset(math.cos(angle + spread), math.sin(angle + spread)) * head,
      paint,
    );
  }
}

/// Generic node-link diagram painter (positions are 0..1 normalized).
class NodeDiagramPainter extends CustomPainter {
  NodeDiagramPainter({
    required this.labels,
    required this.positions,
    required this.edges,
    this.edgeLabels = const [],
    this.shapes = const [],
    this.textColor = Colors.black87,
  });
  final List<String> labels;
  final List<Offset> positions;

  /// (fromIndex, toIndex) pairs.
  final List<(int, int)> edges;
  final List<String> edgeLabels;

  /// 'rect' | 'diamond' | 'ellipse' per node (default rect).
  final List<String> shapes;
  final Color textColor;

  @override
  void paint(Canvas canvas, Size size) {
    Offset at(int i) =>
        Offset(positions[i].dx * size.width, positions[i].dy * size.height);
    for (var e = 0; e < edges.length; e++) {
      final (from, to) = edges[e];
      if (from < 0 || to < 0 || from >= labels.length || to >= labels.length) {
        continue;
      }
      final a = at(from), b = at(to);
      final dir = b - a;
      final len = dir.distance;
      if (len < 1) continue;
      final unit = dir / len;
      _drawArrow(
        canvas,
        a + unit * 26,
        b - unit * 30,
        const Color(0xFF607D8B),
        2,
      );
      if (e < edgeLabels.length && edgeLabels[e].isNotEmpty) {
        _drawText(
          canvas,
          edgeLabels[e],
          (a + b) / 2 + const Offset(0, -10),
          fontSize: 11,
          color: textColor,
          align: TextAlign.center,
        );
      }
    }
    for (var i = 0; i < labels.length; i++) {
      final center = at(i);
      final color = Color(subjectPalette[i % subjectPalette.length]);
      final rect = Rect.fromCenter(center: center, width: 104, height: 44);
      final shape = i < shapes.length ? shapes[i] : 'rect';
      final fill = Paint()..color = color.withValues(alpha: 0.16);
      final stroke = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      switch (shape) {
        case 'ellipse':
          canvas.drawOval(rect, fill);
          canvas.drawOval(rect, stroke);
        case 'diamond':
          final path = Path()
            ..moveTo(center.dx, rect.top)
            ..lineTo(rect.right, center.dy)
            ..lineTo(center.dx, rect.bottom)
            ..lineTo(rect.left, center.dy)
            ..close();
          canvas.drawPath(path, fill);
          canvas.drawPath(path, stroke);
        default:
          final rrect = RRect.fromRectAndRadius(
            rect,
            const Radius.circular(10),
          );
          canvas.drawRRect(rrect, fill);
          canvas.drawRRect(rrect, stroke);
      }
      _drawText(
        canvas,
        labels[i],
        center,
        fontSize: 13,
        color: textColor,
        align: TextAlign.center,
        weight: FontWeight.w700,
      );
    }
  }

  @override
  bool shouldRepaint(NodeDiagramPainter old) => true;
}

/// Circular layout positions for node diagrams.
List<Offset> circlePositions(int count, {double radius = 0.36}) {
  if (count == 0) return [];
  if (count == 1) return [const Offset(0.5, 0.5)];
  return [
    for (var i = 0; i < count; i++)
      Offset(
        0.5 + radius * math.cos(-math.pi / 2 + 2 * math.pi * i / count),
        0.5 + radius * 1.15 * math.sin(-math.pi / 2 + 2 * math.pi * i / count),
      ),
  ];
}

/// Grid layout positions for node diagrams.
List<Offset> gridPositions(int count) {
  if (count == 0) return [];
  final cols = math.max(1, math.sqrt(count).ceil());
  final rows = (count / cols).ceil();
  return [
    for (var i = 0; i < count; i++)
      Offset(
        (i % cols + 0.5) / cols,
        rows == 1 ? 0.5 : 0.16 + 0.68 * (i ~/ cols) / (rows - 1),
      ),
  ];
}

// ---------------------------------------------------------------------------
// Painters shared by tool screens and note objects
// ---------------------------------------------------------------------------

class ForcePainter extends CustomPainter {
  ForcePainter(this.forces, {this.textColor = Colors.black87});
  final List<ForceVector> forces;
  final Color textColor;

  @override
  void paint(Canvas canvas, Size size) {
    final origin = Offset(size.width / 2, size.height / 2);
    final axis = Paint()
      ..color = textColor.withValues(alpha: 0.35)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(8, origin.dy),
      Offset(size.width - 8, origin.dy),
      axis,
    );
    canvas.drawLine(
      Offset(origin.dx, 8),
      Offset(origin.dx, size.height - 8),
      axis,
    );
    _drawText(
      canvas,
      'x',
      Offset(size.width - 14, origin.dy - 12),
      color: textColor,
    );
    _drawText(canvas, 'y', Offset(origin.dx + 8, 12), color: textColor);
    final result = resultantForce(forces);
    final maxMag = [
      ...forces.map((f) => f.magnitude),
      result.magnitude,
      1.0,
    ].reduce(math.max);
    final scale = math.min(size.width, size.height) * 0.42 / maxMag;
    Offset tip(ForceVector f) => origin + Offset(f.fx * scale, -f.fy * scale);
    for (var i = 0; i < forces.length; i++) {
      final f = forces[i];
      final color = Color(subjectPalette[i % subjectPalette.length]);
      // Component dashed guides.
      final guide = Paint()
        ..color = color.withValues(alpha: 0.4)
        ..strokeWidth = 1;
      final t = tip(f);
      canvas.drawLine(Offset(t.dx, origin.dy), t, guide);
      canvas.drawLine(Offset(origin.dx, t.dy), t, guide);
      _drawArrow(canvas, origin, t, color, 3);
      _drawText(
        canvas,
        'F${i + 1} ${fmtNum(f.magnitude)}N',
        t + const Offset(6, -8),
        color: color,
        weight: FontWeight.w700,
      );
    }
    if (forces.length > 1 && result.magnitude > 1e-9) {
      _drawArrow(canvas, origin, tip(result), Colors.black87, 4);
      _drawText(
        canvas,
        '合力 ${fmtNum(result.magnitude)}N',
        tip(result) + const Offset(6, 10),
        weight: FontWeight.w800,
      );
    }
    canvas.drawCircle(origin, 4, Paint()..color = textColor);
  }

  @override
  bool shouldRepaint(ForcePainter old) => true;
}

class WavePainter extends CustomPainter {
  WavePainter({
    required this.amplitude1,
    required this.amplitude2,
    required this.wavelength,
    required this.phaseDeg,
    this.textColor = Colors.black87,
  });
  final double amplitude1;
  final double amplitude2;
  final double wavelength;
  final double phaseDeg;
  final Color textColor;

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height / 2;
    canvas.drawLine(
      Offset(0, midY),
      Offset(size.width, midY),
      Paint()
        ..color = textColor.withValues(alpha: 0.35)
        ..strokeWidth = 1,
    );
    final maxAmp = math.max(amplitude1 + amplitude2, 0.1);
    final yScale = (size.height / 2 - 14) / maxAmp;
    final xRange = wavelength * 3;
    void drawWave(double Function(double) fn, Color color, double width) {
      final path = Path();
      for (var px = 0.0; px <= size.width; px += 2) {
        final x = px / size.width * xRange;
        final y = midY - fn(x) * yScale;
        if (px == 0) {
          path.moveTo(px, y);
        } else {
          path.lineTo(px, y);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = width,
      );
    }

    double w1(double x) =>
        waveDisplacement(x, amplitude: amplitude1, wavelength: wavelength);
    double w2(double x) => waveDisplacement(
      x,
      amplitude: amplitude2,
      wavelength: wavelength,
      phaseDeg: phaseDeg,
    );
    drawWave(w1, const Color(0xFF1565C0).withValues(alpha: 0.55), 2);
    drawWave(w2, const Color(0xFFC62828).withValues(alpha: 0.55), 2);
    drawWave((x) => w1(x) + w2(x), Colors.black87, 3);
    _drawText(
      canvas,
      '波1',
      const Offset(10, 14),
      color: const Color(0xFF1565C0),
    );
    _drawText(
      canvas,
      '波2',
      const Offset(46, 14),
      color: const Color(0xFFC62828),
    );
    _drawText(
      canvas,
      '合成波',
      const Offset(82, 14),
      color: textColor,
      weight: FontWeight.w700,
    );
  }

  @override
  bool shouldRepaint(WavePainter old) => true;
}

class MoonPainter extends CustomPainter {
  MoonPainter(this.age);
  final double age;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 10;
    canvas.drawCircle(center, radius, Paint()..color = const Color(0xFF263238));
    // Lit region sampled row by row: outer edge + terminator ellipse.
    // k = 1 at new moon, 0 at quarters, -1 at full moon.
    final phase = (age % synodicMonthDays) / synodicMonthDays;
    final k = math.cos(2 * math.pi * phase);
    final waxing = phase < 0.5;
    final lit = Path();
    const steps = 48;
    for (var i = 0; i <= steps; i++) {
      final y = -radius + 2 * radius * i / steps;
      final w = math.sqrt(math.max(0, radius * radius - y * y));
      final x = waxing ? w : -w;
      final pt = center + Offset(x, y);
      if (i == 0) {
        lit.moveTo(pt.dx, pt.dy);
      } else {
        lit.lineTo(pt.dx, pt.dy);
      }
    }
    for (var i = steps; i >= 0; i--) {
      final y = -radius + 2 * radius * i / steps;
      final w = math.sqrt(math.max(0, radius * radius - y * y));
      final x = (waxing ? k : -k) * w;
      lit.lineTo(center.dx + x, center.dy + y);
    }
    lit.close();
    canvas.drawPath(lit, Paint()..color = const Color(0xFFFFF59D));
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = Colors.black38
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(MoonPainter old) => old.age != age;
}

class StaffPainter extends CustomPainter {
  StaffPainter(this.notes, {this.textColor = Colors.black87});
  final List<int> notes;
  final Color textColor;

  static const double lineGap = 16;

  /// y of the bottom line (E4, step 2) for a canvas height.
  static double bottomLineY(double height) => height / 2 + 2 * lineGap;

  static double yForStep(int step, double height) =>
      bottomLineY(height) - (step - 2) * lineGap / 2;

  static int stepForY(double y, double height) =>
      2 + ((bottomLineY(height) - y) / (lineGap / 2)).round();

  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = textColor.withValues(alpha: 0.7)
      ..strokeWidth = 1.2;
    for (var i = 0; i < 5; i++) {
      final y = bottomLineY(size.height) - i * lineGap;
      canvas.drawLine(Offset(16, y), Offset(size.width - 16, y), linePaint);
    }
    _drawText(
      canvas,
      '𝄞',
      Offset(34, size.height / 2),
      fontSize: 64,
      color: textColor,
      align: TextAlign.center,
    );
    final startX = 84.0;
    final slot = notes.isEmpty
        ? 44.0
        : math.min(52.0, (size.width - startX - 30) / notes.length);
    for (var i = 0; i < notes.length; i++) {
      final step = notes[i];
      final x = startX + slot * (i + 0.5);
      final y = yForStep(step, size.height);
      // Ledger lines.
      for (var s = 12; s <= step; s += 2) {
        final ly = yForStep(s, size.height);
        canvas.drawLine(Offset(x - 13, ly), Offset(x + 13, ly), linePaint);
      }
      for (var s = 0; s >= step; s -= 2) {
        final ly = yForStep(s, size.height);
        canvas.drawLine(Offset(x - 13, ly), Offset(x + 13, ly), linePaint);
      }
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, y), width: 19, height: 14),
        Paint()..color = textColor,
      );
      final stemUp = step < 6;
      canvas.drawLine(
        Offset(x + (stemUp ? 8.5 : -8.5), y),
        Offset(x + (stemUp ? 8.5 : -8.5), y + (stemUp ? -52 : 52)),
        Paint()
          ..color = textColor
          ..strokeWidth = 2,
      );
      _drawText(
        canvas,
        _solfege[((step % 7) + 7) % 7],
        Offset(x, size.height - 14),
        fontSize: 12,
        color: textColor,
        align: TextAlign.center,
      );
    }
  }

  @override
  bool shouldRepaint(StaffPainter old) => true;
}

class TileMapPainter extends CustomPainter {
  TileMapPainter(this.colors, {this.textColor = Colors.black87});
  final Map<String, int> colors;
  final Color textColor;

  static const int cols = 14;
  static const int rows = 13;

  static (int, int)? cellAt(Offset pos, Size size) {
    final cw = size.width / cols, ch = size.height / rows;
    final col = (pos.dx / cw).floor(), row = (pos.dy / ch).floor();
    if (col < 0 || col >= cols || row < 0 || row >= rows) return null;
    return (col, row);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final cw = size.width / cols, ch = size.height / rows;
    for (final p in prefectures) {
      final rect = Rect.fromLTWH(
        p.col * cw + 1,
        p.row * ch + 1,
        cw - 2,
        ch - 2,
      );
      final colorValue = colors[p.name];
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(4)),
        Paint()
          ..color = colorValue == null
              ? Colors.white
              : Color(colorValue).withValues(alpha: 0.75),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(4)),
        Paint()
          ..color = Colors.black38
          ..style = PaintingStyle.stroke,
      );
      _drawText(
        canvas,
        p.name.length > 3 ? p.name.substring(0, 3) : p.name,
        rect.center,
        fontSize: math.min(12, cw * 0.34),
        color: textColor,
        align: TextAlign.center,
      );
    }
  }

  @override
  bool shouldRepaint(TileMapPainter old) => true;
}

class PyramidPainter extends CustomPainter {
  PyramidPainter(this.rows, {this.textColor = Colors.black87});
  final List<({String label, double male, double female})> rows;
  final Color textColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (rows.isEmpty) return;
    final maxValue = rows
        .expand((r) => [r.male, r.female])
        .reduce(math.max)
        .clamp(1, double.infinity);
    final centerX = size.width / 2;
    final barArea = size.width / 2 - 56;
    final rowH = (size.height - 28) / rows.length;
    _drawText(
      canvas,
      '男性',
      Offset(centerX - barArea / 2, 12),
      color: const Color(0xFF1565C0),
      align: TextAlign.center,
      weight: FontWeight.w700,
    );
    _drawText(
      canvas,
      '女性',
      Offset(centerX + barArea / 2, 12),
      color: const Color(0xFFC62828),
      align: TextAlign.center,
      weight: FontWeight.w700,
    );
    for (var i = 0; i < rows.length; i++) {
      final r = rows[i];
      final y = 24 + i * rowH;
      final h = math.max(4.0, rowH - 4);
      final maleW = r.male / maxValue * barArea;
      final femaleW = r.female / maxValue * barArea;
      canvas.drawRect(
        Rect.fromLTWH(centerX - 34 - maleW, y, maleW, h),
        Paint()..color = const Color(0xFF1565C0).withValues(alpha: 0.8),
      );
      canvas.drawRect(
        Rect.fromLTWH(centerX + 34, y, femaleW, h),
        Paint()..color = const Color(0xFFC62828).withValues(alpha: 0.8),
      );
      _drawText(
        canvas,
        r.label,
        Offset(centerX, y + h / 2),
        fontSize: 11,
        color: textColor,
        align: TextAlign.center,
      );
      _drawText(
        canvas,
        fmtNum(r.male),
        Offset(centerX - 38 - maleW, y + h / 2),
        fontSize: 11,
        color: textColor,
        align: TextAlign.right,
      );
      _drawText(
        canvas,
        fmtNum(r.female),
        Offset(centerX + 38 + femaleW, y + h / 2),
        fontSize: 11,
        color: textColor,
      );
    }
  }

  @override
  bool shouldRepaint(PyramidPainter old) => true;
}

class SupplyDemandPainter extends CustomPainter {
  SupplyDemandPainter({
    required this.demandIntercept,
    required this.demandSlope,
    required this.supplyIntercept,
    required this.supplySlope,
    this.textColor = Colors.black87,
  });
  final double demandIntercept;
  final double demandSlope;
  final double supplyIntercept;
  final double supplySlope;
  final Color textColor;

  @override
  void paint(Canvas canvas, Size size) {
    final eq = supplyDemandEquilibrium(
      demandIntercept: demandIntercept,
      demandSlope: demandSlope,
      supplyIntercept: supplyIntercept,
      supplySlope: supplySlope,
    );
    final maxQ = math.max<double>(
      eq.quantity * 1.7,
      demandSlope == 0 ? 10.0 : demandIntercept / demandSlope * 0.9,
    );
    final maxP = math.max(demandIntercept, eq.price * 1.3) * 1.05;
    const left = 44.0, bottom = 30.0, top = 14.0, right = 14.0;
    Offset toPx(double q, double p) => Offset(
      left + q / maxQ * (size.width - left - right),
      size.height - bottom - p / maxP * (size.height - bottom - top),
    );
    final axis = Paint()
      ..color = textColor.withValues(alpha: 0.6)
      ..strokeWidth = 1.4;
    canvas.drawLine(toPx(0, 0), toPx(maxQ, 0), axis);
    canvas.drawLine(toPx(0, 0), toPx(0, maxP), axis);
    _drawText(
      canvas,
      '数量 Q',
      toPx(maxQ, 0) + const Offset(-6, 16),
      color: textColor,
      align: TextAlign.right,
    );
    _drawText(
      canvas,
      '価格 P',
      toPx(0, maxP) + const Offset(4, 0),
      color: textColor,
    );
    void curve(double Function(double) price, Color color, String label) {
      final path = Path();
      var started = false;
      for (var i = 0; i <= 60; i++) {
        final q = maxQ * i / 60;
        final p = price(q);
        if (p < 0 || p > maxP) continue;
        final pt = toPx(q, p);
        if (!started) {
          path.moveTo(pt.dx, pt.dy);
          started = true;
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6,
      );
      _drawText(
        canvas,
        label,
        toPx(maxQ * 0.86, price(maxQ * 0.86)) + const Offset(0, -12),
        color: color,
        weight: FontWeight.w700,
      );
    }

    curve(
      (q) => demandIntercept - demandSlope * q,
      const Color(0xFF1565C0),
      '需要',
    );
    curve(
      (q) => supplyIntercept + supplySlope * q,
      const Color(0xFFC62828),
      '供給',
    );
    if (eq.quantity > 0 && eq.price > 0) {
      final pt = toPx(eq.quantity, eq.price);
      final guide = Paint()
        ..color = textColor.withValues(alpha: 0.4)
        ..strokeWidth = 1;
      canvas.drawLine(pt, toPx(eq.quantity, 0), guide);
      canvas.drawLine(pt, toPx(0, eq.price), guide);
      canvas.drawCircle(pt, 5, Paint()..color = Colors.black87);
      _drawText(
        canvas,
        '均衡 P=${fmtNum(eq.price)} Q=${fmtNum(eq.quantity)}',
        pt + const Offset(10, -14),
        color: textColor,
        weight: FontWeight.w700,
      );
    }
  }

  @override
  bool shouldRepaint(SupplyDemandPainter old) => true;
}

const Map<String, String> circuitElementLabels = {
  'battery': '電池',
  'resistor': '抵抗',
  'bulb': '電球',
  'switch': 'スイッチ',
  'ammeter': '電流計',
  'voltmeter': '電圧計',
  'wire': '導線',
};

class CircuitPainter extends CustomPainter {
  CircuitPainter(this.elements, {this.textColor = Colors.black87});
  final List<({String type, double value})> elements;
  final Color textColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (elements.isEmpty) {
      _drawText(
        canvas,
        '素子を追加してください',
        size.center(Offset.zero),
        color: textColor,
        align: TextAlign.center,
      );
      return;
    }
    final cols = math.min(elements.length, 5);
    final rows = (elements.length / cols).ceil();
    final cellW = size.width / cols;
    final cellH = size.height / rows;
    final wire = Paint()
      ..color = textColor
      ..strokeWidth = 2;
    for (var i = 0; i < elements.length; i++) {
      final cx = (i % cols + 0.5) * cellW;
      final cy = (i ~/ cols + 0.5) * cellH;
      final e = elements[i];
      canvas.drawLine(Offset(cx - cellW / 2, cy), Offset(cx - 26, cy), wire);
      canvas.drawLine(Offset(cx + 26, cy), Offset(cx + cellW / 2, cy), wire);
      final stroke = Paint()
        ..color = textColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      switch (e.type) {
        case 'battery':
          canvas.drawLine(
            Offset(cx - 4, cy - 20),
            Offset(cx - 4, cy + 20),
            Paint()
              ..color = textColor
              ..strokeWidth = 3,
          );
          canvas.drawLine(
            Offset(cx + 6, cy - 11),
            Offset(cx + 6, cy + 11),
            Paint()
              ..color = textColor
              ..strokeWidth = 6,
          );
        case 'resistor':
          canvas.drawRect(
            Rect.fromCenter(center: Offset(cx, cy), width: 52, height: 20),
            Paint()..color = Colors.white,
          );
          canvas.drawRect(
            Rect.fromCenter(center: Offset(cx, cy), width: 52, height: 20),
            stroke,
          );
        case 'bulb':
          canvas.drawCircle(
            Offset(cx, cy),
            17,
            Paint()..color = const Color(0xFFFFF59D),
          );
          canvas.drawCircle(Offset(cx, cy), 17, stroke);
          canvas.drawLine(
            Offset(cx - 12, cy - 12),
            Offset(cx + 12, cy + 12),
            stroke,
          );
          canvas.drawLine(
            Offset(cx + 12, cy - 12),
            Offset(cx - 12, cy + 12),
            stroke,
          );
        case 'switch':
          canvas.drawCircle(
            Offset(cx - 22, cy),
            3.5,
            Paint()..color = textColor,
          );
          canvas.drawCircle(
            Offset(cx + 22, cy),
            3.5,
            Paint()..color = textColor,
          );
          canvas.drawLine(Offset(cx - 22, cy), Offset(cx + 18, cy - 20), wire);
        case 'ammeter':
        case 'voltmeter':
          canvas.drawCircle(Offset(cx, cy), 18, Paint()..color = Colors.white);
          canvas.drawCircle(Offset(cx, cy), 18, stroke);
          _drawText(
            canvas,
            e.type == 'ammeter' ? 'A' : 'V',
            Offset(cx, cy),
            fontSize: 16,
            color: textColor,
            align: TextAlign.center,
            weight: FontWeight.w800,
          );
        default:
          canvas.drawLine(Offset(cx - 26, cy), Offset(cx + 26, cy), wire);
      }
      final label = e.type == 'resistor'
          ? '抵抗 ${fmtNum(e.value)}Ω'
          : e.type == 'battery'
          ? '電池 ${fmtNum(e.value)}V'
          : circuitElementLabels[e.type] ?? e.type;
      _drawText(
        canvas,
        label,
        Offset(cx, cy + 34),
        fontSize: 12,
        color: textColor,
        align: TextAlign.center,
      );
    }
  }

  @override
  bool shouldRepaint(CircuitPainter old) => true;
}

class StrataPainter extends CustomPainter {
  StrataPainter(this.layers, {this.textColor = Colors.black87});
  final List<({String name, int colorValue, double thickness})> layers;
  final Color textColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (layers.isEmpty) return;
    final total = layers.fold(0.0, (a, l) => a + math.max(l.thickness, 0.1));
    var y = 8.0;
    for (final layer in layers) {
      final h = (size.height - 16) * math.max(layer.thickness, 0.1) / total;
      final rect = Rect.fromLTWH(30, y, size.width - 170, h);
      canvas.drawRect(rect, Paint()..color = Color(layer.colorValue));
      canvas.drawRect(
        rect,
        Paint()
          ..color = Colors.black38
          ..style = PaintingStyle.stroke,
      );
      // Speckle pattern.
      final dot = Paint()..color = Colors.black.withValues(alpha: 0.18);
      for (var i = 0; i < 14; i++) {
        final dx = rect.left + ((i * 67) % 100) / 100 * rect.width;
        final dy = rect.top + ((i * 37) % 100) / 100 * rect.height;
        canvas.drawCircle(Offset(dx, dy), 2.2, dot);
      }
      _drawText(
        canvas,
        '${layer.name}（${fmtNum(layer.thickness)}m）',
        Offset(rect.right + 10, y + h / 2),
        color: textColor,
      );
      y += h;
    }
  }

  @override
  bool shouldRepaint(StrataPainter old) => true;
}

/// Vertical Japanese text (columns right → left, wrapping long lines
/// into new columns to fit the available height).
class VerticalTextView extends StatelessWidget {
  const VerticalTextView({super.key, required this.text, this.fontSize = 22});
  final String text;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxChars = constraints.maxHeight.isFinite
            ? math.max(1, (constraints.maxHeight / (fontSize * 1.25)).floor())
            : 100000;
        final columns = <String>[];
        for (final line in text.split('\n')) {
          if (line.isEmpty) {
            columns.add('');
            continue;
          }
          for (var i = 0; i < line.length; i += maxChars) {
            columns.add(line.substring(i, math.min(i + maxChars, line.length)));
          }
        }
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          reverse: true,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final column in columns.reversed)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final ch in column.split(''))
                        Text(
                          ch,
                          style: TextStyle(fontSize: fontSize, height: 1.25),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Ruby-annotated text view for `漢字[かんじ]` notation.
class RubyTextView extends StatelessWidget {
  const RubyTextView({super.key, required this.text, this.fontSize = 22});
  final String text;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final segments = parseRuby(text);
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.end,
      children: [
        for (final s in segments)
          if (s.ruby == null)
            Text(s.base, style: TextStyle(fontSize: fontSize, height: 1.6))
          else
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  s.ruby!,
                  style: TextStyle(fontSize: fontSize * 0.45, height: 1.1),
                ),
                Text(
                  s.base,
                  style: TextStyle(fontSize: fontSize, height: 1.15),
                ),
              ],
            ),
      ],
    );
  }
}

/// Renders a stored specialist DynamicObject (kind + data) inside the
/// editor. Tolerant of missing keys (JSON backward compatibility).
class SubjectObjectCanvas extends StatelessWidget {
  const SubjectObjectCanvas({
    super.key,
    required this.kind,
    required this.data,
  });
  final String kind;
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final textColor = Theme.of(context).colorScheme.onSurface;
    switch (kind) {
      case 'graph':
        final d = parseGraphObjectData(data);
        return GraphCanvas(
          functions: d.functions,
          params: d.params,
          viewport: d.viewport,
          showGrid: d.showGrid,
        );
      case 'stats':
        return StatsCanvas(data: parseStatsObjectData(data));
      case 'periodic':
        final symbols = _strList(data['symbols']);
        final elements = [
          for (final s in symbols)
            if (elementBySymbol[s] != null) elementBySymbol[s]!,
        ];
        if (elements.isEmpty) {
          return const Center(child: Text('元素が選択されていません'));
        }
        return SingleChildScrollView(
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final e in elements)
                Container(
                  width: 62,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.black26),
                  ),
                  child: Column(
                    children: [
                      Text(
                        '${e.atomicNumber}',
                        style: const TextStyle(fontSize: 10),
                      ),
                      Text(
                        e.symbol,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(e.nameJa, style: const TextStyle(fontSize: 11)),
                      Text(
                        '${e.atomicWeight}',
                        style: const TextStyle(fontSize: 10),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      case 'sheet':
        final cells = parseSheetCells(data);
        final display = evaluateSheet(cells);
        if (display.isEmpty) return const Center(child: Text('表が空です'));
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SingleChildScrollView(
            child: Table(
              border: TableBorder.all(color: Colors.black26),
              defaultColumnWidth: const FixedColumnWidth(76),
              children: [
                for (final row in display)
                  TableRow(
                    children: [
                      for (final cell in row)
                        Padding(
                          padding: const EdgeInsets.all(5),
                          child: Text(
                            cell,
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        );
      case 'force':
        final forces = [
          for (final m in _mapList(data['vectors'])) ForceVector.fromJson(m),
        ];
        return CustomPaint(
          painter: ForcePainter(forces, textColor: textColor),
          size: Size.infinite,
        );
      case 'motion':
        final v0 = _numOf(data['v0'], 0);
        final a = _numOf(data['a'], 0);
        final t = _numOf(data['t'], 5);
        final end = motionAt(v0: v0, a: a, t: t);
        return _textBlock(
          'v₀=${fmtNum(v0)} m/s、a=${fmtNum(a)} m/s²、t=${fmtNum(t)} s\n'
          'v = ${fmtNum(end.v)} m/s\nx = ${fmtNum(end.x)} m',
        );
      case 'physics':
        return _textBlock('${data['resultText'] ?? ''}');
      case 'circuit':
        final elements = [
          for (final m in _mapList(data['elements']))
            (type: '${m['type'] ?? 'wire'}', value: _numOf(m['value'], 0)),
        ];
        return CustomPaint(
          painter: CircuitPainter(elements, textColor: textColor),
          size: Size.infinite,
        );
      case 'wave':
        return CustomPaint(
          painter: WavePainter(
            amplitude1: _numOf(data['a1'], 1),
            amplitude2: _numOf(data['a2'], 1),
            wavelength: _numOf(data['wavelength'], 2),
            phaseDeg: _numOf(data['phase'], 0),
            textColor: textColor,
          ),
          size: Size.infinite,
        );
      case 'punnett':
        try {
          final r = punnettSquare(
            '${data['parent1'] ?? 'Aa'}',
            '${data['parent2'] ?? 'Aa'}',
          );
          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Table(
                  border: TableBorder.all(color: Colors.black26),
                  defaultColumnWidth: const FixedColumnWidth(56),
                  children: [
                    TableRow(
                      children: [
                        _cell(''),
                        for (final g in r.gametes2) _cell(g, bold: true),
                      ],
                    ),
                    for (var i = 0; i < r.grid.length; i++)
                      TableRow(
                        children: [
                          _cell(r.gametes1[i], bold: true),
                          for (final cell in r.grid[i]) _cell(cell),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text('表現型比 ${r.phenotypeRatio}'),
              ],
            ),
          );
        } on FormatException catch (e) {
          return Center(child: Text(e.message));
        }
      case 'foodchain':
      case 'relation':
        final nodes = _strList(data['nodes']);
        final edges = <(int, int)>[];
        final edgeLabels = <String>[];
        if (data['edges'] is List) {
          for (final e in data['edges'] as List) {
            if (e is List && e.length >= 2) {
              edges.add((_numOf(e[0], 0).toInt(), _numOf(e[1], 0).toInt()));
              edgeLabels.add('');
            } else if (e is Map) {
              edges.add((
                _numOf(e['from'], 0).toInt(),
                _numOf(e['to'], 0).toInt(),
              ));
              edgeLabels.add('${e['label'] ?? ''}');
            }
          }
        }
        return CustomPaint(
          painter: NodeDiagramPainter(
            labels: nodes,
            positions: kind == 'foodchain'
                ? gridPositions(nodes.length)
                : circlePositions(nodes.length),
            edges: edges,
            edgeLabels: edgeLabels,
            textColor: textColor,
          ),
          size: Size.infinite,
        );
      case 'strata':
        final layers = [
          for (final m in _mapList(data['layers']))
            (
              name: '${m['name'] ?? '層'}',
              colorValue: _numOf(m['color'], 0xFFBCAAA4).toInt(),
              thickness: _numOf(m['thickness'], 1),
            ),
        ];
        return CustomPaint(
          painter: StrataPainter(layers, textColor: textColor),
          size: Size.infinite,
        );
      case 'solar':
        return _textBlock(
          planets
              .map(
                (p) =>
                    '${p.name}: 太陽から${fmtNum(p.distanceAu)}au、公転${fmtNum(p.periodDays)}日',
              )
              .join('\n'),
        );
      case 'moon':
        final age = _numOf(data['age'], 0);
        return Row(
          children: [
            Expanded(
              child: CustomPaint(
                painter: MoonPainter(age),
                size: Size.infinite,
              ),
            ),
            Expanded(
              child: _textBlock(
                '${data['date'] ?? ''}\n月齢 ${fmtNum(age)}\n${moonPhaseName(age)}\n'
                '輝面比 ${(moonIllumination(age) * 100).round()}%',
              ),
            ),
          ],
        );
      case 'timeline':
        final events = _mapList(
          data['events'],
        )..sort((a, b) => _numOf(a['year'], 0).compareTo(_numOf(b['year'], 0)));
        return ListView(
          children: [
            for (final e in events)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 64,
                      child: Text(
                        '${fmtNum(_numOf(e['year'], 0))}年',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    const Icon(Icons.circle, size: 10),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${e['title'] ?? ''}'
                        '${'${e['note'] ?? ''}'.isEmpty ? '' : '（${e['note']}）'}',
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      case 'map':
        final colors = <String, int>{};
        if (data['colors'] is Map) {
          (data['colors'] as Map).forEach((k, v) {
            colors['$k'] = _numOf(v, 0).toInt();
          });
        }
        return CustomPaint(
          painter: TileMapPainter(colors, textColor: textColor),
          size: Size.infinite,
        );
      case 'music':
        final notes = [
          if (data['notes'] is List)
            for (final e in data['notes'] as List) _numOf(e, 0).toInt(),
        ];
        return CustomPaint(
          painter: StaffPainter(notes, textColor: textColor),
          size: Size.infinite,
        );
      case 'chord':
        return _textBlock(
          '${data['chord'] ?? ''}\n構成音: ${_strList(data['notes']).join('・')}',
        );
      case 'vertical':
        return VerticalTextView(
          text: '${data['text'] ?? ''}',
          fontSize: _numOf(data['fontSize'], 20),
        );
      case 'ruby':
        return SingleChildScrollView(
          child: RubyTextView(text: '${data['text'] ?? ''}'),
        );
      case 'flowchart':
        final nodes = _mapList(data['nodes']);
        final labels = [for (final n in nodes) '${n['text'] ?? ''}'];
        final shapes = [for (final n in nodes) '${n['shape'] ?? 'rect'}'];
        final edges = <(int, int)>[
          if (data['edges'] is List)
            for (final e in data['edges'] as List)
              if (e is List && e.length >= 2)
                (_numOf(e[0], 0).toInt(), _numOf(e[1], 0).toInt()),
        ];
        return CustomPaint(
          painter: NodeDiagramPainter(
            labels: labels,
            positions: [
              for (var i = 0; i < labels.length; i++)
                Offset(
                  0.5,
                  labels.length == 1
                      ? 0.5
                      : 0.12 + 0.76 * i / (labels.length - 1),
                ),
            ],
            edges: edges,
            shapes: shapes,
            textColor: textColor,
          ),
          size: Size.infinite,
        );
      case 'mindmap':
        final center = '${data['center'] ?? '中心'}';
        final branches = _mapList(data['branches']);
        final labels = [center];
        final edges = <(int, int)>[];
        for (final b in branches) {
          final branchIndex = labels.length;
          labels.add('${b['text'] ?? ''}');
          edges.add((0, branchIndex));
          for (final child in _strList(b['children'])) {
            labels.add(child);
            edges.add((branchIndex, labels.length - 1));
          }
        }
        final positions = [
          const Offset(0.5, 0.5),
          ...circlePositions(labels.length - 1, radius: 0.38),
        ];
        return CustomPaint(
          painter: NodeDiagramPainter(
            labels: labels,
            positions: positions,
            edges: edges,
            textColor: textColor,
          ),
          size: Size.infinite,
        );
      case 'truthtable':
        try {
          final r = evaluateTruthTable('${data['expr'] ?? 'A & B'}');
          return SingleChildScrollView(
            child: Table(
              border: TableBorder.all(color: Colors.black26),
              defaultColumnWidth: const FixedColumnWidth(52),
              children: [
                TableRow(
                  children: [
                    for (final v in r.variables) _cell(v, bold: true),
                    _cell('${data['expr'] ?? ''}', bold: true),
                  ],
                ),
                for (var i = 0; i < r.rows.length; i++)
                  TableRow(
                    children: [
                      for (final v in r.rows[i]) _cell(v ? '1' : '0'),
                      _cell(r.results[i] ? '1' : '0', bold: true),
                    ],
                  ),
              ],
            ),
          );
        } on FormatException catch (e) {
          return Center(child: Text(e.message));
        }
      case 'pyramid':
        final rows = [
          for (final m in _mapList(data['rows']))
            (
              label: '${m['label'] ?? ''}',
              male: _numOf(m['male'], 0),
              female: _numOf(m['female'], 0),
            ),
        ];
        return CustomPaint(
          painter: PyramidPainter(rows, textColor: textColor),
          size: Size.infinite,
        );
      case 'supplydemand':
        return CustomPaint(
          painter: SupplyDemandPainter(
            demandIntercept: _numOf(data['demandIntercept'], 100),
            demandSlope: _numOf(data['demandSlope'], 2),
            supplyIntercept: _numOf(data['supplyIntercept'], 20),
            supplySlope: _numOf(data['supplySlope'], 2),
            textColor: textColor,
          ),
          size: Size.infinite,
        );
      default:
        return _textBlock('${data['body'] ?? data['text'] ?? ''}');
    }
  }

  Widget _textBlock(String text) => SingleChildScrollView(
    child: SelectableText(text, style: const TextStyle(fontSize: 14)),
  );

  Widget _cell(String text, {bool bold = false}) => Padding(
    padding: const EdgeInsets.all(5),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 13,
        fontWeight: bold ? FontWeight.w800 : FontWeight.normal,
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Physics screens
// ---------------------------------------------------------------------------

class ForceToolScreen extends StatefulWidget {
  const ForceToolScreen({super.key, this.onInsert, this.initialData});
  final SubjectInsertCallback? onInsert;
  final Map<String, dynamic>? initialData;
  @override
  State<ForceToolScreen> createState() => _ForceToolScreenState();
}

class _ForceToolScreenState extends State<ForceToolScreen> {
  final List<ForceVector> _forces = [];
  final _mag = TextEditingController(text: '10');
  final _angle = TextEditingController(text: '30');

  @override
  void initState() {
    super.initState();
    final initial = _mapList(widget.initialData?['vectors']);
    if (initial.isNotEmpty) {
      _forces.addAll(initial.map(ForceVector.fromJson));
    } else {
      _forces.addAll(const [ForceVector(10, 30), ForceVector(8, 120)]);
    }
  }

  @override
  void dispose() {
    _mag.dispose();
    _angle.dispose();
    super.dispose();
  }

  void _add() {
    final mag = parseNumText(_mag.text);
    final angle = parseNumText(_angle.text);
    if (mag == null || angle == null) {
      _snack(context, '大きさと角度に数値を入力してください');
      return;
    }
    setState(() => _forces.add(ForceVector(mag, angle)));
  }

  @override
  Widget build(BuildContext context) {
    final result = resultantForce(_forces);
    final lines = <String>[
      for (var i = 0; i < _forces.length; i++)
        'F${i + 1}: ${fmtNum(_forces[i].magnitude)} N、${fmtNum(_forces[i].angleDeg)}°'
            ' → Fx=${fmtNum(_forces[i].fx)} N、Fy=${fmtNum(_forces[i].fy)} N',
      '合力: ${fmtNum(result.magnitude)} N、向き ${fmtNum(result.angleDeg)}°'
          '（Fx=${fmtNum(result.fx)} N、Fy=${fmtNum(result.fy)} N）',
      if (result.magnitude < 1e-9) '力はつり合っています',
    ];
    return _ToolScaffold(
      title: '力の作図',
      onInsert: widget.onInsert == null
          ? null
          : () => widget.onInsert!('force', {
              'title': '力の作図',
              'vectors': [for (final f in _forces) f.toJson()],
            }),
      child: _page([
        const Text('力の大きさと角度（x軸から反時計回り）を追加すると、成分分解と合力を計算して作図します。'),
        _canvasCard(
          CustomPaint(
            painter: ForcePainter(
              _forces,
              textColor: Theme.of(context).colorScheme.onSurface,
            ),
            size: Size.infinite,
          ),
          height: 320,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _NumField(_mag, '大きさ [N]')),
            const SizedBox(width: 10),
            Expanded(child: _NumField(_angle, '角度 [°]')),
            const SizedBox(width: 10),
            FilledButton.icon(
              onPressed: _add,
              icon: const Icon(Icons.add),
              label: const Text('力を追加'),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final (label, angle) in const [
              ('右向き', 0.0),
              ('上向き', 90.0),
              ('左向き', 180.0),
              ('下向き（重力）', -90.0),
              ('斜面方向30°', 30.0),
            ])
              ActionChip(
                label: Text(label),
                onPressed: () => setState(() => _angle.text = fmtNum(angle)),
              ),
          ],
        ),
        _section('力の一覧'),
        for (var i = 0; i < _forces.length; i++)
          ListTile(
            dense: true,
            leading: Icon(
              Icons.arrow_upward,
              color: Color(subjectPalette[i % subjectPalette.length]),
            ),
            title: Text(
              'F${i + 1}: ${fmtNum(_forces[i].magnitude)} N、${fmtNum(_forces[i].angleDeg)}°',
            ),
            subtitle: Text(
              'Fx=${fmtNum(_forces[i].fx)} N、Fy=${fmtNum(_forces[i].fy)} N',
            ),
            trailing: IconButton(
              tooltip: '削除',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => setState(() => _forces.removeAt(i)),
            ),
          ),
        _section('合力・成分'),
        _resultCard(lines.join('\n')),
      ]),
    );
  }
}

class MotionGraphScreen extends StatefulWidget {
  const MotionGraphScreen({super.key, this.onInsert, this.initialData});
  final SubjectInsertCallback? onInsert;
  final Map<String, dynamic>? initialData;
  @override
  State<MotionGraphScreen> createState() => _MotionGraphScreenState();
}

class _MotionGraphScreenState extends State<MotionGraphScreen> {
  late final TextEditingController _v0;
  late final TextEditingController _a;
  late final TextEditingController _t;
  String _graph = 'v-t';

  @override
  void initState() {
    super.initState();
    final d = widget.initialData;
    _v0 = TextEditingController(text: fmtNum(_numOf(d?['v0'], 2)));
    _a = TextEditingController(text: fmtNum(_numOf(d?['a'], 1.5)));
    _t = TextEditingController(text: fmtNum(_numOf(d?['t'], 6)));
  }

  @override
  void dispose() {
    _v0.dispose();
    _a.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v0 = parseNumText(_v0.text) ?? 0;
    final a = parseNumText(_a.text) ?? 0;
    final tMax = math.max(parseNumText(_t.text) ?? 1, 0.1);
    final end = motionAt(v0: v0, a: a, t: tMax);
    // x-t points reuse the graph tool: x = v0*t + 0.5*a*t^2.
    final functions = switch (_graph) {
      'v-t' => [GraphFunction(expr: '$v0+$a*x')],
      'a-t' => [GraphFunction(expr: '$a')],
      _ => [GraphFunction(expr: '$v0*x+${0.5 * a}*x^2')],
    };
    final yLabel = switch (_graph) {
      'v-t' => '速度 v [m/s]',
      'a-t' => '加速度 a [m/s²]',
      _ => '変位 x [m]',
    };
    return _ToolScaffold(
      title: '運動グラフ',
      onInsert: widget.onInsert == null
          ? null
          : () => widget.onInsert!('motion', {
              'title': '運動グラフ',
              'v0': v0,
              'a': a,
              't': tMax,
            }),
      child: _page([
        const Text('等加速度直線運動の v-t / a-t / x-t グラフと公式計算です（横軸は時間 t）。'),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _NumField(
                _v0,
                '初速度 v₀ [m/s]',
                onChanged: () => setState(() {}),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _NumField(
                _a,
                '加速度 a [m/s²]',
                onChanged: () => setState(() {}),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _NumField(
                _t,
                '時間 t [s]',
                onChanged: () => setState(() {}),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _choiceRow(
          const [('v-t', 'v-tグラフ'), ('a-t', 'a-tグラフ'), ('x-t', 'x-tグラフ')],
          _graph,
          (v) => setState(() => _graph = v),
        ),
        const SizedBox(height: 8),
        Text('縦軸: $yLabel ／ 横軸: 時間 t [s]（0〜${fmtNum(tMax)}）'),
        _canvasCard(
          GraphCanvas(
            functions: functions,
            viewport: GraphViewport(
              centerX: tMax / 2,
              centerY: switch (_graph) {
                'a-t' => a,
                'x-t' => end.x / 2,
                _ => (v0 + end.v) / 2,
              },
              scale: 260 / math.max(tMax, 1),
            ),
          ),
          height: 300,
        ),
        _section('等加速度運動の公式'),
        _resultCard(
          'v = v₀ + at = ${fmtNum(v0)} + ${fmtNum(a)}×${fmtNum(tMax)}'
          ' = ${fmtNum(end.v)} m/s\n'
          'x = v₀t + ½at² = ${fmtNum(v0)}×${fmtNum(tMax)}'
          ' + ½×${fmtNum(a)}×${fmtNum(tMax)}² = ${fmtNum(end.x)} m\n'
          'v² − v₀² = 2ax の確認: 左辺 ${fmtNum(end.v * end.v - v0 * v0)}、'
          '右辺 ${fmtNum(2 * a * end.x)}\n'
          'v-tグラフの面積（変位）= ${fmtNum((v0 + end.v) / 2 * tMax)} m',
        ),
      ]),
    );
  }
}

class PhysicsFormulaScreen extends StatefulWidget {
  const PhysicsFormulaScreen({super.key, this.onInsert, this.initialData});
  final SubjectInsertCallback? onInsert;
  final Map<String, dynamic>? initialData;
  @override
  State<PhysicsFormulaScreen> createState() => _PhysicsFormulaScreenState();
}

class _PhysicsFormulaScreenState extends State<PhysicsFormulaScreen> {
  String _category = '力学';
  late PhysicsFormula _formula;
  final List<TextEditingController> _controllers = [];
  String? _result;

  @override
  void initState() {
    super.initState();
    _formula = physicsFormulaById(
      '${widget.initialData?['formulaId'] ?? 'f-ma'}',
    );
    _category = _formula.category;
    _resetControllers(
      widget.initialData?['values'] is List
          ? [
              for (final e in widget.initialData!['values'] as List)
                _numOf(e, 0),
            ]
          : null,
    );
  }

  void _resetControllers(List<double>? values) {
    for (final c in _controllers) {
      c.dispose();
    }
    _controllers
      ..clear()
      ..addAll([
        for (var i = 0; i < _formula.inputs.length; i++)
          TextEditingController(
            text: fmtNum(
              values != null && i < values.length
                  ? values[i]
                  : _formula.defaults[i],
            ),
          ),
      ]);
    _result = null;
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  List<double>? _values() {
    final values = <double>[];
    for (var i = 0; i < _controllers.length; i++) {
      final v = parseNumText(_controllers[i].text);
      if (v == null) {
        _snack(context, '${_formula.inputs[i]} に数値を入力してください');
        return null;
      }
      values.add(v);
    }
    return values;
  }

  void _calculate() {
    final values = _values();
    if (values == null) return;
    final r = computePhysicsFormula(_formula.id, values);
    setState(
      () => _result =
          '${_formula.name}\n${r.steps}\n答え: ${fmtNum(r.value)} ${_formula.unit}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final formulas = physicsFormulas
        .where((f) => f.category == _category)
        .toList();
    return _ToolScaffold(
      title: '物理公式計算',
      onInsert: widget.onInsert == null
          ? null
          : () {
              final values = _values();
              if (values == null) return;
              final r = computePhysicsFormula(_formula.id, values);
              widget.onInsert!('physics', {
                'title': '物理公式: ${_formula.name}',
                'formulaId': _formula.id,
                'values': values,
                'resultText':
                    '${_formula.name}\n${r.steps}\n答え: ${fmtNum(r.value)} ${_formula.unit}',
              });
            },
      child: _page([
        _choiceRow(
          const [('力学', '力学'), ('電気', '電気'), ('波動', '波動')],
          _category,
          (v) => setState(() {
            _category = v;
            _formula = physicsFormulas.firstWhere((f) => f.category == v);
            _resetControllers(null);
          }),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final f in formulas)
              ChoiceChip(
                label: Text(f.name),
                selected: f.id == _formula.id,
                onSelected: (_) => setState(() {
                  _formula = f;
                  _resetControllers(null);
                }),
              ),
          ],
        ),
        _section('${_formula.name}　${_formula.formula}'),
        for (var i = 0; i < _formula.inputs.length; i++) ...[
          _NumField(_controllers[i], _formula.inputs[i]),
          const SizedBox(height: 10),
        ],
        FilledButton.icon(
          onPressed: _calculate,
          icon: const Icon(Icons.calculate_outlined),
          label: const Text('計算する（途中式つき）'),
        ),
        if (_result != null) ...[
          const SizedBox(height: 12),
          _resultCard(_result!),
        ],
      ]),
    );
  }
}

class UnitConverterScreen extends StatefulWidget {
  const UnitConverterScreen({super.key});
  @override
  State<UnitConverterScreen> createState() => _UnitConverterScreenState();
}

class _UnitConverterScreenState extends State<UnitConverterScreen> {
  String _category = '長さ';
  String _from = 'km';
  String _to = 'm';
  final _value = TextEditingController(text: '1.5');

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  List<String> get _units => _category == '温度'
      ? const ['℃', '℉', 'K']
      : unitCategories[_category]!.keys.toList();

  @override
  Widget build(BuildContext context) {
    final value = parseNumText(_value.text);
    String result;
    if (value == null) {
      result = '数値を入力してください';
    } else {
      try {
        final converted = _category == '温度'
            ? convertTemperature(value, _from, _to)
            : convertUnit(value, _category, _from, _to);
        result =
            '${fmtNum(value)} $_from = ${fmtNum(converted, digits: 6)} $_to';
      } on FormatException catch (e) {
        result = e.message;
      }
    }
    Widget unitDropdown(
      String label,
      String current,
      ValueChanged<String> onChanged,
    ) {
      return DropdownButtonFormField<String>(
        initialValue: _units.contains(current) ? current : _units.first,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
        items: [
          for (final u in _units) DropdownMenuItem(value: u, child: Text(u)),
        ],
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
      );
    }

    return _ToolScaffold(
      title: '単位換算',
      child: _page([
        _choiceRow(
          [
            for (final c in [...unitCategories.keys, '温度']) (c, c),
          ],
          _category,
          (v) => setState(() {
            _category = v;
            _from = _units.first;
            _to = _units.length > 1 ? _units[1] : _units.first;
            if (v == '長さ') {
              _from = 'km';
              _to = 'm';
            }
          }),
        ),
        const SizedBox(height: 16),
        _NumField(_value, '変換する値', onChanged: () => setState(() {})),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: unitDropdown(
                '変換前',
                _from,
                (v) => setState(() => _from = v),
              ),
            ),
            IconButton(
              tooltip: '入れ替え',
              icon: const Icon(Icons.swap_horiz),
              onPressed: () => setState(() {
                final tmp = _from;
                _from = _to;
                _to = tmp;
              }),
            ),
            Expanded(
              child: unitDropdown('変換後', _to, (v) => setState(() => _to = v)),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _resultCard(result),
      ]),
    );
  }
}

class PhysicalConstantsScreen extends StatelessWidget {
  const PhysicalConstantsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return _ToolScaffold(
      title: '物理定数一覧',
      child: _page([
        const Text('主要な物理定数の一覧です。'),
        const SizedBox(height: 8),
        for (final (name, symbol, value, unit) in physicalConstants)
          ListTile(
            dense: true,
            title: Text('$name（$symbol）'),
            trailing: Text(
              '$value $unit',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
      ]),
    );
  }
}

class CircuitToolScreen extends StatefulWidget {
  const CircuitToolScreen({super.key, this.onInsert, this.initialData});
  final SubjectInsertCallback? onInsert;
  final Map<String, dynamic>? initialData;
  @override
  State<CircuitToolScreen> createState() => _CircuitToolScreenState();
}

class _CircuitToolScreenState extends State<CircuitToolScreen> {
  final List<({String type, double value})> _elements = [];
  String _mode = 'series';
  final _resistance = TextEditingController(text: '10');
  final _voltage = TextEditingController(text: '6');

  @override
  void initState() {
    super.initState();
    final initial = _mapList(widget.initialData?['elements']);
    if (initial.isNotEmpty) {
      _elements.addAll([
        for (final m in initial)
          (type: '${m['type'] ?? 'wire'}', value: _numOf(m['value'], 0)),
      ]);
      _mode = '${widget.initialData?['mode'] ?? 'series'}';
      _voltage.text = fmtNum(_numOf(widget.initialData?['voltage'], 6));
    } else {
      _elements.addAll(const [
        (type: 'battery', value: 6),
        (type: 'switch', value: 0),
        (type: 'resistor', value: 10),
        (type: 'resistor', value: 20),
        (type: 'ammeter', value: 0),
      ]);
    }
  }

  @override
  void dispose() {
    _resistance.dispose();
    _voltage.dispose();
    super.dispose();
  }

  void _add(String type) {
    final value = switch (type) {
      'resistor' => parseNumText(_resistance.text) ?? 10,
      'battery' => parseNumText(_voltage.text) ?? 6,
      _ => 0.0,
    };
    setState(() => _elements.add((type: type, value: value)));
  }

  @override
  Widget build(BuildContext context) {
    final resistors = [
      for (final e in _elements)
        if (e.type == 'resistor') e.value,
    ];
    final total = _mode == 'series'
        ? seriesResistance(resistors)
        : parallelResistance(resistors);
    final voltage = parseNumText(_voltage.text) ?? 0;
    final current = total == 0 ? 0.0 : voltage / total;
    return _ToolScaffold(
      title: '電気回路図',
      onInsert: widget.onInsert == null
          ? null
          : () => widget.onInsert!('circuit', {
              'title': '電気回路図',
              'elements': [
                for (final e in _elements) {'type': e.type, 'value': e.value},
              ],
              'mode': _mode,
              'voltage': voltage,
            }),
      child: _page([
        const Text('素子を配置して回路図を描き、抵抗の直列・並列の合成抵抗と電流を計算します。'),
        _canvasCard(
          CustomPaint(
            painter: CircuitPainter(
              _elements,
              textColor: Theme.of(context).colorScheme.onSurface,
            ),
            size: Size.infinite,
          ),
          height: 240,
        ),
        _section('素子を追加'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final entry in circuitElementLabels.entries)
              ActionChip(
                label: Text(entry.value),
                avatar: const Icon(Icons.add, size: 16),
                onPressed: () => _add(entry.key),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _NumField(_resistance, '追加する抵抗 [Ω]')),
            const SizedBox(width: 10),
            Expanded(
              child: _NumField(
                _voltage,
                '電源電圧 [V]',
                onChanged: () => setState(() {}),
              ),
            ),
          ],
        ),
        _section('配置した素子（タップで削除）'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < _elements.length; i++)
              InputChip(
                label: Text(
                  _elements[i].type == 'resistor'
                      ? '抵抗 ${fmtNum(_elements[i].value)}Ω'
                      : _elements[i].type == 'battery'
                      ? '電池 ${fmtNum(_elements[i].value)}V'
                      : circuitElementLabels[_elements[i].type] ??
                            _elements[i].type,
                ),
                onDeleted: () => setState(() => _elements.removeAt(i)),
              ),
          ],
        ),
        _section('合成抵抗の計算'),
        _choiceRow(
          const [('series', '直列'), ('parallel', '並列')],
          _mode,
          (v) => setState(() => _mode = v),
        ),
        const SizedBox(height: 12),
        _resultCard(
          resistors.isEmpty
              ? '抵抗が配置されていません'
              : _mode == 'series'
              ? '直列: R = ${resistors.map(fmtNum).join(' + ')} = ${fmtNum(total)} Ω\n'
                    '電流 I = V/R = ${fmtNum(voltage)}/${fmtNum(total)}'
                    ' = ${fmtNum(current)} A\n電力 P = VI = ${fmtNum(voltage * current)} W'
              : '並列: 1/R = ${resistors.map((r) => '1/${fmtNum(r)}').join(' + ')}'
                    ' → R = ${fmtNum(total)} Ω\n'
                    '電流 I = V/R = ${fmtNum(voltage)}/${fmtNum(total)}'
                    ' = ${fmtNum(current)} A\n電力 P = VI = ${fmtNum(voltage * current)} W',
        ),
      ]),
    );
  }
}

class WaveToolScreen extends StatefulWidget {
  const WaveToolScreen({super.key, this.onInsert, this.initialData});
  final SubjectInsertCallback? onInsert;
  final Map<String, dynamic>? initialData;
  @override
  State<WaveToolScreen> createState() => _WaveToolScreenState();
}

class _WaveToolScreenState extends State<WaveToolScreen> {
  late double _a1, _a2, _wavelength, _phase;

  @override
  void initState() {
    super.initState();
    final d = widget.initialData;
    _a1 = _numOf(d?['a1'], 1);
    _a2 = _numOf(d?['a2'], 1);
    _wavelength = _numOf(d?['wavelength'], 2);
    _phase = _numOf(d?['phase'], 0);
  }

  Widget _slider(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged,
  ) {
    return Row(
      children: [
        SizedBox(width: 150, child: Text('$label: ${fmtNum(value)}')),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: (v) => setState(() => onChanged(v)),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final resultAmp = math.sqrt(
      _a1 * _a1 + _a2 * _a2 + 2 * _a1 * _a2 * math.cos(_phase * math.pi / 180),
    );
    final note = switch (_phase.round() % 360) {
      0 => '同位相：強め合います',
      180 => '逆位相：弱め合います（振幅が等しければ打ち消し合います）',
      _ => '位相差に応じて合成振幅が変わります',
    };
    return _ToolScaffold(
      title: '波形・干渉',
      onInsert: widget.onInsert == null
          ? null
          : () => widget.onInsert!('wave', {
              'title': '波形・干渉',
              'a1': _a1,
              'a2': _a2,
              'wavelength': _wavelength,
              'phase': _phase,
            }),
      child: _page([
        const Text('2つの正弦波の振幅・波長・位相差を変えて、重ね合わせ（干渉）を確認できます。'),
        _canvasCard(
          CustomPaint(
            painter: WavePainter(
              amplitude1: _a1,
              amplitude2: _a2,
              wavelength: _wavelength,
              phaseDeg: _phase,
              textColor: Theme.of(context).colorScheme.onSurface,
            ),
            size: Size.infinite,
          ),
          height: 300,
        ),
        const SizedBox(height: 8),
        _slider('波1の振幅 A₁', _a1, 0, 2, (v) => _a1 = v),
        _slider('波2の振幅 A₂', _a2, 0, 2, (v) => _a2 = v),
        _slider('波長 λ', _wavelength, 0.5, 4, (v) => _wavelength = v),
        _slider('位相差 [°]', _phase, 0, 360, (v) => _phase = v),
        Wrap(
          spacing: 8,
          children: [
            ActionChip(
              label: const Text('同位相（0°）'),
              onPressed: () => setState(() => _phase = 0),
            ),
            ActionChip(
              label: const Text('逆位相（180°）'),
              onPressed: () => setState(() => _phase = 180),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _resultCard(
          '合成波の振幅 = √(A₁²+A₂²+2A₁A₂cosθ) = ${fmtNum(resultAmp)}\n$note',
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Biology / earth science screens
// ---------------------------------------------------------------------------

class PunnettScreen extends StatefulWidget {
  const PunnettScreen({super.key, this.onInsert, this.initialData});
  final SubjectInsertCallback? onInsert;
  final Map<String, dynamic>? initialData;
  @override
  State<PunnettScreen> createState() => _PunnettScreenState();
}

class _PunnettScreenState extends State<PunnettScreen> {
  late final TextEditingController _p1;
  late final TextEditingController _p2;

  @override
  void initState() {
    super.initState();
    _p1 = TextEditingController(
      text: '${widget.initialData?['parent1'] ?? 'Aa'}',
    );
    _p2 = TextEditingController(
      text: '${widget.initialData?['parent2'] ?? 'Aa'}',
    );
  }

  @override
  void dispose() {
    _p1.dispose();
    _p2.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    PunnettResult? result;
    String? error;
    try {
      result = punnettSquare(_p1.text, _p2.text);
    } on FormatException catch (e) {
      error = e.message;
    }
    return _ToolScaffold(
      title: '遺伝の組み合わせ表',
      onInsert: widget.onInsert == null || result == null
          ? null
          : () => widget.onInsert!('punnett', {
              'title': '遺伝の組み合わせ表',
              'parent1': _p1.text.trim(),
              'parent2': _p2.text.trim(),
            }),
      child: _page([
        const Text(
          '親の遺伝子型（Aa、AaBb など。大文字が顕性）を入力すると、'
          'パネットスクエアと遺伝子型比・表現型比を計算します。',
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _p1,
                decoration: const InputDecoration(
                  labelText: '親1の遺伝子型',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Text('×', style: TextStyle(fontSize: 20)),
            ),
            Expanded(
              child: TextField(
                controller: _p2,
                decoration: const InputDecoration(
                  labelText: '親2の遺伝子型',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final (a, b) in const [
              ('Aa', 'Aa'),
              ('Aa', 'aa'),
              ('AA', 'aa'),
              ('AaBb', 'AaBb'),
              ('AaBb', 'aabb'),
            ])
              ActionChip(
                label: Text('$a × $b'),
                onPressed: () => setState(() {
                  _p1.text = a;
                  _p2.text = b;
                }),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (error != null)
          _resultCard(error)
        else if (result != null) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Table(
              border: TableBorder.all(color: Colors.black38),
              defaultColumnWidth: const FixedColumnWidth(72),
              children: [
                TableRow(
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest,
                  ),
                  children: [
                    const _TableCell('配偶子'),
                    for (final g in result.gametes2) _TableCell(g, bold: true),
                  ],
                ),
                for (var i = 0; i < result.grid.length; i++)
                  TableRow(
                    children: [
                      _TableCell(result.gametes1[i], bold: true),
                      for (final cell in result.grid[i]) _TableCell(cell),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _resultCard(
            '遺伝子型比: ${result.genotypeRatio}\n'
            '表現型比: ${result.phenotypeRatio}\n'
            '（大文字を含む遺伝子は顕性の形質が現れます）',
          ),
        ],
      ]),
    );
  }
}

class _TableCell extends StatelessWidget {
  const _TableCell(this.text, {this.bold = false});
  final String text;
  final bool bold;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(8),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 16,
        fontWeight: bold ? FontWeight.w800 : FontWeight.normal,
      ),
    ),
  );
}

class FoodChainScreen extends StatefulWidget {
  const FoodChainScreen({super.key, this.onInsert, this.initialData});
  final SubjectInsertCallback? onInsert;
  final Map<String, dynamic>? initialData;
  @override
  State<FoodChainScreen> createState() => _FoodChainScreenState();
}

class _FoodChainScreenState extends State<FoodChainScreen> {
  final List<String> _nodes = [];
  final List<(int, int)> _edges = [];
  final _name = TextEditingController();
  int? _from;
  int? _to;

  @override
  void initState() {
    super.initState();
    final nodes = _strList(widget.initialData?['nodes']);
    if (nodes.isNotEmpty) {
      _nodes.addAll(nodes);
      if (widget.initialData?['edges'] is List) {
        for (final e in widget.initialData!['edges'] as List) {
          if (e is List && e.length >= 2) {
            _edges.add((_numOf(e[0], 0).toInt(), _numOf(e[1], 0).toInt()));
          }
        }
      }
    } else {
      _nodes.addAll(['植物', 'バッタ', 'カエル', 'ヘビ', 'ワシ']);
      _edges.addAll(const [(0, 1), (1, 2), (2, 3), (3, 4)]);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget nodeDropdown(
      String label,
      int? value,
      ValueChanged<int?> onChanged,
    ) {
      return DropdownButtonFormField<int>(
        initialValue: value,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
        items: [
          for (var i = 0; i < _nodes.length; i++)
            DropdownMenuItem(value: i, child: Text(_nodes[i])),
        ],
        onChanged: onChanged,
      );
    }

    return _ToolScaffold(
      title: '食物連鎖図',
      onInsert: widget.onInsert == null
          ? null
          : () => widget.onInsert!('foodchain', {
              'title': '食物連鎖図',
              'nodes': _nodes,
              'edges': [
                for (final e in _edges) [e.$1, e.$2],
              ],
            }),
      child: _page([
        const Text('矢印は「食べられる → 食べる」（エネルギーの流れ）の向きです。'),
        _canvasCard(
          CustomPaint(
            painter: NodeDiagramPainter(
              labels: _nodes,
              positions: gridPositions(_nodes.length),
              edges: _edges,
              textColor: Theme.of(context).colorScheme.onSurface,
            ),
            size: Size.infinite,
          ),
          height: 300,
        ),
        _section('生物を追加'),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _name,
                decoration: const InputDecoration(
                  labelText: '生物の名前',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton(
              onPressed: () {
                final name = _name.text.trim();
                if (name.isEmpty) return;
                setState(() {
                  _nodes.add(name);
                  _name.clear();
                });
              },
              child: const Text('追加'),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < _nodes.length; i++)
              InputChip(
                label: Text(_nodes[i]),
                onDeleted: () => setState(() {
                  _nodes.removeAt(i);
                  _edges.removeWhere((e) => e.$1 == i || e.$2 == i);
                  for (var j = 0; j < _edges.length; j++) {
                    final e = _edges[j];
                    _edges[j] = (
                      e.$1 > i ? e.$1 - 1 : e.$1,
                      e.$2 > i ? e.$2 - 1 : e.$2,
                    );
                  }
                  _from = null;
                  _to = null;
                }),
              ),
          ],
        ),
        _section('矢印（食べられる → 食べる）を追加'),
        Row(
          children: [
            Expanded(
              child: nodeDropdown(
                '食べられる側',
                _from,
                (v) => setState(() => _from = v),
              ),
            ),
            const Icon(Icons.arrow_forward),
            Expanded(
              child: nodeDropdown('食べる側', _to, (v) => setState(() => _to = v)),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: _from == null || _to == null || _from == _to
                  ? null
                  : () => setState(() => _edges.add((_from!, _to!))),
              child: const Text('追加'),
            ),
          ],
        ),
        for (var i = 0; i < _edges.length; i++)
          ListTile(
            dense: true,
            title: Text('${_nodes[_edges[i].$1]} → ${_nodes[_edges[i].$2]}'),
            trailing: IconButton(
              tooltip: '矢印を削除',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => setState(() => _edges.removeAt(i)),
            ),
          ),
      ]),
    );
  }
}

class StrataScreen extends StatefulWidget {
  const StrataScreen({super.key, this.onInsert, this.initialData});
  final SubjectInsertCallback? onInsert;
  final Map<String, dynamic>? initialData;
  @override
  State<StrataScreen> createState() => _StrataScreenState();
}

class _StrataScreenState extends State<StrataScreen> {
  final List<({String name, int colorValue, double thickness})> _layers = [];
  final _name = TextEditingController(text: '砂岩');
  final _thickness = TextEditingController(text: '2');
  int _color = 0xFFE3C878;

  static const List<(String, int)> _presets = [
    ('表土', 0xFF8D6E63),
    ('砂岩', 0xFFE3C878),
    ('泥岩', 0xFF9E9E9E),
    ('れき岩', 0xFFBCAAA4),
    ('石灰岩', 0xFFCFD8DC),
    ('火山灰', 0xFFB0BEC5),
    ('溶岩', 0xFF616161),
    ('石炭層', 0xFF37474F),
  ];

  @override
  void initState() {
    super.initState();
    final initial = _mapList(widget.initialData?['layers']);
    if (initial.isNotEmpty) {
      _layers.addAll([
        for (final m in initial)
          (
            name: '${m['name'] ?? '層'}',
            colorValue: _numOf(m['color'], 0xFFBCAAA4).toInt(),
            thickness: _numOf(m['thickness'], 1),
          ),
      ]);
    } else {
      _layers.addAll(const [
        (name: '表土', colorValue: 0xFF8D6E63, thickness: 0.5),
        (name: '火山灰', colorValue: 0xFFB0BEC5, thickness: 1),
        (name: '砂岩', colorValue: 0xFFE3C878, thickness: 3),
        (name: '泥岩（化石を含む）', colorValue: 0xFF9E9E9E, thickness: 2),
        (name: 'れき岩', colorValue: 0xFFBCAAA4, thickness: 2.5),
      ]);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _thickness.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = _layers.fold(0.0, (a, l) => a + l.thickness);
    return _ToolScaffold(
      title: '地層図',
      onInsert: widget.onInsert == null
          ? null
          : () => widget.onInsert!('strata', {
              'title': '地層図',
              'layers': [
                for (final l in _layers)
                  {
                    'name': l.name,
                    'color': l.colorValue,
                    'thickness': l.thickness,
                  },
              ],
            }),
      child: _page([
        const Text('上が新しい層、下が古い層です（地層累重の法則）。層を追加・並べ替えできます。'),
        _canvasCard(
          CustomPaint(
            painter: StrataPainter(
              _layers,
              textColor: Theme.of(context).colorScheme.onSurface,
            ),
            size: Size.infinite,
          ),
          height: 320,
        ),
        _section('層を追加（一番下に追加されます）'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (name, color) in _presets)
              ChoiceChip(
                label: Text(name),
                avatar: CircleAvatar(backgroundColor: Color(color), radius: 8),
                selected: _name.text == name && _color == color,
                onSelected: (_) => setState(() {
                  _name.text = name;
                  _color = color;
                }),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _name,
                decoration: const InputDecoration(
                  labelText: '層の名前',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: _NumField(_thickness, '厚さ [m]')),
            const SizedBox(width: 10),
            FilledButton(
              onPressed: () {
                final name = _name.text.trim();
                final thickness = parseNumText(_thickness.text);
                if (name.isEmpty || thickness == null || thickness <= 0) {
                  _snack(context, '層の名前と正の厚さを入力してください');
                  return;
                }
                setState(
                  () => _layers.add((
                    name: name,
                    colorValue: _color,
                    thickness: thickness,
                  )),
                );
              },
              child: const Text('追加'),
            ),
          ],
        ),
        _section('層の一覧（合計 ${fmtNum(total)} m）'),
        for (var i = 0; i < _layers.length; i++)
          ListTile(
            dense: true,
            leading: Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: Color(_layers[i].colorValue),
                border: Border.all(color: Colors.black38),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            title: Text(
              '${_layers[i].name}（${fmtNum(_layers[i].thickness)} m）',
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: '上へ',
                  icon: const Icon(Icons.arrow_upward),
                  onPressed: i == 0
                      ? null
                      : () => setState(() {
                          final tmp = _layers[i - 1];
                          _layers[i - 1] = _layers[i];
                          _layers[i] = tmp;
                        }),
                ),
                IconButton(
                  tooltip: '下へ',
                  icon: const Icon(Icons.arrow_downward),
                  onPressed: i == _layers.length - 1
                      ? null
                      : () => setState(() {
                          final tmp = _layers[i + 1];
                          _layers[i + 1] = _layers[i];
                          _layers[i] = tmp;
                        }),
                ),
                IconButton(
                  tooltip: '削除',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => setState(() => _layers.removeAt(i)),
                ),
              ],
            ),
          ),
      ]),
    );
  }
}

class SolarSystemScreen extends StatefulWidget {
  const SolarSystemScreen({super.key, this.onInsert, this.initialData});
  final SubjectInsertCallback? onInsert;
  final Map<String, dynamic>? initialData;
  @override
  State<SolarSystemScreen> createState() => _SolarSystemScreenState();
}

class _SolarSystemScreenState extends State<SolarSystemScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  double _speed = 1;
  bool _playing = true;
  Planet _selected = planets[2];
  double _elapsedDays = 0;
  Duration _lastTick = Duration.zero;

  @override
  void initState() {
    super.initState();
    _speed = _numOf(widget.initialData?['speed'], 1);
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 60),
    )..addListener(_tick);
    _controller.repeat();
  }

  void _tick() {
    final now = _controller.lastElapsedDuration ?? Duration.zero;
    final delta = now - _lastTick;
    _lastTick = now;
    if (_playing && delta.inMilliseconds > 0 && delta.inMilliseconds < 1000) {
      // 1 second of animation = 30 days at speed 1.
      _elapsedDays += delta.inMilliseconds / 1000 * 30 * _speed;
      if (mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _ToolScaffold(
      title: '太陽系モデル',
      onInsert: widget.onInsert == null
          ? null
          : () =>
                widget.onInsert!('solar', {'title': '太陽系モデル', 'speed': _speed}),
      child: _page([
        const Text(
          '惑星の公転アニメーションです。軌道の大きさは見やすく調整しています'
          '（実際の距離・大きさの比ではありません）。惑星をタップすると詳細を表示します。',
        ),
        _canvasCard(
          LayoutBuilder(
            builder: (context, constraints) => GestureDetector(
              onTapDown: (details) {
                // Select nearest planet using the painter geometry.
                final local = details.localPosition;
                final center = Offset(constraints.maxWidth / 2, 170);
                Planet? best;
                var bestDistance = double.infinity;
                for (var i = 0; i < planets.length; i++) {
                  final p = planets[i];
                  final orbit = 34.0 + i * 26;
                  final angle = 2 * math.pi * _elapsedDays / p.periodDays + i;
                  final pos =
                      center + Offset(math.cos(angle), math.sin(angle)) * orbit;
                  final d = (pos - local).distance;
                  if (d < bestDistance) {
                    bestDistance = d;
                    best = p;
                  }
                }
                if (best != null && bestDistance < 60) {
                  setState(() => _selected = best!);
                }
              },
              child: CustomPaint(
                painter: _SolarPainter(
                  elapsedDays: _elapsedDays,
                  selected: _selected,
                  textColor: Theme.of(context).colorScheme.onSurface,
                ),
                size: Size(constraints.maxWidth, 340),
              ),
            ),
          ),
          height: 340,
        ),
        Row(
          children: [
            IconButton(
              tooltip: _playing ? '一時停止' : '再生',
              icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
              onPressed: () => setState(() => _playing = !_playing),
            ),
            Text('速さ ×${fmtNum(_speed)}（経過 ${fmtNum(_elapsedDays)} 日）'),
            Expanded(
              child: Slider(
                value: _speed.clamp(0.1, 10),
                min: 0.1,
                max: 10,
                onChanged: (v) => setState(() => _speed = v),
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in planets)
              ChoiceChip(
                label: Text(p.name),
                avatar: CircleAvatar(
                  backgroundColor: Color(p.colorValue),
                  radius: 8,
                ),
                selected: _selected == p,
                onSelected: (_) => setState(() => _selected = p),
              ),
          ],
        ),
        const SizedBox(height: 12),
        _resultCard(
          '${_selected.name}\n'
          '半径: ${fmtNum(_selected.radiusKm)} km（地球の'
          '${fmtNum(_selected.radiusKm / planets[2].radiusKm)}倍）\n'
          '太陽からの距離: ${fmtNum(_selected.distanceAu)} au\n'
          '公転周期: ${fmtNum(_selected.periodDays)} 日'
          '（${fmtNum(_selected.periodDays / 365.25)} 年）\n'
          '${_selected.note}',
        ),
      ]),
    );
  }
}

class _SolarPainter extends CustomPainter {
  _SolarPainter({
    required this.elapsedDays,
    required this.selected,
    required this.textColor,
  });
  final double elapsedDays;
  final Planet selected;
  final Color textColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    canvas.drawCircle(center, 16, Paint()..color = const Color(0xFFFFC107));
    _drawText(
      canvas,
      '太陽',
      center,
      fontSize: 11,
      align: TextAlign.center,
      weight: FontWeight.w800,
    );
    for (var i = 0; i < planets.length; i++) {
      final p = planets[i];
      final orbit = 34.0 + i * 26;
      canvas.drawCircle(
        center,
        orbit,
        Paint()
          ..color = textColor.withValues(alpha: 0.22)
          ..style = PaintingStyle.stroke,
      );
      final angle = 2 * math.pi * elapsedDays / p.periodDays + i;
      final pos = center + Offset(math.cos(angle), math.sin(angle)) * orbit;
      final radius = (3 + math.log(p.radiusKm / 2440 + 1) * 3).clamp(3.5, 11.0);
      canvas.drawCircle(pos, radius, Paint()..color = Color(p.colorValue));
      if (p == selected) {
        canvas.drawCircle(
          pos,
          radius + 5,
          Paint()
            ..color = textColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
      _drawText(
        canvas,
        p.name,
        pos + const Offset(0, -16),
        fontSize: 11,
        color: textColor,
        align: TextAlign.center,
      );
    }
  }

  @override
  bool shouldRepaint(_SolarPainter old) => true;
}

class MoonPhaseScreen extends StatefulWidget {
  const MoonPhaseScreen({super.key, this.onInsert, this.initialData});
  final SubjectInsertCallback? onInsert;
  final Map<String, dynamic>? initialData;
  @override
  State<MoonPhaseScreen> createState() => _MoonPhaseScreenState();
}

class _MoonPhaseScreenState extends State<MoonPhaseScreen> {
  late DateTime _date;

  @override
  void initState() {
    super.initState();
    _date =
        DateTime.tryParse('${widget.initialData?['date'] ?? ''}') ??
        DateTime.now();
  }

  String get _dateLabel => '${_date.year}年${_date.month}月${_date.day}日';

  @override
  Widget build(BuildContext context) {
    final age = moonAge(_date);
    return _ToolScaffold(
      title: '月の満ち欠け',
      onInsert: widget.onInsert == null
          ? null
          : () => widget.onInsert!('moon', {
              'title': '月の満ち欠け',
              'date': _dateLabel,
              'age': age,
            }),
      child: _page([
        const Text('日付から月齢を計算し、月の形を描画します（朔望月29.53日で近似）。'),
        const SizedBox(height: 12),
        Row(
          children: [
            IconButton(
              tooltip: '前日',
              icon: const Icon(Icons.chevron_left),
              onPressed: () => setState(
                () => _date = _date.subtract(const Duration(days: 1)),
              ),
            ),
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.calendar_month_outlined),
                label: Text(_dateLabel),
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _date,
                    firstDate: DateTime(1900),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null && mounted) {
                    setState(() => _date = picked);
                  }
                },
              ),
            ),
            IconButton(
              tooltip: '翌日',
              icon: const Icon(Icons.chevron_right),
              onPressed: () =>
                  setState(() => _date = _date.add(const Duration(days: 1))),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          children: [
            ActionChip(
              label: const Text('今日'),
              onPressed: () => setState(() => _date = DateTime.now()),
            ),
            ActionChip(
              label: const Text('7日後'),
              onPressed: () =>
                  setState(() => _date = _date.add(const Duration(days: 7))),
            ),
            ActionChip(
              label: const Text('次の満月付近'),
              onPressed: () {
                final ageNow = moonAge(_date);
                final untilFull = (14.77 - ageNow) % synodicMonthDays;
                setState(
                  () => _date = _date.add(Duration(days: untilFull.round())),
                );
              },
            ),
          ],
        ),
        _canvasCard(
          CustomPaint(painter: MoonPainter(age), size: Size.infinite),
          height: 300,
        ),
        const SizedBox(height: 12),
        _resultCard(
          '$_dateLabel\n月齢: ${fmtNum(age)} 日\n'
          '月の形: ${moonPhaseName(age)}\n'
          '輝面比: ${(moonIllumination(age) * 100).round()}%',
        ),
      ]),
    );
  }
}

class WeatherSymbolsScreen extends StatefulWidget {
  const WeatherSymbolsScreen({super.key});
  @override
  State<WeatherSymbolsScreen> createState() => _WeatherSymbolsScreenState();
}

class _WeatherSymbolsScreenState extends State<WeatherSymbolsScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final results = weatherSymbols
        .where(
          (s) =>
              _query.isEmpty || s.$2.contains(_query) || s.$3.contains(_query),
        )
        .toList();
    return _ToolScaffold(
      title: '気象記号一覧',
      child: _page([
        TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: '記号を検索（例：前線、雨）',
            border: OutlineInputBorder(),
            isDense: true,
          ),
          onChanged: (v) => setState(() => _query = v.trim()),
        ),
        const SizedBox(height: 8),
        if (results.isEmpty) const Text('見つかりませんでした'),
        for (final (symbol, name, description) in results)
          ListTile(
            leading: SizedBox(
              width: 52,
              child: Text(
                symbol,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 26),
              ),
            ),
            title: Text(name),
            subtitle: Text(description),
          ),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Social studies screens
// ---------------------------------------------------------------------------

class TimelineToolScreen extends StatefulWidget {
  const TimelineToolScreen({super.key, this.onInsert, this.initialData});
  final SubjectInsertCallback? onInsert;
  final Map<String, dynamic>? initialData;
  @override
  State<TimelineToolScreen> createState() => _TimelineToolScreenState();
}

class _TimelineToolScreenState extends State<TimelineToolScreen> {
  final List<({int year, String title, String note})> _events = [];
  final _year = TextEditingController(text: '1868');
  final _title = TextEditingController();
  final _note = TextEditingController();

  @override
  void initState() {
    super.initState();
    final initial = _mapList(widget.initialData?['events']);
    if (initial.isNotEmpty) {
      _events.addAll([
        for (final m in initial)
          (
            year: _numOf(m['year'], 0).toInt(),
            title: '${m['title'] ?? ''}',
            note: '${m['note'] ?? ''}',
          ),
      ]);
    } else {
      _events.addAll(const [
        (year: 645, title: '大化の改新', note: '中大兄皇子・中臣鎌足'),
        (year: 1192, title: '鎌倉幕府の成立', note: '源頼朝が征夷大将軍に'),
        (year: 1603, title: '江戸幕府の成立', note: '徳川家康'),
        (year: 1868, title: '明治維新', note: '明治政府の成立'),
        (year: 1945, title: '太平洋戦争の終結', note: ''),
      ]);
    }
    _sort();
  }

  void _sort() => _events.sort((a, b) => a.year.compareTo(b.year));

  @override
  void dispose() {
    _year.dispose();
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _ToolScaffold(
      title: '年表作成',
      onInsert: widget.onInsert == null
          ? null
          : () => widget.onInsert!('timeline', {
              'title': '年表',
              'events': [
                for (final e in _events)
                  {'year': e.year, 'title': e.title, 'note': e.note},
              ],
            }),
      child: _page([
        const Text('出来事を追加すると年代順に並べて年表として描画します。紀元前は負の年で入力できます。'),
        _section('出来事を追加'),
        Row(
          children: [
            SizedBox(width: 110, child: _NumField(_year, '年')),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _title,
                decoration: const InputDecoration(
                  labelText: '出来事',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _note,
                decoration: const InputDecoration(
                  labelText: 'メモ（任意）',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('追加'),
              onPressed: () {
                final year = int.tryParse(_year.text.trim());
                final title = _title.text.trim();
                if (year == null || title.isEmpty) {
                  _snack(context, '年（整数）と出来事を入力してください');
                  return;
                }
                setState(() {
                  _events.add((
                    year: year,
                    title: title,
                    note: _note.text.trim(),
                  ));
                  _sort();
                  _title.clear();
                  _note.clear();
                });
              },
            ),
          ],
        ),
        _section('年表'),
        if (_events.isEmpty) const Text('出来事がありません'),
        for (var i = 0; i < _events.length; i++)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 76,
                child: Text(
                  _events[i].year < 0
                      ? '紀元前${-_events[i].year}年'
                      : '${_events[i].year}年',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              Column(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: Color(subjectPalette[i % subjectPalette.length]),
                      shape: BoxShape.circle,
                    ),
                  ),
                  if (i < _events.length - 1)
                    Container(width: 2, height: 44, color: Colors.black26),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _events[i].title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (_events[i].note.isNotEmpty)
                      Text(
                        _events[i].note,
                        style: const TextStyle(color: Colors.grey),
                      ),
                    if (i > 0)
                      Text(
                        '前の出来事から ${_events[i].year - _events[i - 1].year} 年後',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: '削除',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => setState(() => _events.removeAt(i)),
              ),
            ],
          ),
      ]),
    );
  }
}

class RelationDiagramScreen extends StatefulWidget {
  const RelationDiagramScreen({super.key, this.onInsert, this.initialData});
  final SubjectInsertCallback? onInsert;
  final Map<String, dynamic>? initialData;
  @override
  State<RelationDiagramScreen> createState() => _RelationDiagramScreenState();
}

class _RelationDiagramScreenState extends State<RelationDiagramScreen> {
  final List<String> _nodes = [];
  final List<({int from, int to, String label})> _edges = [];
  final _name = TextEditingController();
  final _label = TextEditingController();
  int? _from;
  int? _to;

  @override
  void initState() {
    super.initState();
    final nodes = _strList(widget.initialData?['nodes']);
    if (nodes.isNotEmpty) {
      _nodes.addAll(nodes);
      for (final m in _mapList(widget.initialData?['edges'])) {
        _edges.add((
          from: _numOf(m['from'], 0).toInt(),
          to: _numOf(m['to'], 0).toInt(),
          label: '${m['label'] ?? ''}',
        ));
      }
    } else {
      _nodes.addAll(['織田信長', '豊臣秀吉', '徳川家康', '明智光秀']);
      _edges.addAll(const [
        (from: 0, to: 1, label: '主君→家臣'),
        (from: 0, to: 3, label: '本能寺の変'),
        (from: 1, to: 2, label: '天下統一→江戸幕府'),
      ]);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _label.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget nodeDropdown(
      String label,
      int? value,
      ValueChanged<int?> onChanged,
    ) {
      return DropdownButtonFormField<int>(
        initialValue: value,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
        items: [
          for (var i = 0; i < _nodes.length; i++)
            DropdownMenuItem(value: i, child: Text(_nodes[i])),
        ],
        onChanged: onChanged,
      );
    }

    return _ToolScaffold(
      title: '人物相関図',
      onInsert: widget.onInsert == null
          ? null
          : () => widget.onInsert!('relation', {
              'title': '人物相関図',
              'nodes': _nodes,
              'edges': [
                for (final e in _edges)
                  {'from': e.from, 'to': e.to, 'label': e.label},
              ],
            }),
      child: _page([
        const Text('人物（ノード）と関係（矢印＋ラベル）を追加して相関図を描きます。'),
        _canvasCard(
          CustomPaint(
            painter: NodeDiagramPainter(
              labels: _nodes,
              positions: circlePositions(_nodes.length),
              edges: [for (final e in _edges) (e.from, e.to)],
              edgeLabels: [for (final e in _edges) e.label],
              textColor: Theme.of(context).colorScheme.onSurface,
            ),
            size: Size.infinite,
          ),
          height: 340,
        ),
        _section('人物を追加'),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _name,
                decoration: const InputDecoration(
                  labelText: '名前',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton(
              onPressed: () {
                final name = _name.text.trim();
                if (name.isEmpty) return;
                setState(() {
                  _nodes.add(name);
                  _name.clear();
                });
              },
              child: const Text('追加'),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < _nodes.length; i++)
              InputChip(
                label: Text(_nodes[i]),
                onDeleted: () => setState(() {
                  _nodes.removeAt(i);
                  _edges.removeWhere((e) => e.from == i || e.to == i);
                  for (var j = 0; j < _edges.length; j++) {
                    final e = _edges[j];
                    _edges[j] = (
                      from: e.from > i ? e.from - 1 : e.from,
                      to: e.to > i ? e.to - 1 : e.to,
                      label: e.label,
                    );
                  }
                  _from = null;
                  _to = null;
                }),
              ),
          ],
        ),
        _section('関係を追加'),
        Row(
          children: [
            Expanded(
              child: nodeDropdown(
                '人物1',
                _from,
                (v) => setState(() => _from = v),
              ),
            ),
            const Icon(Icons.arrow_forward),
            Expanded(
              child: nodeDropdown('人物2', _to, (v) => setState(() => _to = v)),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _label,
                decoration: const InputDecoration(
                  labelText: '関係のラベル（例：親子、同盟）',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton(
              onPressed: _from == null || _to == null || _from == _to
                  ? null
                  : () => setState(() {
                      _edges.add((
                        from: _from!,
                        to: _to!,
                        label: _label.text.trim(),
                      ));
                      _label.clear();
                    }),
              child: const Text('追加'),
            ),
          ],
        ),
        for (var i = 0; i < _edges.length; i++)
          ListTile(
            dense: true,
            title: Text(
              '${_nodes[_edges[i].from]} → ${_nodes[_edges[i].to]}'
              '${_edges[i].label.isEmpty ? '' : '（${_edges[i].label}）'}',
            ),
            trailing: IconButton(
              tooltip: '関係を削除',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => setState(() => _edges.removeAt(i)),
            ),
          ),
      ]),
    );
  }
}

class PrefectureMapScreen extends StatefulWidget {
  const PrefectureMapScreen({super.key, this.onInsert, this.initialData});
  final SubjectInsertCallback? onInsert;
  final Map<String, dynamic>? initialData;
  @override
  State<PrefectureMapScreen> createState() => _PrefectureMapScreenState();
}

class _PrefectureMapScreenState extends State<PrefectureMapScreen> {
  final Map<String, int> _colors = {};
  int _selectedColor = subjectPalette[0];
  bool _erase = false;
  String? _lastTapped;

  @override
  void initState() {
    super.initState();
    final colors = widget.initialData?['colors'];
    if (colors is Map) {
      colors.forEach((k, v) => _colors['$k'] = _numOf(v, 0).toInt());
    }
  }

  @override
  Widget build(BuildContext context) {
    final counts = <int, int>{};
    for (final c in _colors.values) {
      counts[c] = (counts[c] ?? 0) + 1;
    }
    return _ToolScaffold(
      title: '白地図色分け',
      onInsert: widget.onInsert == null
          ? null
          : () =>
                widget.onInsert!('map', {'title': '白地図色分け', 'colors': _colors}),
      child: _page([
        const Text(
          '都道府県をタップして色を塗れます（簡易タイル地図で、実際の形・面積とは異なります）。'
          '地方ごとにまとめて塗ることもできます。',
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final color in subjectPalette)
              InkWell(
                onTap: () => setState(() {
                  _selectedColor = color;
                  _erase = false;
                }),
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: Color(color),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: !_erase && _selectedColor == color
                          ? Colors.black87
                          : Colors.transparent,
                      width: 3,
                    ),
                  ),
                ),
              ),
            ChoiceChip(
              label: const Text('消しゴム'),
              selected: _erase,
              onSelected: (_) => setState(() => _erase = true),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final region in const [
              '北海道',
              '東北',
              '関東',
              '中部',
              '近畿',
              '中国',
              '四国',
              '九州',
            ])
              ActionChip(
                label: Text('$regionを塗る'),
                onPressed: () => setState(() {
                  for (final p in prefectures.where(
                    (p) => p.region == region,
                  )) {
                    if (_erase) {
                      _colors.remove(p.name);
                    } else {
                      _colors[p.name] = _selectedColor;
                    }
                  }
                }),
              ),
            ActionChip(
              label: const Text('全部消す'),
              onPressed: () => setState(_colors.clear),
            ),
          ],
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final height = width * TileMapPainter.rows / TileMapPainter.cols;
            return Card(
              clipBehavior: Clip.antiAlias,
              child: SizedBox(
                height: height,
                child: ZoomableCanvas(
                  child: GestureDetector(
                    onTapDown: (details) {
                      final cell = TileMapPainter.cellAt(
                        details.localPosition,
                        Size(width, height),
                      );
                      if (cell == null) return;
                      final pref = prefectures
                          .where((p) => p.col == cell.$1 && p.row == cell.$2)
                          .firstOrNull;
                      if (pref == null) return;
                      setState(() {
                        _lastTapped = '${pref.name}（${pref.region}地方）';
                        if (_erase) {
                          _colors.remove(pref.name);
                        } else {
                          _colors[pref.name] = _selectedColor;
                        }
                      });
                    },
                    child: CustomPaint(
                      painter: TileMapPainter(
                        _colors,
                        textColor: Theme.of(context).colorScheme.onSurface,
                      ),
                      size: Size(width, height),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 12),
        _resultCard(
          '${_lastTapped == null ? '' : '選択: $_lastTapped\n'}'
          '塗った都道府県: ${_colors.length} / 47'
          '${counts.isEmpty ? '' : '\n色ごとの数: ${counts.values.join('、')}'}',
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Music screens
// ---------------------------------------------------------------------------

class MusicStaffScreen extends StatefulWidget {
  const MusicStaffScreen({super.key, this.onInsert, this.initialData});
  final SubjectInsertCallback? onInsert;
  final Map<String, dynamic>? initialData;
  @override
  State<MusicStaffScreen> createState() => _MusicStaffScreenState();
}

class _MusicStaffScreenState extends State<MusicStaffScreen> {
  final List<int> _notes = [];
  AudioPlayer? _player;
  bool _playingAll = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialData?['notes'];
    if (initial is List && initial.isNotEmpty) {
      _notes.addAll([for (final e in initial) _numOf(e, 0).toInt()]);
    } else {
      _notes.addAll(const [0, 1, 2, 3, 4, 5, 6, 7]); // ドレミファソラシド
    }
  }

  @override
  void dispose() {
    _player?.dispose();
    super.dispose();
  }

  Future<void> _playStep(int step) async {
    try {
      _player ??= AudioPlayer();
      await _player!.stop();
      await _player!.play(
        BytesSource(
          toneWavBytes(noteFrequencyForStep(step)),
          mimeType: 'audio/wav',
        ),
      );
    } catch (_) {
      if (mounted) _snack(context, '音声を再生できませんでした（音名表示のみ利用できます）');
    }
  }

  Future<void> _playAll() async {
    if (_playingAll) return;
    setState(() => _playingAll = true);
    for (final step in List.of(_notes)) {
      if (!mounted || !_playingAll) break;
      await _playStep(step);
      await Future<void>.delayed(const Duration(milliseconds: 550));
    }
    if (mounted) setState(() => _playingAll = false);
  }

  @override
  Widget build(BuildContext context) {
    return _ToolScaffold(
      title: '音符入力（五線譜）',
      onInsert: widget.onInsert == null
          ? null
          : () => widget.onInsert!('music', {'title': '音符入力', 'notes': _notes}),
      child: _page([
        const Text(
          '五線譜をタップすると、線・間に吸着して音符が置かれ、合成音で鳴ります。'
          '下の音名チップをタップするとその音だけを再生します。',
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            const height = 260.0;
            return Card(
              clipBehavior: Clip.antiAlias,
              child: SizedBox(
                height: height,
                child: ZoomableCanvas(
                  child: GestureDetector(
                    onTapDown: (details) {
                      final step = StaffPainter.stepForY(
                        details.localPosition.dy,
                        height,
                      ).clamp(-4, 14);
                      setState(() => _notes.add(step));
                      _playStep(step);
                    },
                    child: CustomPaint(
                      painter: StaffPainter(
                        _notes,
                        textColor: Theme.of(context).colorScheme.onSurface,
                      ),
                      size: Size(constraints.maxWidth, height),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: _notes.isEmpty ? null : _playAll,
              icon: const Icon(Icons.play_arrow),
              label: Text(_playingAll ? '再生中…' : '全部再生'),
            ),
            OutlinedButton.icon(
              onPressed: _notes.isEmpty
                  ? null
                  : () => setState(() => _notes.removeLast()),
              icon: const Icon(Icons.undo),
              label: const Text('最後の音を消す'),
            ),
            OutlinedButton.icon(
              onPressed: _notes.isEmpty ? null : () => setState(_notes.clear),
              icon: const Icon(Icons.clear_all),
              label: const Text('全部消す'),
            ),
          ],
        ),
        _section('音名（タップで再生）'),
        if (_notes.isEmpty)
          const Text('音符がありません')
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final step in _notes)
                ActionChip(
                  label: Text(noteNameForStep(step)),
                  avatar: const Icon(Icons.play_arrow, size: 16),
                  onPressed: () => _playStep(step),
                ),
            ],
          ),
        const SizedBox(height: 8),
        const Text(
          '※ 再生は端末内で合成した単純なトーン音です。音符は四分音符として扱います。',
          style: TextStyle(color: Colors.grey),
        ),
      ]),
    );
  }
}

class ChordToolScreen extends StatefulWidget {
  const ChordToolScreen({super.key, this.onInsert, this.initialData});
  final SubjectInsertCallback? onInsert;
  final Map<String, dynamic>? initialData;
  @override
  State<ChordToolScreen> createState() => _ChordToolScreenState();
}

class _ChordToolScreenState extends State<ChordToolScreen> {
  String _root = 'C';
  String _type = 'メジャー';
  String _guitar = 'C';
  AudioPlayer? _player;

  @override
  void initState() {
    super.initState();
    final chord = '${widget.initialData?['chord'] ?? ''}';
    if (guitarChords.containsKey(chord)) _guitar = chord;
  }

  @override
  void dispose() {
    _player?.dispose();
    super.dispose();
  }

  Future<void> _playChord() async {
    try {
      _player ??= AudioPlayer();
      final notes = chordNotes(_root, _type);
      for (final note in notes) {
        final index = sharpNoteNames.indexOf(note);
        final freq = 261.63 * math.pow(2, index / 12);
        await _player!.stop();
        await _player!.play(
          BytesSource(
            toneWavBytes(freq.toDouble(), seconds: 0.45),
            mimeType: 'audio/wav',
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 320));
      }
    } catch (_) {
      if (mounted) _snack(context, '音声を再生できませんでした');
    }
  }

  @override
  Widget build(BuildContext context) {
    final notes = chordNotes(_root, _type);
    return _ToolScaffold(
      title: 'コード表',
      onInsert: widget.onInsert == null
          ? null
          : () => widget.onInsert!('chord', {
              'title': 'コード',
              'chord': '$_root$_type',
              'notes': notes,
            }),
      child: _page([
        _section('ルート音'),
        _choiceRow(
          [for (final n in sharpNoteNames) (n, n)],
          _root,
          (v) => setState(() => _root = v),
        ),
        _section('コードの種類'),
        _choiceRow(
          [for (final t in chordTypes.keys) (t, t)],
          _type,
          (v) => setState(() => _type = v),
        ),
        const SizedBox(height: 12),
        _resultCard('$_root$_type の構成音: ${notes.join('・')}'),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: _playChord,
          icon: const Icon(Icons.play_arrow),
          label: const Text('構成音を順に鳴らす'),
        ),
        _section('ギター指板図（主要コード）'),
        _choiceRow(
          [for (final name in guitarChords.keys) (name, name)],
          _guitar,
          (v) => setState(() => _guitar = v),
        ),
        const SizedBox(height: 10),
        _canvasCard(
          CustomPaint(
            painter: _FretboardPainter(
              guitarChords[_guitar]!,
              textColor: Theme.of(context).colorScheme.onSurface,
            ),
            size: Size.infinite,
          ),
          height: 260,
        ),
        Text(
          '$_guitar: 6弦→1弦 ${guitarChords[_guitar]!.map((f) => f < 0 ? '×' : '$f').join(' ')}'
          '（数字はフレット、0は開放弦、×はミュート）',
        ),
      ]),
    );
  }
}

class _FretboardPainter extends CustomPainter {
  _FretboardPainter(this.fingering, {required this.textColor});
  final List<int> fingering;
  final Color textColor;

  @override
  void paint(Canvas canvas, Size size) {
    final maxFret = math.max(4, fingering.reduce(math.max));
    const left = 70.0, top = 36.0;
    final width = size.width - left - 50;
    final height = size.height - top - 30;
    final stringGap = width / 5;
    final fretGap = height / maxFret;
    final line = Paint()
      ..color = textColor.withValues(alpha: 0.6)
      ..strokeWidth = 1.4;
    // Nut.
    canvas.drawLine(
      Offset(left - 8, top),
      Offset(left + width + 8, top),
      Paint()
        ..color = textColor
        ..strokeWidth = 5,
    );
    for (var s = 0; s < 6; s++) {
      final x = left + s * stringGap;
      canvas.drawLine(Offset(x, top), Offset(x, top + height), line);
      _drawText(
        canvas,
        '${6 - s}弦',
        Offset(x, top + height + 16),
        fontSize: 11,
        color: textColor,
        align: TextAlign.center,
      );
      final fret = fingering[s];
      if (fret < 0) {
        _drawText(
          canvas,
          '×',
          Offset(x, top - 16),
          fontSize: 18,
          color: textColor,
          align: TextAlign.center,
        );
      } else if (fret == 0) {
        canvas.drawCircle(
          Offset(x, top - 16),
          7,
          Paint()
            ..color = textColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      } else {
        canvas.drawCircle(
          Offset(x, top + (fret - 0.5) * fretGap),
          13,
          Paint()..color = const Color(0xFF1565C0),
        );
        _drawText(
          canvas,
          '$fret',
          Offset(x, top + (fret - 0.5) * fretGap),
          fontSize: 12,
          color: Colors.white,
          align: TextAlign.center,
          weight: FontWeight.w800,
        );
      }
    }
    for (var f = 1; f <= maxFret; f++) {
      final y = top + f * fretGap;
      canvas.drawLine(Offset(left - 8, y), Offset(left + width + 8, y), line);
      _drawText(
        canvas,
        '$f',
        Offset(left - 28, y - fretGap / 2),
        color: textColor,
        align: TextAlign.center,
      );
    }
  }

  @override
  bool shouldRepaint(_FretboardPainter old) => true;
}

class MetronomeScreen extends StatefulWidget {
  const MetronomeScreen({super.key});
  @override
  State<MetronomeScreen> createState() => _MetronomeScreenState();
}

class _MetronomeScreenState extends State<MetronomeScreen> {
  double _bpm = 100;
  int _beatsPerBar = 4;
  int _beat = -1;
  bool _running = false;
  Timer? _timer;
  AudioPlayer? _player;
  final List<DateTime> _taps = [];

  @override
  void dispose() {
    _timer?.cancel();
    _player?.dispose();
    super.dispose();
  }

  void _restart() {
    _timer?.cancel();
    if (!_running) return;
    _tick();
    _timer = Timer.periodic(
      Duration(milliseconds: bpmIntervalMs(_bpm).round()),
      (_) => _tick(),
    );
  }

  void _tick() {
    if (!mounted) return;
    setState(() => _beat = (_beat + 1) % _beatsPerBar);
    _click(_beat == 0);
  }

  Future<void> _click(bool accent) async {
    try {
      _player ??= AudioPlayer();
      await _player!.stop();
      await _player!.play(
        BytesSource(
          toneWavBytes(accent ? 1568 : 1046, seconds: 0.09, volume: 0.6),
          mimeType: 'audio/wav',
        ),
      );
    } catch (_) {
      // Visual beat still works without audio.
    }
  }

  void _tapTempo() {
    final now = DateTime.now();
    _taps.removeWhere((t) => now.difference(t).inSeconds > 3);
    _taps.add(now);
    if (_taps.length >= 2) {
      final intervals = [
        for (var i = 1; i < _taps.length; i++)
          _taps[i].difference(_taps[i - 1]).inMilliseconds,
      ];
      final avg = intervals.reduce((a, b) => a + b) / intervals.length;
      setState(() => _bpm = (60000 / avg).clamp(30, 240));
      if (_running) _restart();
    }
  }

  @override
  Widget build(BuildContext context) {
    return _ToolScaffold(
      title: 'メトロノーム',
      child: _page([
        Center(
          child: Text(
            '${_bpm.round()} BPM',
            style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w800),
          ),
        ),
        Slider(
          value: _bpm.clamp(30, 240),
          min: 30,
          max: 240,
          divisions: 210,
          label: '${_bpm.round()}',
          onChanged: (v) => setState(() => _bpm = v),
          onChangeEnd: (_) {
            if (_running) _restart();
          },
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (final delta in const [-10, -1, 1, 10])
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: OutlinedButton(
                  onPressed: () {
                    setState(() => _bpm = (_bpm + delta).clamp(30, 240));
                    if (_running) _restart();
                  },
                  child: Text(delta > 0 ? '+$delta' : '$delta'),
                ),
              ),
          ],
        ),
        _section('拍子'),
        _choiceRow(
          const [(2, '2拍子'), (3, '3拍子'), (4, '4拍子'), (6, '6拍子')],
          _beatsPerBar,
          (v) => setState(() {
            _beatsPerBar = v;
            _beat = -1;
          }),
        ),
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < _beatsPerBar; i++)
              Container(
                width: i == 0 ? 34 : 26,
                height: i == 0 ? 34 : 26,
                margin: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _running && _beat == i
                      ? (i == 0
                            ? const Color(0xFFC62828)
                            : const Color(0xFF1565C0))
                      : Colors.grey.withValues(alpha: 0.3),
                ),
                child: Center(
                  child: Text(
                    '${i + 1}',
                    style: TextStyle(
                      color: _running && _beat == i
                          ? Colors.white
                          : Colors.black54,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FilledButton.icon(
              onPressed: () {
                setState(() {
                  _running = !_running;
                  _beat = -1;
                });
                _restart();
              },
              icon: Icon(_running ? Icons.stop : Icons.play_arrow),
              label: Text(_running ? '停止' : '開始'),
            ),
            const SizedBox(width: 12),
            OutlinedButton.icon(
              onPressed: _tapTempo,
              icon: const Icon(Icons.touch_app_outlined),
              label: const Text('タップでテンポ測定'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const Text(
          '1拍目は高い音（アクセント）で鳴ります。音が出ない環境でも視覚表示で使えます。',
          style: TextStyle(color: Colors.grey),
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Japanese / English screens
// ---------------------------------------------------------------------------

class VerticalTextScreen extends StatefulWidget {
  const VerticalTextScreen({super.key, this.onInsert, this.initialData});
  final SubjectInsertCallback? onInsert;
  final Map<String, dynamic>? initialData;
  @override
  State<VerticalTextScreen> createState() => _VerticalTextScreenState();
}

class _VerticalTextScreenState extends State<VerticalTextScreen> {
  late final TextEditingController _text;
  double _fontSize = 24;

  @override
  void initState() {
    super.initState();
    _text = TextEditingController(
      text:
          '${widget.initialData?['text'] ?? '春はあけぼの。\nやうやう白くなりゆく山際、\n少し明かりて、紫だちたる雲の\n細くたなびきたる。'}',
    );
    _fontSize = _numOf(widget.initialData?['fontSize'], 24);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _ToolScaffold(
      title: '縦書きエディター',
      onInsert: widget.onInsert == null
          ? null
          : () => widget.onInsert!('vertical', {
              'title': '縦書き',
              'text': _text.text,
              'fontSize': _fontSize,
            }),
      child: _page([
        const Text('入力した文章を縦書き（右から左へ）で表示します。改行が列の区切りになります。'),
        const SizedBox(height: 10),
        TextField(
          controller: _text,
          maxLines: 5,
          decoration: const InputDecoration(
            labelText: '文章',
            border: OutlineInputBorder(),
          ),
          onChanged: (_) => setState(() {}),
        ),
        Row(
          children: [
            Text('文字サイズ ${fmtNum(_fontSize)}'),
            Expanded(
              child: Slider(
                value: _fontSize.clamp(14, 40),
                min: 14,
                max: 40,
                onChanged: (v) => setState(() => _fontSize = v),
              ),
            ),
          ],
        ),
        _canvasCard(
          Padding(
            padding: const EdgeInsets.all(16),
            child: VerticalTextView(text: _text.text, fontSize: _fontSize),
          ),
          height: 360,
        ),
        const SizedBox(height: 8),
        Text('文字数: ${_text.text.replaceAll('\n', '').length}字'),
      ]),
    );
  }
}

class RubyTextScreen extends StatefulWidget {
  const RubyTextScreen({super.key, this.onInsert, this.initialData});
  final SubjectInsertCallback? onInsert;
  final Map<String, dynamic>? initialData;
  @override
  State<RubyTextScreen> createState() => _RubyTextScreenState();
}

class _RubyTextScreenState extends State<RubyTextScreen> {
  late final TextEditingController _text;

  @override
  void initState() {
    super.initState();
    _text = TextEditingController(
      text:
          '${widget.initialData?['text'] ?? '今日[きょう]は漢字[かんじ]の勉強[べんきょう]をします。'}',
    );
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _ToolScaffold(
      title: 'ルビ入力',
      onInsert: widget.onInsert == null
          ? null
          : () => widget.onInsert!('ruby', {
              'title': 'ルビ付き文章',
              'text': _text.text,
            }),
      child: _page([
        const Text('漢字の直後に [読み] と書くとルビ（ふりがな）として表示されます。例：漢字[かんじ]'),
        const SizedBox(height: 10),
        TextField(
          controller: _text,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'ルビ付き文章',
            border: OutlineInputBorder(),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: RubyTextView(text: _text.text, fontSize: 26),
          ),
        ),
      ]),
    );
  }
}

class KobunVocabScreen extends ConsumerStatefulWidget {
  const KobunVocabScreen({super.key, this.onAddCard});
  final void Function(Flashcard card)? onAddCard;
  @override
  ConsumerState<KobunVocabScreen> createState() => _KobunVocabScreenState();
}

class _KobunVocabScreenState extends ConsumerState<KobunVocabScreen> {
  String _query = '';

  void _addCard(KobunWord word) {
    final card = Flashcard(
      front: '古文単語「${word.word}」の意味は？',
      back: '${word.meaning}\n例：${word.example}',
      subject: '国語',
      deck: '古文単語',
    );
    if (widget.onAddCard != null) {
      widget.onAddCard!(card);
    } else {
      final lib = ref.read(libraryProvider);
      if (lib != null && lib.cards.any((c) => c.front == card.front)) {
        _snack(context, '「${word.word}」は登録済みです');
        return;
      }
      ref.read(libraryProvider.notifier).mutate((lib) {
        lib.cards.add(card);
        if (!lib.cardSubjects.contains('国語')) lib.cardSubjects.add('国語');
      });
    }
    _snack(context, '暗記カードに登録しました: ${word.word}');
  }

  @override
  Widget build(BuildContext context) {
    final results = kobunVocabulary
        .where(
          (w) =>
              _query.isEmpty ||
              w.word.contains(_query) ||
              w.meaning.contains(_query),
        )
        .toList();
    return _ToolScaffold(
      title: '古文単語帳',
      child: _page([
        Text('内蔵 ${kobunVocabulary.length} 語。検索して、暗記カードに登録できます。'),
        const SizedBox(height: 10),
        TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: '単語・意味で検索',
            border: OutlineInputBorder(),
            isDense: true,
          ),
          onChanged: (v) => setState(() => _query = v.trim()),
        ),
        const SizedBox(height: 8),
        if (results.isEmpty) const Text('見つかりませんでした'),
        for (final word in results)
          ListTile(
            title: Text(
              word.word,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text('${word.meaning}\n例：${word.example}'),
            isThreeLine: true,
            trailing: IconButton(
              tooltip: '暗記カードに登録',
              icon: const Icon(Icons.style_outlined),
              onPressed: () => _addCard(word),
            ),
          ),
      ]),
    );
  }
}

/// English dictionary over the built-in word list, with TTS playback
/// and flashcard registration.
class EnglishDictScreen extends ConsumerStatefulWidget {
  const EnglishDictScreen({super.key, this.onAddCard});
  final void Function(Flashcard card)? onAddCard;
  @override
  ConsumerState<EnglishDictScreen> createState() => _EnglishDictScreenState();
}

class _EnglishDictScreenState extends ConsumerState<EnglishDictScreen> {
  String _query = '';

  Future<void> _speak(String word) async {
    final ok = await speakEnglish(word);
    if (!ok && mounted) {
      _snack(context, 'この端末では英語の音声合成が利用できません');
    }
  }

  void _addCard((String, String) entry) {
    final card = Flashcard(
      front: entry.$1,
      back: entry.$2,
      subject: '英語',
      deck: '英単語',
    );
    if (widget.onAddCard != null) {
      widget.onAddCard!(card);
    } else {
      final lib = ref.read(libraryProvider);
      if (lib != null &&
          lib.cards.any((c) => c.front == card.front && c.deck == '英単語')) {
        _snack(context, '${entry.$1} は登録済みです');
        return;
      }
      ref.read(libraryProvider.notifier).mutate((lib) {
        lib.cards.add(card);
        if (!lib.cardSubjects.contains('英語')) lib.cardSubjects.add('英語');
      });
    }
    _snack(context, '暗記カードに登録しました: ${entry.$1}');
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.toLowerCase();
    final results = ttsWordList
        .where(
          (e) =>
              q.isEmpty ||
              e.$1.toLowerCase().contains(q) ||
              e.$2.contains(_query),
        )
        .toList();
    return _ToolScaffold(
      title: '英単語辞書',
      child: _page([
        const Text('内蔵単語リストの検索・発音（読み上げ）・暗記カード登録ができます。'),
        const SizedBox(height: 10),
        TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: '英単語・意味で検索',
            border: OutlineInputBorder(),
            isDense: true,
          ),
          onChanged: (v) => setState(() => _query = v.trim()),
        ),
        const SizedBox(height: 8),
        if (results.isEmpty)
          const Text('内蔵リストに見つかりませんでした。読み上げ画面で自由な英文を読み上げられます。'),
        for (final entry in results)
          ListTile(
            title: Text(
              entry.$1,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(entry.$2),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: '発音を聞く',
                  icon: const Icon(Icons.volume_up_outlined),
                  onPressed: () => _speak(entry.$1),
                ),
                IconButton(
                  tooltip: '暗記カードに登録',
                  icon: const Icon(Icons.style_outlined),
                  onPressed: () => _addCard(entry),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          icon: const Icon(Icons.record_voice_over_outlined),
          label: const Text('英文の読み上げ・ディクテーションを開く'),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const TtsScreen()),
          ),
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Diagram screens
// ---------------------------------------------------------------------------

class SheetToolScreen extends StatefulWidget {
  const SheetToolScreen({super.key, this.onInsert, this.initialData});
  final SubjectInsertCallback? onInsert;
  final Map<String, dynamic>? initialData;
  @override
  State<SheetToolScreen> createState() => _SheetToolScreenState();
}

class _SheetToolScreenState extends State<SheetToolScreen> {
  static const int _cols = 6;
  static const int _rows = 10;
  final List<List<TextEditingController>> _cells = [];

  @override
  void initState() {
    super.initState();
    final initial = parseSheetCells(widget.initialData ?? const {});
    final defaults = initial.isNotEmpty
        ? initial
        : const [
            ['科目', '点数', '', '', '', ''],
            ['国語', '80', '', '', '', ''],
            ['数学', '65', '', '', '', ''],
            ['英語', '92', '', '', '', ''],
            ['合計', '=SUM(B2:B4)', '', '', '', ''],
            ['平均', '=AVERAGE(B2:B4)', '', '', '', ''],
          ];
    for (var r = 0; r < _rows; r++) {
      _cells.add([
        for (var c = 0; c < _cols; c++)
          TextEditingController(
            text: r < defaults.length && c < defaults[r].length
                ? defaults[r][c]
                : '',
          ),
      ]);
    }
  }

  @override
  void dispose() {
    for (final row in _cells) {
      for (final c in row) {
        c.dispose();
      }
    }
    super.dispose();
  }

  List<List<String>> get _rawCells => [
    for (final row in _cells) [for (final c in row) c.text],
  ];

  @override
  Widget build(BuildContext context) {
    final display = evaluateSheet(_rawCells);
    return _ToolScaffold(
      title: '表計算',
      onInsert: widget.onInsert == null
          ? null
          : () => widget.onInsert!('sheet', sheetObjectData(_rawCells)),
      child: _page([
        const Text(
          'セルに数値・文字・式を入力できます。式は =SUM(B2:B4)、=AVERAGE(B2:B4)、'
          '=A1+B1*2 のように書きます（MAX/MIN/COUNT も使えます）。',
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(
            border: TableBorder.all(color: Colors.black26),
            defaultColumnWidth: const FixedColumnWidth(104),
            children: [
              TableRow(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                ),
                children: [
                  const _TableCell(''),
                  for (var c = 0; c < _cols; c++)
                    _TableCell(cellName(c, 0).replaceAll('1', ''), bold: true),
                ],
              ),
              for (var r = 0; r < _rows; r++)
                TableRow(
                  children: [
                    _TableCell('${r + 1}', bold: true),
                    for (var c = 0; c < _cols; c++)
                      Padding(
                        padding: const EdgeInsets.all(2),
                        child: TextField(
                          controller: _cells[r][c],
                          decoration: InputDecoration(
                            isDense: true,
                            border: InputBorder.none,
                            hintText: display[r][c] == _cells[r][c].text
                                ? null
                                : display[r][c],
                          ),
                          style: const TextStyle(fontSize: 14),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
        _section('計算結果プレビュー'),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(
            border: TableBorder.all(color: Colors.black26),
            defaultColumnWidth: const FixedColumnWidth(104),
            children: [
              for (final row in display)
                TableRow(
                  children: [
                    for (final cell in row)
                      Padding(
                        padding: const EdgeInsets.all(6),
                        child: Text(cell),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ]),
    );
  }
}

class FlowchartScreen extends StatefulWidget {
  const FlowchartScreen({super.key, this.onInsert, this.initialData});
  final SubjectInsertCallback? onInsert;
  final Map<String, dynamic>? initialData;
  @override
  State<FlowchartScreen> createState() => _FlowchartScreenState();
}

class _FlowchartScreenState extends State<FlowchartScreen> {
  final List<({String text, String shape})> _nodes = [];
  final List<(int, int)> _edges = [];
  final _text = TextEditingController();
  String _shape = 'rect';
  int? _from;
  int? _to;

  @override
  void initState() {
    super.initState();
    final nodes = _mapList(widget.initialData?['nodes']);
    if (nodes.isNotEmpty) {
      _nodes.addAll([
        for (final m in nodes)
          (text: '${m['text'] ?? ''}', shape: '${m['shape'] ?? 'rect'}'),
      ]);
      if (widget.initialData?['edges'] is List) {
        for (final e in widget.initialData!['edges'] as List) {
          if (e is List && e.length >= 2) {
            _edges.add((_numOf(e[0], 0).toInt(), _numOf(e[1], 0).toInt()));
          }
        }
      }
    } else {
      _nodes.addAll(const [
        (text: '開始', shape: 'ellipse'),
        (text: 'データを入力', shape: 'rect'),
        (text: '条件を満たす？', shape: 'diamond'),
        (text: '処理を実行', shape: 'rect'),
        (text: '終了', shape: 'ellipse'),
      ]);
      _edges.addAll(const [(0, 1), (1, 2), (2, 3), (3, 4)]);
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget nodeDropdown(
      String label,
      int? value,
      ValueChanged<int?> onChanged,
    ) {
      return DropdownButtonFormField<int>(
        initialValue: value,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
        items: [
          for (var i = 0; i < _nodes.length; i++)
            DropdownMenuItem(value: i, child: Text(_nodes[i].text)),
        ],
        onChanged: onChanged,
      );
    }

    return _ToolScaffold(
      title: 'フローチャート',
      onInsert: widget.onInsert == null
          ? null
          : () => widget.onInsert!('flowchart', {
              'title': 'フローチャート',
              'nodes': [
                for (final n in _nodes) {'text': n.text, 'shape': n.shape},
              ],
              'edges': [
                for (final e in _edges) [e.$1, e.$2],
              ],
            }),
      child: _page([
        const Text('ノード（処理・判断・開始終了）と矢印を追加して流れ図を描きます。'),
        _canvasCard(
          CustomPaint(
            painter: NodeDiagramPainter(
              labels: [for (final n in _nodes) n.text],
              positions: [
                for (var i = 0; i < _nodes.length; i++)
                  Offset(
                    0.5,
                    _nodes.length == 1
                        ? 0.5
                        : 0.1 + 0.8 * i / (_nodes.length - 1),
                  ),
              ],
              edges: _edges,
              shapes: [for (final n in _nodes) n.shape],
              textColor: Theme.of(context).colorScheme.onSurface,
            ),
            size: Size.infinite,
          ),
          height: math.max(300, _nodes.length * 76.0),
        ),
        _section('ノードを追加'),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _text,
                decoration: const InputDecoration(
                  labelText: 'ノードの文字',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton(
              onPressed: () {
                final text = _text.text.trim();
                if (text.isEmpty) return;
                setState(() {
                  if (_nodes.isNotEmpty) {
                    _edges.add((_nodes.length - 1, _nodes.length));
                  }
                  _nodes.add((text: text, shape: _shape));
                  _text.clear();
                });
              },
              child: const Text('追加'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _choiceRow(
          const [
            ('rect', '処理（四角）'),
            ('diamond', '判断（ひし形）'),
            ('ellipse', '開始・終了（楕円）'),
          ],
          _shape,
          (v) => setState(() => _shape = v),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < _nodes.length; i++)
              InputChip(
                label: Text(_nodes[i].text),
                onDeleted: () => setState(() {
                  _nodes.removeAt(i);
                  _edges.removeWhere((e) => e.$1 == i || e.$2 == i);
                  for (var j = 0; j < _edges.length; j++) {
                    final e = _edges[j];
                    _edges[j] = (
                      e.$1 > i ? e.$1 - 1 : e.$1,
                      e.$2 > i ? e.$2 - 1 : e.$2,
                    );
                  }
                  _from = null;
                  _to = null;
                }),
              ),
          ],
        ),
        _section('矢印を追加'),
        Row(
          children: [
            Expanded(
              child: nodeDropdown(
                '始点',
                _from,
                (v) => setState(() => _from = v),
              ),
            ),
            const Icon(Icons.arrow_forward),
            Expanded(
              child: nodeDropdown('終点', _to, (v) => setState(() => _to = v)),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: _from == null || _to == null || _from == _to
                  ? null
                  : () => setState(() => _edges.add((_from!, _to!))),
              child: const Text('追加'),
            ),
          ],
        ),
        for (var i = 0; i < _edges.length; i++)
          ListTile(
            dense: true,
            title: Text(
              '${_nodes[_edges[i].$1].text} → ${_nodes[_edges[i].$2].text}',
            ),
            trailing: IconButton(
              tooltip: '矢印を削除',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => setState(() => _edges.removeAt(i)),
            ),
          ),
      ]),
    );
  }
}

class MindMapScreen extends StatefulWidget {
  const MindMapScreen({super.key, this.onInsert, this.initialData});
  final SubjectInsertCallback? onInsert;
  final Map<String, dynamic>? initialData;
  @override
  State<MindMapScreen> createState() => _MindMapScreenState();
}

class _MindMapScreenState extends State<MindMapScreen> {
  late final TextEditingController _center;
  final List<({String text, List<String> children})> _branches = [];
  final _branchText = TextEditingController();
  int? _selectedBranch;

  @override
  void initState() {
    super.initState();
    _center = TextEditingController(
      text: '${widget.initialData?['center'] ?? '日本史'}',
    );
    final branches = _mapList(widget.initialData?['branches']);
    if (branches.isNotEmpty) {
      _branches.addAll([
        for (final m in branches)
          (text: '${m['text'] ?? ''}', children: _strList(m['children'])),
      ]);
    } else {
      _branches.addAll([
        (text: '古代', children: ['大化の改新', '平城京']),
        (text: '中世', children: ['鎌倉幕府', '室町幕府']),
        (text: '近世', children: ['江戸幕府', '鎖国']),
        (text: '近代', children: ['明治維新', '日清戦争']),
      ]);
    }
  }

  @override
  void dispose() {
    _center.dispose();
    _branchText.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final labels = [_center.text.isEmpty ? '中心' : _center.text];
    final edges = <(int, int)>[];
    for (final b in _branches) {
      final branchIndex = labels.length;
      labels.add(b.text);
      edges.add((0, branchIndex));
      for (final child in b.children) {
        labels.add(child);
        edges.add((branchIndex, labels.length - 1));
      }
    }
    return _ToolScaffold(
      title: 'マインドマップ',
      onInsert: widget.onInsert == null
          ? null
          : () => widget.onInsert!('mindmap', {
              'title': 'マインドマップ',
              'center': _center.text,
              'branches': [
                for (final b in _branches)
                  {'text': b.text, 'children': b.children},
              ],
            }),
      child: _page([
        const Text('中心テーマから枝（ブランチ）と子項目を広げて整理します。'),
        _canvasCard(
          CustomPaint(
            painter: NodeDiagramPainter(
              labels: labels,
              positions: [
                const Offset(0.5, 0.5),
                ...circlePositions(labels.length - 1, radius: 0.38),
              ],
              edges: edges,
              textColor: Theme.of(context).colorScheme.onSurface,
            ),
            size: Size.infinite,
          ),
          height: 380,
        ),
        _section('中心テーマ'),
        TextField(
          controller: _center,
          decoration: const InputDecoration(
            labelText: '中心テーマ',
            border: OutlineInputBorder(),
            isDense: true,
          ),
          onChanged: (_) => setState(() {}),
        ),
        _section('枝・子項目を追加'),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _branchText,
                decoration: const InputDecoration(
                  labelText: '追加する項目',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton(
              onPressed: () {
                final text = _branchText.text.trim();
                if (text.isEmpty) return;
                setState(() {
                  if (_selectedBranch == null) {
                    _branches.add((text: text, children: []));
                  } else {
                    _branches[_selectedBranch!].children.add(text);
                  }
                  _branchText.clear();
                });
              },
              child: Text(_selectedBranch == null ? '枝を追加' : '子項目を追加'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: const Text('中心に枝を追加'),
              selected: _selectedBranch == null,
              onSelected: (_) => setState(() => _selectedBranch = null),
            ),
            for (var i = 0; i < _branches.length; i++)
              ChoiceChip(
                label: Text('「${_branches[i].text}」に子項目'),
                selected: _selectedBranch == i,
                onSelected: (_) => setState(() => _selectedBranch = i),
              ),
          ],
        ),
        _section('枝の一覧'),
        for (var i = 0; i < _branches.length; i++)
          ListTile(
            dense: true,
            title: Text(_branches[i].text),
            subtitle: Text(
              _branches[i].children.isEmpty
                  ? '子項目なし'
                  : _branches[i].children.join('、'),
            ),
            trailing: IconButton(
              tooltip: '枝を削除',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => setState(() {
                _branches.removeAt(i);
                _selectedBranch = null;
              }),
            ),
          ),
      ]),
    );
  }
}

class TruthTableScreen extends StatefulWidget {
  const TruthTableScreen({super.key, this.onInsert, this.initialData});
  final SubjectInsertCallback? onInsert;
  final Map<String, dynamic>? initialData;
  @override
  State<TruthTableScreen> createState() => _TruthTableScreenState();
}

class _TruthTableScreenState extends State<TruthTableScreen> {
  late final TextEditingController _expr;

  @override
  void initState() {
    super.initState();
    _expr = TextEditingController(
      text: '${widget.initialData?['expr'] ?? 'A & !B'}',
    );
  }

  @override
  void dispose() {
    _expr.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    TruthTableResult? result;
    String? error;
    try {
      result = evaluateTruthTable(_expr.text);
    } on FormatException catch (e) {
      error = e.message;
    }
    final allTrue = result != null && result.results.every((r) => r);
    final allFalse = result != null && result.results.every((r) => !r);
    return _ToolScaffold(
      title: '真理値表',
      onInsert: widget.onInsert == null || result == null
          ? null
          : () => widget.onInsert!('truthtable', {
              'title': '真理値表',
              'expr': _expr.text.trim(),
            }),
      child: _page([
        const Text(
          '論理式を入力すると真理値表を生成します。演算子: !（否定）&（AND）|（OR）'
          '^（XOR）->（含意）<->（同値）、括弧も使えます。',
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _expr,
          decoration: const InputDecoration(
            labelText: '論理式（例：A & !B、(A -> B) & A）',
            border: OutlineInputBorder(),
          ),
          onChanged: (_) => setState(() {}),
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final example in const [
              'A & B',
              'A | B',
              'A -> B',
              '!(A & B)',
              '(A -> B) & A',
              'A <-> !A',
            ])
              ActionChip(
                label: Text(example),
                onPressed: () => setState(() => _expr.text = example),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (error != null)
          _resultCard(error)
        else if (result != null) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Table(
              border: TableBorder.all(color: Colors.black38),
              defaultColumnWidth: const FixedColumnWidth(64),
              children: [
                TableRow(
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest,
                  ),
                  children: [
                    for (final v in result.variables) _TableCell(v, bold: true),
                    _TableCell(_expr.text.trim(), bold: true),
                  ],
                ),
                for (var i = 0; i < result.rows.length; i++)
                  TableRow(
                    children: [
                      for (final v in result.rows[i]) _TableCell(v ? '1' : '0'),
                      _TableCell(result.results[i] ? '1' : '0', bold: true),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _resultCard(
            allTrue
                ? '常に真です（恒真式・トートロジー）'
                : allFalse
                ? '常に偽です（矛盾式）'
                : '真になる組み合わせ: '
                      '${result.results.where((r) => r).length} / ${result.results.length} 通り',
          ),
        ],
      ]),
    );
  }
}

class PopulationPyramidScreen extends StatefulWidget {
  const PopulationPyramidScreen({super.key, this.onInsert, this.initialData});
  final SubjectInsertCallback? onInsert;
  final Map<String, dynamic>? initialData;
  @override
  State<PopulationPyramidScreen> createState() =>
      _PopulationPyramidScreenState();
}

class _PopulationPyramidScreenState extends State<PopulationPyramidScreen> {
  late final TextEditingController _input;

  @override
  void initState() {
    super.initState();
    final rows = _mapList(widget.initialData?['rows']);
    _input = TextEditingController(
      text: rows.isNotEmpty
          ? rows
                .map(
                  (m) =>
                      '${m['label']}, ${fmtNum(_numOf(m['male'], 0))}, '
                      '${fmtNum(_numOf(m['female'], 0))}',
                )
                .join('\n')
          : '80歳以上, 12, 22\n'
                '65-79歳, 55, 62\n'
                '50-64歳, 68, 70\n'
                '35-49歳, 72, 71\n'
                '20-34歳, 58, 56\n'
                '0-19歳, 62, 59',
    );
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  List<({String label, double male, double female})> _parse() {
    final rows = <({String label, double male, double female})>[];
    for (final line in _input.text.split('\n')) {
      final parts = line.split(',').map((e) => e.trim()).toList();
      if (parts.length != 3) continue;
      final male = parseNumText(parts[1]);
      final female = parseNumText(parts[2]);
      if (male == null || female == null) continue;
      rows.add((label: parts[0], male: male, female: female));
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final rows = _parse();
    final totalMale = rows.fold(0.0, (a, r) => a + r.male);
    final totalFemale = rows.fold(0.0, (a, r) => a + r.female);
    return _ToolScaffold(
      title: '人口ピラミッド',
      onInsert: widget.onInsert == null || rows.isEmpty
          ? null
          : () => widget.onInsert!('pyramid', {
              'title': '人口ピラミッド',
              'rows': [
                for (final r in rows)
                  {'label': r.label, 'male': r.male, 'female': r.female},
              ],
            }),
      child: _page([
        const Text('1行に「年齢層, 男性, 女性」の形で入力してください（上の行ほど高齢層）。'),
        const SizedBox(height: 10),
        TextField(
          controller: _input,
          maxLines: 7,
          decoration: const InputDecoration(
            labelText: 'データ',
            border: OutlineInputBorder(),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        if (rows.isEmpty)
          _resultCard('データを「年齢層, 男性, 女性」の形で入力してください')
        else ...[
          _canvasCard(
            CustomPaint(
              painter: PyramidPainter(
                rows,
                textColor: Theme.of(context).colorScheme.onSurface,
              ),
              size: Size.infinite,
            ),
            height: math.max(240, rows.length * 44.0 + 40),
          ),
          const SizedBox(height: 12),
          _resultCard(
            '男性合計: ${fmtNum(totalMale)}、女性合計: ${fmtNum(totalFemale)}、'
            '総人口: ${fmtNum(totalMale + totalFemale)}\n'
            '性比（女性100人あたりの男性）: '
            '${totalFemale == 0 ? '—' : fmtNum(totalMale / totalFemale * 100)}',
          ),
        ],
      ]),
    );
  }
}

class SupplyDemandScreen extends StatefulWidget {
  const SupplyDemandScreen({super.key, this.onInsert, this.initialData});
  final SubjectInsertCallback? onInsert;
  final Map<String, dynamic>? initialData;
  @override
  State<SupplyDemandScreen> createState() => _SupplyDemandScreenState();
}

class _SupplyDemandScreenState extends State<SupplyDemandScreen> {
  late double _demandIntercept, _demandSlope, _supplyIntercept, _supplySlope;

  @override
  void initState() {
    super.initState();
    final d = widget.initialData;
    _demandIntercept = _numOf(d?['demandIntercept'], 100);
    _demandSlope = _numOf(d?['demandSlope'], 2);
    _supplyIntercept = _numOf(d?['supplyIntercept'], 20);
    _supplySlope = _numOf(d?['supplySlope'], 2);
  }

  Widget _slider(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged,
  ) {
    return Row(
      children: [
        SizedBox(width: 190, child: Text('$label: ${fmtNum(value)}')),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: (v) => setState(() => onChanged(v)),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final eq = supplyDemandEquilibrium(
      demandIntercept: _demandIntercept,
      demandSlope: _demandSlope,
      supplyIntercept: _supplyIntercept,
      supplySlope: _supplySlope,
    );
    return _ToolScaffold(
      title: '需要・供給曲線',
      onInsert: widget.onInsert == null
          ? null
          : () => widget.onInsert!('supplydemand', {
              'title': '需要・供給曲線',
              'demandIntercept': _demandIntercept,
              'demandSlope': _demandSlope,
              'supplyIntercept': _supplyIntercept,
              'supplySlope': _supplySlope,
            }),
      child: _page([
        Text(
          '需要曲線 P = ${fmtNum(_demandIntercept)} − ${fmtNum(_demandSlope)}Q、'
          '供給曲線 P = ${fmtNum(_supplyIntercept)} + ${fmtNum(_supplySlope)}Q',
        ),
        _canvasCard(
          CustomPaint(
            painter: SupplyDemandPainter(
              demandIntercept: _demandIntercept,
              demandSlope: _demandSlope,
              supplyIntercept: _supplyIntercept,
              supplySlope: _supplySlope,
              textColor: Theme.of(context).colorScheme.onSurface,
            ),
            size: Size.infinite,
          ),
          height: 320,
        ),
        const SizedBox(height: 8),
        _slider(
          '需要の切片 a',
          _demandIntercept,
          40,
          200,
          (v) => _demandIntercept = v,
        ),
        _slider('需要の傾き b', _demandSlope, 0.2, 5, (v) => _demandSlope = v),
        _slider(
          '供給の切片 c',
          _supplyIntercept,
          0,
          80,
          (v) => _supplyIntercept = v,
        ),
        _slider('供給の傾き d', _supplySlope, 0.2, 5, (v) => _supplySlope = v),
        const SizedBox(height: 12),
        _resultCard(
          eq.quantity <= 0
              ? 'この条件では均衡数量が正になりません（需要の切片を上げるか供給の切片を下げてください）'
              : '均衡価格 P = ${fmtNum(eq.price)}、均衡数量 Q = ${fmtNum(eq.quantity)}\n'
                    '消費者余剰 = ½(${fmtNum(_demandIntercept)}−${fmtNum(eq.price)})×'
                    '${fmtNum(eq.quantity)} = ${fmtNum(eq.consumerSurplus)}\n'
                    '生産者余剰 = ½(${fmtNum(eq.price)}−${fmtNum(_supplyIntercept)})×'
                    '${fmtNum(eq.quantity)} = ${fmtNum(eq.producerSurplus)}',
        ),
      ]),
    );
  }
}
