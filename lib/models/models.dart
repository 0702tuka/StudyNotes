import 'dart:math' as math;

import '../manuscript/manuscript.dart';

export '../manuscript/manuscript.dart';

/// StudyNotes domain models. Pure Dart (no Flutter imports) so the ink engine
/// and persistence layer can be unit-tested without a widget tree.

String newId() {
  final r = math.Random.secure();
  final t = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  final s = List.generate(8, (_) => r.nextInt(36).toRadixString(36)).join();
  return '$t$s';
}

/// Paper templates grouped by school subject. [category] drives the
/// subject-folded picker; labels are shown in the UI.
enum PaperTemplate {
  // 共通
  blank('無地', '共通'),
  lined('横罫線', '共通'),
  verticalLines('縦罫線', '共通'),
  grid('方眼', '共通'),
  dots('ドット', '共通'),
  cornell('コーネル式', '共通'),
  splitLR('左右分割', '共通'),
  // 数学
  coordinate('座標平面', '数学'),
  numberLine('数直線', '数学'),
  arithmetic('筆算用紙', '数学'),
  calculation('計算用紙', '数学'),
  geometryGrid('幾何学用方眼', '数学'),
  triangleGrid('三角方眼', '数学'),
  polar('極座標', '数学'),
  // 国語
  manuscript('原稿用紙', '国語'),
  kanjiPractice('漢字練習帳', '国語'),
  verticalWriting('縦書き用紙', '国語'),
  composition('作文用紙', '国語'),
  classicalTranslation('古文・現代語訳用紙', '国語'),
  // 英語
  english('4線罫線', '英語'),
  flashcard('単語帳', '英語'),
  englishTranslation('英文・和訳用紙', '英語'),
  englishGrammar('英文法ノート', '英語'),
  // 理科
  experiment('実験記録', '理科'),
  observation('観察記録', '理科'),
  graphPaper('グラフ用紙', '理科'),
  chemistry('化学反応式記入用紙', '理科'),
  // 地理
  worldMap('世界白地図', '地理'),
  japanMap('日本白地図', '地理'),
  climograph('雨温図', '地理'),
  statistics('統計記入用紙', '地理'),
  // 歴史
  timeline('年表', '歴史'),
  compareTimeline('比較年表', '歴史'),
  historyOrganize('出来事整理用紙', '歴史'),
  // 音楽
  staff('五線譜', '音楽'),
  grandStaff('大譜表', '音楽'),
  tabStaff('TAB譜', '音楽'),
  chordSheet('コード記入用紙', '音楽'),
  // 美術・技術
  sketch('スケッチ用紙', '美術・技術'),
  drafting('製図用紙', '美術・技術'),
  perspective('透視図法ガイド', '美術・技術'),
  isometric('アイソメトリック方眼', '美術・技術'),
  // 学習管理
  timetable('時間割', '学習管理'),
  planner('学習計画表', '学習管理'),
  testRange('テスト範囲', '学習管理'),
  mistakeNote('間違いノート', '学習管理'),
  checklist('チェックリスト', '学習管理');

  const PaperTemplate(this.label, this.category);
  final String label;
  final String category;
  static PaperTemplate fromName(String? n) => PaperTemplate.values.firstWhere(
    (e) => e.name == n,
    orElse: () => PaperTemplate.lined,
  );

  /// Subject categories in display order.
  static const categories = <String>[
    '共通',
    '数学',
    '国語',
    '英語',
    '理科',
    '地理',
    '歴史',
    '音楽',
    '美術・技術',
    '学習管理',
  ];

  static List<PaperTemplate> inCategory(String category) =>
      values.where((e) => e.category == category).toList();
}

enum PenType {
  ball('ボールペン'),
  fountain('万年筆'),
  pencil('鉛筆'),
  mechanical('シャープペン'),
  brush('筆ペン'),
  highlighter('蛍光ペン');

  const PenType(this.label);
  final String label;

  /// Whether stroke width follows stylus pressure.
  bool get pressureSensitive =>
      this == PenType.fountain ||
      this == PenType.brush ||
      this == PenType.pencil;

  double get opacity => switch (this) {
    PenType.pencil => 0.72,
    PenType.mechanical => 0.92,
    PenType.highlighter => 0.34,
    _ => 1.0,
  };

  double get widthMultiplier => switch (this) {
    PenType.highlighter => 4.6,
    // Mechanical pencil: much finer than the grainy pencil.
    PenType.mechanical => 0.55,
    PenType.brush => 1.35,
    _ => 1.0,
  };

  static PenType fromName(String? n) =>
      PenType.values.firstWhere((e) => e.name == n, orElse: () => PenType.ball);
}

class InkPoint {
  const InkPoint(
    this.x,
    this.y, {
    this.pressure = 0.5,
    this.tilt = 0,
    this.t = 0,
  });
  final double x;
  final double y;

  /// Normalized 0..1 (0.5 when the device reports no pressure).
  final double pressure;

  /// Tilt in radians, 0 when unavailable.
  final double tilt;

  /// Milliseconds since stroke start.
  final int t;

  Map<String, dynamic> toJson() => {
    'x': _r(x),
    'y': _r(y),
    if (pressure != 0.5) 'p': _r(pressure),
    if (tilt != 0) 'ti': _r(tilt),
    if (t != 0) 't': t,
  };

  factory InkPoint.fromJson(Map<String, dynamic> j) => InkPoint(
    (j['x'] as num).toDouble(),
    (j['y'] as num).toDouble(),
    pressure: (j['p'] as num?)?.toDouble() ?? 0.5,
    tilt: (j['ti'] as num?)?.toDouble() ?? 0,
    t: (j['t'] as num?)?.toInt() ?? 0,
  );

  double distanceTo(InkPoint o) {
    final dx = x - o.x, dy = y - o.y;
    return math.sqrt(dx * dx + dy * dy);
  }
}

double _r(double v) => (v * 100).round() / 100;

class Stroke {
  Stroke({
    String? id,
    required this.pen,
    required this.colorValue,
    required this.width,
    required this.points,
    this.shape = false,
    this.recordingId,
    this.recordingOffsetMs,
  }) : id = id ?? newId();

  final String id;
  final PenType pen;
  final int colorValue;
  final double width;
  final List<InkPoint> points;

  /// True for shape-tool / recognized-shape strokes: rendered with
  /// straight segments so corners stay sharp instead of being rounded
  /// by the freehand curve interpolation.
  final bool shape;

  /// Recording sync: id of the recording that was running when this
  /// stroke was drawn, and elapsed ms at stroke start.
  final String? recordingId;
  final int? recordingOffsetMs;

  ({double left, double top, double right, double bottom}) get bounds {
    var l = double.infinity, t = double.infinity;
    var r = -double.infinity, b = -double.infinity;
    for (final p in points) {
      l = math.min(l, p.x);
      t = math.min(t, p.y);
      r = math.max(r, p.x);
      b = math.max(b, p.y);
    }
    if (points.isEmpty) return (left: 0, top: 0, right: 0, bottom: 0);
    return (left: l, top: t, right: r, bottom: b);
  }

  /// Distance from [p] to the nearest segment of this stroke.
  double distanceToPoint(InkPoint p) {
    if (points.isEmpty) return double.infinity;
    if (points.length == 1) return points.first.distanceTo(p);
    var best = double.infinity;
    for (var i = 0; i < points.length - 1; i++) {
      best = math.min(best, segmentDistance(p, points[i], points[i + 1]));
    }
    return best;
  }

  static double segmentDistance(InkPoint p, InkPoint a, InkPoint b) {
    final dx = b.x - a.x, dy = b.y - a.y;
    final len2 = dx * dx + dy * dy;
    var t = len2 == 0 ? 0.0 : ((p.x - a.x) * dx + (p.y - a.y) * dy) / len2;
    t = t.clamp(0.0, 1.0);
    final cx = a.x + t * dx, cy = a.y + t * dy;
    final ddx = p.x - cx, ddy = p.y - cy;
    return math.sqrt(ddx * ddx + ddy * ddy);
  }

  Stroke copyWithPoints(List<InkPoint> pts) => Stroke(
    pen: pen,
    colorValue: colorValue,
    width: width,
    points: pts,
    shape: shape,
    recordingId: recordingId,
    recordingOffsetMs: recordingOffsetMs,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'pen': pen.name,
    'color': colorValue,
    'width': width,
    if (shape) 'shape': true,
    if (recordingId != null) 'recId': recordingId,
    if (recordingOffsetMs != null) 'recMs': recordingOffsetMs,
    'points': points.map((p) => p.toJson()).toList(),
  };

  factory Stroke.fromJson(Map<String, dynamic> j) => Stroke(
    id: j['id'] as String?,
    pen: PenType.fromName(j['pen'] as String?),
    colorValue: (j['color'] as num).toInt(),
    width: (j['width'] as num).toDouble(),
    shape: j['shape'] as bool? ?? false,
    recordingId: j['recId'] as String?,
    recordingOffsetMs: (j['recMs'] as num?)?.toInt(),
    points: (j['points'] as List)
        .map((e) => InkPoint.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
  );
}

class TextItem {
  TextItem({
    String? id,
    required this.x,
    required this.y,
    required this.text,
    this.size = 20,
    this.colorValue = 0xFF1A1A2E,
    this.bold = false,
    this.erasable = true,
    this.fontFamily,
    this.italic = false,
    this.underline = false,
    this.align = 'left',
    this.bullet = 'none',
    this.math = false,
  }) : id = id ?? newId();
  final String id;
  double x, y;
  String text;
  double size;
  int colorValue;
  bool bold;

  /// Whether the eraser tools can delete this text box (long-press menu
  /// toggles it; protected texts survive erasing).
  bool erasable;

  /// Font key from the editor's font list (null = standard). Stored as a
  /// key, not a platform font name, so data stays portable.
  String? fontFamily;
  bool italic;
  bool underline;

  /// left | center | right
  String align;

  /// none | dot | number | check
  String bullet;

  /// Render as a simple TeX-like math expression.
  bool math;

  TextItem copy() => TextItem(
    id: id,
    x: x,
    y: y,
    text: text,
    size: size,
    colorValue: colorValue,
    bold: bold,
    erasable: erasable,
    fontFamily: fontFamily,
    italic: italic,
    underline: underline,
    align: align,
    bullet: bullet,
    math: math,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'x': x,
    'y': y,
    'text': text,
    'size': size,
    'color': colorValue,
    'bold': bold,
    'erasable': erasable,
    if (fontFamily != null) 'font': fontFamily,
    if (italic) 'italic': true,
    if (underline) 'underline': true,
    if (align != 'left') 'align': align,
    if (bullet != 'none') 'bullet': bullet,
    if (math) 'math': true,
  };
  factory TextItem.fromJson(Map<String, dynamic> j) => TextItem(
    id: j['id'] as String?,
    x: (j['x'] as num).toDouble(),
    y: (j['y'] as num).toDouble(),
    text: j['text'] as String? ?? '',
    size: (j['size'] as num?)?.toDouble() ?? 20,
    colorValue: (j['color'] as num?)?.toInt() ?? 0xFF1A1A2E,
    bold: j['bold'] as bool? ?? false,
    erasable: j['erasable'] as bool? ?? true,
    fontFamily: j['font'] as String?,
    italic: j['italic'] as bool? ?? false,
    underline: j['underline'] as bool? ?? false,
    align: j['align'] as String? ?? 'left',
    bullet: j['bullet'] as String? ?? 'none',
    math: j['math'] as bool? ?? false,
  );
}

class ImageItem {
  ImageItem({
    String? id,
    required this.path,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.rotation = 0,
    this.opacity = 1,
    this.cropLeft = 0,
    this.cropTop = 0,
    this.cropRight = 0,
    this.cropBottom = 0,
  }) : id = id ?? newId();
  final String id;
  final String path;
  double x, y, width, height, rotation, opacity;

  /// Crop fractions (0..0.9) trimmed from each edge of the source image.
  double cropLeft, cropTop, cropRight, cropBottom;

  Map<String, dynamic> toJson() => {
    'id': id,
    'path': path,
    'x': x,
    'y': y,
    'w': width,
    'h': height,
    'rot': rotation,
    'op': opacity,
    if (cropLeft != 0) 'cL': cropLeft,
    if (cropTop != 0) 'cT': cropTop,
    if (cropRight != 0) 'cR': cropRight,
    if (cropBottom != 0) 'cB': cropBottom,
  };
  factory ImageItem.fromJson(Map<String, dynamic> j) => ImageItem(
    id: j['id'] as String?,
    path: j['path'] as String,
    x: (j['x'] as num).toDouble(),
    y: (j['y'] as num).toDouble(),
    width: (j['w'] as num).toDouble(),
    height: (j['h'] as num).toDouble(),
    rotation: (j['rot'] as num?)?.toDouble() ?? 0,
    opacity: (j['op'] as num?)?.toDouble() ?? 1,
    cropLeft: (j['cL'] as num?)?.toDouble() ?? 0,
    cropTop: (j['cT'] as num?)?.toDouble() ?? 0,
    cropRight: (j['cR'] as num?)?.toDouble() ?? 0,
    cropBottom: (j['cB'] as num?)?.toDouble() ?? 0,
  );
}

/// A marker mask rectangle for memorization: in red-sheet (暗記) mode the
/// area is covered until tapped. Works over PDF/images too.
class MaskRect {
  MaskRect({
    String? id,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.colorValue = 0xFFF2C94C,
  }) : id = id ?? newId();
  final String id;
  double x, y, width, height;
  int colorValue;
  Map<String, dynamic> toJson() => {
    'id': id,
    'x': x,
    'y': y,
    'w': width,
    'h': height,
    'color': colorValue,
  };
  factory MaskRect.fromJson(Map<String, dynamic> j) => MaskRect(
    id: j['id'] as String?,
    x: (j['x'] as num?)?.toDouble() ?? 0,
    y: (j['y'] as num?)?.toDouble() ?? 0,
    width: (j['w'] as num?)?.toDouble() ?? 100,
    height: (j['h'] as num?)?.toDouble() ?? 40,
    colorValue: (j['color'] as num?)?.toInt() ?? 0xFFF2C94C,
  );
}

/// User-registered paper template from an image or a PDF (first page).
class CustomTemplate {
  CustomTemplate({
    String? id,
    required this.name,
    required this.path,
    this.isPdf = false,
  }) : id = id ?? newId();
  final String id;
  String name;
  final String path;
  final bool isPdf;
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'path': path,
    'isPdf': isPdf,
  };
  factory CustomTemplate.fromJson(Map<String, dynamic> j) => CustomTemplate(
    id: j['id'] as String?,
    name: j['name'] as String? ?? 'テンプレート',
    path: j['path'] as String? ?? '',
    isPdf: j['isPdf'] as bool? ?? false,
  );
}

/// Saved pen preset (kind + color + width + opacity) for one-tap switch.
class PenPreset {
  PenPreset({
    String? id,
    required this.name,
    required this.pen,
    required this.colorValue,
    required this.width,
    this.opacity = 1,
  }) : id = id ?? newId();
  final String id;
  String name;
  PenType pen;
  int colorValue;
  double width;
  double opacity;
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'pen': pen.name,
    'color': colorValue,
    'width': width,
    'opacity': opacity,
  };
  factory PenPreset.fromJson(Map<String, dynamic> j) => PenPreset(
    id: j['id'] as String?,
    name: j['name'] as String? ?? 'ペン',
    pen: PenType.fromName(j['pen'] as String?),
    colorValue: (j['color'] as num?)?.toInt() ?? 0xFF1A1A2E,
    width: (j['width'] as num?)?.toDouble() ?? 2.5,
    opacity: (j['opacity'] as num?)?.toDouble() ?? 1,
  );
}

/// A complete, copyable paper configuration for one page. Used for the
/// note default paper, copy/paste between pages, bulk changes and
/// user-saved custom papers. Applying it never deletes ink/text/images;
/// when the size changes the caller chooses keep-position or fit-scale.
class PaperSettings {
  PaperSettings({
    this.paper = PaperTemplate.lined,
    this.paperColorValue = 0xFFFFFFFF,
    this.lineColorValue = 0xFFB9C8E8,
    this.spacing = 32,
    this.lineWidth = 1,
    this.inset = 0,
    this.width = 720,
    this.height = 1018,
    this.templateImagePath,
    this.templatePdfPath,
    this.manuscript,
  });

  PaperTemplate paper;
  int paperColorValue;
  int lineColorValue;
  double spacing;

  /// Ruling line thickness in points.
  double lineWidth;

  /// Blank margin kept around the ruling area, in points.
  double inset;
  double width;
  double height;
  String? templateImagePath;
  String? templatePdfPath;

  /// Manuscript-paper configuration (cells per line / total / mode),
  /// carried so copy/paste, defaults and new pages inherit it.
  ManuscriptSettings? manuscript;

  factory PaperSettings.fromPage(NotePage p) => PaperSettings(
    paper: p.isPdf ? p.marginPaper : p.paper,
    paperColorValue: p.paperColorValue,
    lineColorValue: p.lineColorValue,
    spacing: p.spacing,
    lineWidth: p.lineWidth,
    inset: p.paperInset,
    width: p.width,
    height: p.height,
    templateImagePath: p.templateImagePath,
    templatePdfPath: p.templatePdfPath,
    manuscript: p.manuscriptSettings?.copy(),
  );

  PaperSettings copy() => PaperSettings.fromJson(toJson());

  /// Apply to [page]. PDF pages keep their material; only the margin
  /// ruling and colors change. For plain pages, [fitContent] scales the
  /// existing ink/text/images/masks to the new size; otherwise content
  /// keeps its coordinates (page grows if needed so nothing is cut).
  void applyTo(NotePage page, {bool fitContent = false}) {
    page
      ..spacing = spacing
      ..lineWidth = lineWidth
      ..paperInset = inset
      ..paperColorValue = paperColorValue
      ..lineColorValue = lineColorValue;
    if (page.isPdf) {
      page.marginPaper = paper;
      return;
    }
    page.paper = paper;
    page.templateImagePath = templateImagePath;
    page.templatePdfPath = templatePdfPath;
    if (paper == PaperTemplate.manuscript) {
      page.manuscriptSettings =
          manuscript?.copy() ?? page.manuscriptSettings ?? ManuscriptSettings();
      page.manuscriptGroupId ??= newId();
    }
    if (width == page.width && height == page.height) return;
    if (fitContent) {
      final sx = width / page.width;
      final sy = height / page.height;
      final scaled = [
        for (final st in page.strokes)
          Stroke(
            id: st.id,
            pen: st.pen,
            colorValue: st.colorValue,
            width: st.width * (sx + sy) / 2,
            shape: st.shape,
            recordingId: st.recordingId,
            recordingOffsetMs: st.recordingOffsetMs,
            points: [
              for (final pt in st.points)
                InkPoint(
                  pt.x * sx,
                  pt.y * sy,
                  pressure: pt.pressure,
                  tilt: pt.tilt,
                  t: pt.t,
                ),
            ],
          ),
      ];
      page.strokes
        ..clear()
        ..addAll(scaled);
      for (final t in page.texts) {
        t.x *= sx;
        t.y *= sy;
        t.size *= (sx + sy) / 2;
      }
      for (final im in page.images) {
        im.x *= sx;
        im.y *= sy;
        im.width *= sx;
        im.height *= sy;
      }
      for (final m in page.masks) {
        m.x *= sx;
        m.y *= sy;
        m.width *= sx;
        m.height *= sy;
      }
      page.width = width;
      page.height = height;
    } else {
      // Keep coordinates; never shrink below existing content.
      var needW = width, needH = height;
      for (final st in page.strokes) {
        needW = math.max(needW, st.bounds.right + 20);
        needH = math.max(needH, st.bounds.bottom + 20);
      }
      for (final t in page.texts) {
        needW = math.max(needW, t.x + 120);
        needH = math.max(needH, t.y + t.size * 2);
      }
      for (final im in page.images) {
        needW = math.max(needW, im.x + im.width + 10);
        needH = math.max(needH, im.y + im.height + 10);
      }
      page.width = needW;
      page.height = needH;
    }
  }

  /// A fresh blank page with these settings.
  NotePage newPage() => NotePage(
    width: width,
    height: height,
    paper: paper,
    paperColorValue: paperColorValue,
    lineColorValue: lineColorValue,
    spacing: spacing,
    lineWidth: lineWidth,
    paperInset: inset,
    templateImagePath: templateImagePath,
    templatePdfPath: templatePdfPath,
    manuscriptSettings: paper == PaperTemplate.manuscript
        ? (manuscript?.copy() ?? ManuscriptSettings())
        : manuscript?.copy(),
    manuscriptGroupId: paper == PaperTemplate.manuscript ? newId() : null,
  );

  Map<String, dynamic> toJson() => {
    'paper': paper.name,
    'paperColor': paperColorValue,
    'lineColor': lineColorValue,
    'spacing': spacing,
    'lineWidth': lineWidth,
    'inset': inset,
    'w': width,
    'h': height,
    if (templateImagePath != null) 'tplImg': templateImagePath,
    if (templatePdfPath != null) 'tplPdf': templatePdfPath,
    if (manuscript != null) 'ms': manuscript!.toJson(),
  };

  factory PaperSettings.fromJson(Map<String, dynamic> j) => PaperSettings(
    paper: PaperTemplate.fromName(j['paper'] as String?),
    paperColorValue: (j['paperColor'] as num?)?.toInt() ?? 0xFFFFFFFF,
    lineColorValue: (j['lineColor'] as num?)?.toInt() ?? 0xFFB9C8E8,
    spacing: (j['spacing'] as num?)?.toDouble() ?? 32,
    lineWidth: (j['lineWidth'] as num?)?.toDouble() ?? 1,
    inset: (j['inset'] as num?)?.toDouble() ?? 0,
    width: (j['w'] as num?)?.toDouble() ?? 720,
    height: (j['h'] as num?)?.toDouble() ?? 1018,
    templateImagePath: j['tplImg'] as String?,
    templatePdfPath: j['tplPdf'] as String?,
    manuscript: j['ms'] is Map
        ? ManuscriptSettings.fromJson(Map<String, dynamic>.from(j['ms'] as Map))
        : null,
  );
}

/// A named paper configuration saved by the user (カスタム用紙).
class SavedPaper {
  SavedPaper({String? id, required this.name, required this.settings})
    : id = id ?? newId();
  final String id;
  String name;
  PaperSettings settings;
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'settings': settings.toJson(),
  };
  factory SavedPaper.fromJson(Map<String, dynamic> j) => SavedPaper(
    id: j['id'] as String?,
    name: j['name'] as String? ?? 'カスタム用紙',
    settings: j['settings'] is Map
        ? PaperSettings.fromJson(
            Map<String, dynamic>.from(j['settings'] as Map),
          )
        : PaperSettings(),
  );
}

/// One notebook page. When [pdfPath] is set the page is a PDF page whose
/// canvas is expanded by the four margins (StudyNotes's signature feature):
/// the original PDF is never modified; margins + ink are stored separately
/// and the whole expanded canvas scrolls/zooms as one surface.
/// Ruling-spacing presets (label, spacing in points) shared by the
/// editor paper settings and the new-note screen. Applies to lined,
/// grid, dots and the other ruled templates.
const spacingPresets = <(String, double)>[
  ('極細', 18),
  ('細い', 24),
  ('標準', 32),
  ('広い', 40),
  ('特広', 52),
  ('最大', 72),
];

class NotePage {
  NotePage({
    String? id,
    this.width = 720,
    this.height = 1018,
    this.paper = PaperTemplate.lined,
    this.paperColorValue = 0xFFFFFFFF,
    this.lineColorValue = 0xFFB9C8E8,
    this.spacing = 32,
    this.lineWidth = 1,
    this.paperInset = 0,
    this.pdfPath,
    this.pdfPageIndex,
    this.pdfWidth,
    this.pdfHeight,
    this.marginLeft = 0,
    this.marginRight = 0,
    this.marginTop = 0,
    this.marginBottom = 0,
    this.marginPaper = PaperTemplate.lined,
    List<Stroke>? strokes,
    List<TextItem>? texts,
    List<ImageItem>? images,
    List<MaskRect>? masks,
    this.bookmarked = false,
    this.pdfText = '',
    this.templateImagePath,
    this.templatePdfPath,
    this.manuscriptSettings,
    this.manuscriptText = '',
    this.manuscriptGroupId,
    this.manuscriptPageIndex = 0,
  }) : id = id ?? newId(),
       strokes = strokes ?? [],
       texts = texts ?? [],
       images = images ?? [],
       masks = masks ?? [];

  final String id;

  /// Paper size in points (default is a roomy A4 ratio, 720x1018;
  /// A4 = 595x842). Ignored for PDF pages.
  double width, height;
  PaperTemplate paper;
  int paperColorValue;
  int lineColorValue;
  double spacing;

  /// Ruling line thickness in points.
  double lineWidth;

  /// Blank margin around the ruling area, in points.
  double paperInset;

  final String? pdfPath;
  final int? pdfPageIndex;
  final double? pdfWidth;
  final double? pdfHeight;
  double marginLeft, marginRight, marginTop, marginBottom;
  PaperTemplate marginPaper;

  final List<Stroke> strokes;
  final List<TextItem> texts;
  final List<ImageItem> images;
  final List<MaskRect> masks;
  bool bookmarked;

  /// Custom template background (image file, or PDF whose first page is
  /// rendered as the background). Null for plain ruled paper.
  String? templateImagePath;
  String? templatePdfPath;

  /// Extracted PDF body text for this page (empty for plain paper pages).
  String pdfText;

  /// Manuscript-paper (原稿用紙) data. Consecutive pages sharing a
  /// [manuscriptGroupId] form one flowing composition: the full text
  /// is stored on every page of the group (kept in sync by the editor)
  /// so no single page deletion can lose it, and [manuscriptPageIndex]
  /// is this sheet's position within the flow. Handwriting strokes on
  /// the same page are untouched by text reflow.
  ManuscriptSettings? manuscriptSettings;
  String manuscriptText;
  String? manuscriptGroupId;
  int manuscriptPageIndex;

  bool get isManuscript => !isPdf && paper == PaperTemplate.manuscript;

  /// Effective manuscript settings (defaults for legacy pages).
  ManuscriptSettings get manuscript =>
      manuscriptSettings ?? ManuscriptSettings();

  bool get isPdf => pdfPath != null;

  /// Full expanded canvas size (PDF + margins, or plain paper).
  double get canvasWidth =>
      isPdf ? marginLeft + (pdfWidth ?? width) + marginRight : width;
  double get canvasHeight =>
      isPdf ? marginTop + (pdfHeight ?? height) + marginBottom : height;

  NotePage duplicate() => NotePage.fromJson(toJson(), freshId: true);

  Map<String, dynamic> toJson() => {
    'id': id,
    'w': width,
    'h': height,
    'paper': paper.name,
    'paperColor': paperColorValue,
    'lineColor': lineColorValue,
    'spacing': spacing,
    if (lineWidth != 1) 'lineWidth': lineWidth,
    if (paperInset != 0) 'paperInset': paperInset,
    if (pdfPath != null) 'pdfPath': pdfPath,
    if (pdfPageIndex != null) 'pdfPage': pdfPageIndex,
    if (pdfWidth != null) 'pdfW': pdfWidth,
    if (pdfHeight != null) 'pdfH': pdfHeight,
    'mL': marginLeft,
    'mR': marginRight,
    'mT': marginTop,
    'mB': marginBottom,
    'marginPaper': marginPaper.name,
    'strokes': strokes.map((s) => s.toJson()).toList(),
    'texts': texts.map((t) => t.toJson()).toList(),
    'images': images.map((i) => i.toJson()).toList(),
    if (masks.isNotEmpty) 'masks': masks.map((m) => m.toJson()).toList(),
    if (templateImagePath != null) 'tplImg': templateImagePath,
    if (templatePdfPath != null) 'tplPdf': templatePdfPath,
    'bookmarked': bookmarked,
    if (pdfText.isNotEmpty) 'pdfText': pdfText,
    if (manuscriptSettings != null) 'ms': manuscriptSettings!.toJson(),
    if (manuscriptText.isNotEmpty) 'msText': manuscriptText,
    if (manuscriptGroupId != null) 'msGroup': manuscriptGroupId,
    if (manuscriptPageIndex != 0) 'msIndex': manuscriptPageIndex,
  };

  factory NotePage.fromJson(Map<String, dynamic> j, {bool freshId = false}) =>
      NotePage(
        id: freshId ? null : j['id'] as String?,
        width: (j['w'] as num?)?.toDouble() ?? 595,
        height: (j['h'] as num?)?.toDouble() ?? 842,
        paper: PaperTemplate.fromName(j['paper'] as String?),
        paperColorValue: (j['paperColor'] as num?)?.toInt() ?? 0xFFFFFFFF,
        lineColorValue: (j['lineColor'] as num?)?.toInt() ?? 0xFFB9C8E8,
        spacing: (j['spacing'] as num?)?.toDouble() ?? 32,
        lineWidth: (j['lineWidth'] as num?)?.toDouble() ?? 1,
        paperInset: (j['paperInset'] as num?)?.toDouble() ?? 0,
        pdfPath: j['pdfPath'] as String?,
        pdfPageIndex: (j['pdfPage'] as num?)?.toInt(),
        pdfWidth: (j['pdfW'] as num?)?.toDouble(),
        pdfHeight: (j['pdfH'] as num?)?.toDouble(),
        marginLeft: (j['mL'] as num?)?.toDouble() ?? 0,
        marginRight: (j['mR'] as num?)?.toDouble() ?? 0,
        marginTop: (j['mT'] as num?)?.toDouble() ?? 0,
        marginBottom: (j['mB'] as num?)?.toDouble() ?? 0,
        marginPaper: PaperTemplate.fromName(j['marginPaper'] as String?),
        strokes: ((j['strokes'] as List?) ?? [])
            .map((e) => Stroke.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        texts: ((j['texts'] as List?) ?? [])
            .map((e) => TextItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        images: ((j['images'] as List?) ?? [])
            .map((e) => ImageItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        masks: ((j['masks'] as List?) ?? [])
            .map((e) => MaskRect.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        templateImagePath: j['tplImg'] as String?,
        templatePdfPath: j['tplPdf'] as String?,
        bookmarked: j['bookmarked'] as bool? ?? false,
        pdfText: j['pdfText'] as String? ?? '',
        manuscriptSettings: j['ms'] is Map
            ? ManuscriptSettings.fromJson(
                Map<String, dynamic>.from(j['ms'] as Map),
              )
            : null,
        manuscriptText: j['msText'] as String? ?? '',
        manuscriptGroupId: j['msGroup'] as String?,
        manuscriptPageIndex: (j['msIndex'] as num?)?.toInt() ?? 0,
      );
}

/// A named viewpoint on an infinite canvas.
class CanvasBookmark {
  CanvasBookmark({
    String? id,
    required this.label,
    this.x = 0,
    this.y = 0,
    this.scale = 1,
  }) : id = id ?? newId();
  final String id;
  String label;
  double x, y, scale;
  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'x': x,
    'y': y,
    'scale': scale,
  };
  factory CanvasBookmark.fromJson(Map<String, dynamic> j) => CanvasBookmark(
    id: j['id'] as String?,
    label: j['label'] as String? ?? 'ブックマーク',
    x: (j['x'] as num?)?.toDouble() ?? 0,
    y: (j['y'] as num?)?.toDouble() ?? 0,
    scale: (j['scale'] as num?)?.toDouble() ?? 1,
  );
}

class Note {
  Note({
    String? id,
    required this.title,
    this.subject = 'その他',
    this.colorValue = 0xFF4C7DD9,
    this.folderId,
    List<String>? tags,
    this.favorite = false,
    this.trashed = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    List<NotePage>? pages,
    this.sourcePdfName,
    this.locked = false,
    this.coverStyle = 'pop',
    this.defaultPaperSettings,
    this.kind = 'page',
    List<CanvasBookmark>? canvasBookmarks,
    this.gridSnap = false,
  }) : id = id ?? newId(),
       tags = tags ?? [],
       createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now(),
       pages = pages ?? [NotePage()],
       canvasBookmarks = canvasBookmarks ?? [];

  final String id;
  String title;
  String subject;
  int colorValue;
  String? folderId;
  List<String> tags;
  bool favorite;
  bool trashed;
  final DateTime createdAt;
  DateTime updatedAt;
  final List<NotePage> pages;
  final String? sourcePdfName;
  bool locked;

  /// Cover design preset id (pop/solid/gradient/dots/stripes/check).
  String coverStyle;

  /// Paper used for newly added pages (null = copy previous page).
  PaperSettings? defaultPaperSettings;

  /// 'page' = page notebook, 'infinite' = infinite canvas (one page
  /// whose coordinates extend in every direction).
  String kind;
  bool get isInfinite => kind == 'infinite';
  final List<CanvasBookmark> canvasBookmarks;

  /// Snap ink points to the grid on an infinite canvas.
  bool gridSnap;

  bool get isPdfNote => pages.any((p) => p.isPdf);
  int get strokeCount => pages.fold(0, (a, p) => a + p.strokes.length);

  Note duplicate() {
    final j = toJson();
    j['id'] = newId();
    j['title'] = '$title のコピー';
    j['favorite'] = false;
    j['trashed'] = false;
    final now = DateTime.now().toIso8601String();
    j['createdAt'] = now;
    j['updatedAt'] = now;
    j['pages'] = pages
        .map((p) => NotePage.fromJson(p.toJson(), freshId: true).toJson())
        .toList();
    return Note.fromJson(j);
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'subject': subject,
    'color': colorValue,
    'folderId': folderId,
    'tags': tags,
    'favorite': favorite,
    'trashed': trashed,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'pages': pages.map((p) => p.toJson()).toList(),
    if (sourcePdfName != null) 'sourcePdfName': sourcePdfName,
    'locked': locked,
    'coverStyle': coverStyle,
    if (defaultPaperSettings != null)
      'defaultPaper': defaultPaperSettings!.toJson(),
    if (kind != 'page') 'kind': kind,
    if (canvasBookmarks.isNotEmpty)
      'canvasBookmarks': canvasBookmarks.map((b) => b.toJson()).toList(),
    if (gridSnap) 'gridSnap': true,
  };

  factory Note.fromJson(Map<String, dynamic> j) => Note(
    id: j['id'] as String?,
    title: j['title'] as String? ?? '無題',
    subject: j['subject'] as String? ?? 'その他',
    colorValue: (j['color'] as num?)?.toInt() ?? 0xFF4C7DD9,
    folderId: j['folderId'] as String?,
    tags: ((j['tags'] as List?) ?? []).map((e) => e.toString()).toList(),
    favorite: j['favorite'] as bool? ?? false,
    trashed: j['trashed'] as bool? ?? false,
    createdAt: DateTime.tryParse(j['createdAt'] as String? ?? ''),
    updatedAt: DateTime.tryParse(j['updatedAt'] as String? ?? ''),
    pages: ((j['pages'] as List?) ?? [])
        .map((e) => NotePage.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    sourcePdfName: j['sourcePdfName'] as String?,
    locked: j['locked'] as bool? ?? false,
    coverStyle: j['coverStyle'] as String? ?? 'pop',
    defaultPaperSettings: j['defaultPaper'] is Map
        ? PaperSettings.fromJson(
            Map<String, dynamic>.from(j['defaultPaper'] as Map),
          )
        : null,
    kind: j['kind'] as String? ?? 'page',
    canvasBookmarks: ((j['canvasBookmarks'] as List?) ?? [])
        .map(
          (e) => CanvasBookmark.fromJson(Map<String, dynamic>.from(e as Map)),
        )
        .toList(),
    gridSnap: j['gridSnap'] as bool? ?? false,
  );
}

class Folder {
  Folder({
    String? id,
    required this.name,
    this.parentId,
    this.colorValue = 0xFF8A93A6,
    this.locked = false,
  }) : id = id ?? newId();
  final String id;
  String name;
  String? parentId;
  int colorValue;
  bool locked;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'parentId': parentId,
    'color': colorValue,
    'locked': locked,
  };
  factory Folder.fromJson(Map<String, dynamic> j) => Folder(
    id: j['id'] as String?,
    name: j['name'] as String? ?? 'フォルダ',
    parentId: j['parentId'] as String?,
    colorValue: (j['color'] as num?)?.toInt() ?? 0xFF8A93A6,
    locked: j['locked'] as bool? ?? false,
  );
}

class Flashcard {
  Flashcard({
    String? id,
    required this.front,
    required this.back,
    this.subject = 'その他',
    this.deck = 'デフォルト',
    this.correctCount = 0,
    this.wrongCount = 0,
    this.box = 0,
    DateTime? dueAt,
    this.kind = 'flip',
    List<String>? choices,
    this.imagePath,
    this.audioPath,
  }) : id = id ?? newId(),
       dueAt = dueAt ?? DateTime.now(),
       choices = choices ?? [];
  final String id;
  String front, back, subject, deck;

  /// flip = tap to reveal, choice = multiple choice, fill = type answer.
  String kind;

  /// Wrong options for choice cards (the correct answer is [back]).
  List<String> choices;

  /// Optional image/audio attachments copied into app storage.
  String? imagePath;
  String? audioPath;
  int correctCount, wrongCount;

  /// Leitner box 0..4; review interval grows with the box.
  int box;
  DateTime dueAt;

  static const intervals = [0, 1, 3, 7, 16];

  void grade(bool correct) {
    if (correct) {
      correctCount++;
      box = math.min(box + 1, intervals.length - 1);
    } else {
      wrongCount++;
      box = 0;
    }
    dueAt = DateTime.now().add(Duration(days: intervals[box]));
  }

  bool get isDue => !dueAt.isAfter(DateTime.now());
  double get accuracy {
    final total = correctCount + wrongCount;
    return total == 0 ? 0 : correctCount / total;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'front': front,
    'back': back,
    'subject': subject,
    'deck': deck,
    'correct': correctCount,
    'wrong': wrongCount,
    'box': box,
    'dueAt': dueAt.toIso8601String(),
    'kind': kind,
    'choices': choices,
    if (imagePath != null) 'imagePath': imagePath,
    if (audioPath != null) 'audioPath': audioPath,
  };
  factory Flashcard.fromJson(Map<String, dynamic> j) => Flashcard(
    id: j['id'] as String?,
    front: j['front'] as String? ?? '',
    back: j['back'] as String? ?? '',
    subject: j['subject'] as String? ?? 'その他',
    deck: j['deck'] as String? ?? 'デフォルト',
    correctCount: (j['correct'] as num?)?.toInt() ?? 0,
    wrongCount: (j['wrong'] as num?)?.toInt() ?? 0,
    box: (j['box'] as num?)?.toInt() ?? 0,
    dueAt: DateTime.tryParse(j['dueAt'] as String? ?? ''),
    kind: j['kind'] as String? ?? 'flip',
    choices: ((j['choices'] as List?) ?? []).map((e) => '$e').toList(),
    imagePath: j['imagePath'] as String?,
    audioPath: j['audioPath'] as String?,
  );
}

class StudySession {
  StudySession({
    String? id,
    required this.subject,
    required this.startedAt,
    required this.seconds,
  }) : id = id ?? newId();
  final String id;
  final String subject;
  final DateTime startedAt;
  final int seconds;

  Map<String, dynamic> toJson() => {
    'id': id,
    'subject': subject,
    'startedAt': startedAt.toIso8601String(),
    'seconds': seconds,
  };
  factory StudySession.fromJson(Map<String, dynamic> j) => StudySession(
    id: j['id'] as String?,
    subject: j['subject'] as String? ?? 'その他',
    startedAt:
        DateTime.tryParse(j['startedAt'] as String? ?? '') ?? DateTime.now(),
    seconds: (j['seconds'] as num?)?.toInt() ?? 0,
  );
}

/// Default 5 pen colors shown in the editor toolbar.
const defaultKeptPenColors = <int>[
  0xFF1A1A2E,
  0xFFE05252,
  0xFF4C7DD9,
  0xFF2FA36B,
  0xFFFFD93B,
];

class AppSettings {
  AppSettings({
    this.darkMode = false,
    this.fingerDraws = false,
    this.palmRejection = true,
    this.defaultPaper = PaperTemplate.lined,
    this.themeId = 'soda',
    this.weeklyGoalMinutes = 300,
    this.bgImagePath,
    this.customTextColor,
    this.customBgColor,
    this.bgOpacity = 0.35,
    this.lockEnabled = false,
    this.lockPinHash = '',
    this.shapeSnapEnabled = true,
    this.shapeHoldSnapEnabled = true,
    this.shapeGridSnapEnabled = false,
    this.smoothingStrength = 1.0,
    this.pencilKitEnabled = false,
    this.biometricUnlockEnabled = false,
    this.syncEnabled = false,
    this.syncUrl = '',
    this.syncAnonKey = '',
    this.lastSyncAt,
    List<int>? keptPenColors,
    this.alarmEnabled = false,
    this.alarmHour = 7,
    this.alarmMinute = 0,
    this.alarmSoundId = 'chime',
    List<PenPreset>? penPresets,
    this.redSheetColor = 0xFFE05252,
    List<String>? favoritePapers,
    List<String>? recentPapers,
    List<SavedPaper>? savedPapers,
    List<String>? favoriteTools,
    List<String>? recentTools,
    this.workspaceSession,
    this.leftHanded = false,
  }) : favoritePapers = favoritePapers ?? [],
       recentPapers = recentPapers ?? [],
       savedPapers = savedPapers ?? [],
       favoriteTools = favoriteTools ?? [],
       recentTools = recentTools ?? [],
       keptPenColors = keptPenColors ?? [...defaultKeptPenColors],
       penPresets = penPresets ?? [];
  bool darkMode;

  /// false = finger scrolls/zooms, stylus draws (recommended with a pen).
  bool fingerDraws;
  bool palmRejection;
  PaperTemplate defaultPaper;
  String themeId;
  int weeklyGoalMinutes;
  String? bgImagePath;
  int? customTextColor;
  int? customBgColor;
  double bgOpacity;

  /// App lock (off by default). Only a salted hash of the PIN is stored.
  bool lockEnabled;
  String lockPinHash;

  /// Snap hand-drawn lines/rectangles/ellipses to clean shapes.
  bool shapeSnapEnabled;

  /// Hold the pen still at the end of a stroke to snap it to a shape.
  bool shapeHoldSnapEnabled;

  /// Snap recognized shape vertices to the paper grid spacing.
  bool shapeGridSnapEnabled;

  /// Handwriting smoothing strength 0 (raw) .. 2 (strong). Default 1.
  double smoothingStrength;

  /// Prefer PencilKit rendering on iPad (off by default).
  bool pencilKitEnabled;

  /// Allow biometric unlock in addition to the PIN (off by default;
  /// only meaningful while the app lock is on).
  bool biometricUnlockEnabled;

  /// Supabase cloud sync (off by default). URL and anon key of the user's
  /// own project; stored only on this device.
  bool syncEnabled;
  String syncUrl;
  String syncAnonKey;
  DateTime? lastSyncAt;

  /// The 5 pen colors kept in the editor toolbar (ARGB values).
  List<int> keptPenColors;

  /// Daily study alarm (off by default). Fires while the app is running.
  bool alarmEnabled;
  int alarmHour;
  int alarmMinute;

  /// Id of the chosen alarm sound (see alarm_service.dart).
  String alarmSoundId;

  /// Saved pen presets shown in the editor toolbar.
  List<PenPreset> penPresets;

  /// Color hidden by the red sheet (暗記シート). Default red; strokes/text
  /// whose hue is close to this color are hidden.
  int redSheetColor;

  /// Favorite / recently used paper template names (picker shortcuts).
  List<String> favoritePapers;
  List<String> recentPapers;

  /// User-saved custom paper configurations.
  List<SavedPaper> savedPapers;

  /// Favorite / recently used tool ids (tools tab shortcuts).
  List<String> favoriteTools;
  List<String> recentTools;

  /// Serialized workspace (tabs / split layout) for session restore.
  String? workspaceSession;

  /// Zoom writing window controls on the left for left-handed users.
  bool leftHanded;

  /// Record a paper template as recently used (most recent first).
  void touchRecentPaper(PaperTemplate paper) {
    recentPapers.remove(paper.name);
    recentPapers.insert(0, paper.name);
    if (recentPapers.length > 12) {
      recentPapers = recentPapers.sublist(0, 12);
    }
  }

  void touchRecentTool(String toolId) {
    recentTools.remove(toolId);
    recentTools.insert(0, toolId);
    if (recentTools.length > 12) recentTools = recentTools.sublist(0, 12);
  }

  Map<String, dynamic> toJson() => {
    'darkMode': darkMode,
    'fingerDraws': fingerDraws,
    'palmRejection': palmRejection,
    'defaultPaper': defaultPaper.name,
    'themeId': themeId,
    'weeklyGoalMinutes': weeklyGoalMinutes,
    'bgImagePath': bgImagePath,
    'customTextColor': customTextColor,
    'customBgColor': customBgColor,
    'bgOpacity': bgOpacity,
    'lockEnabled': lockEnabled,
    'lockPinHash': lockPinHash,
    'shapeSnapEnabled': shapeSnapEnabled,
    'shapeHoldSnapEnabled': shapeHoldSnapEnabled,
    'shapeGridSnapEnabled': shapeGridSnapEnabled,
    'smoothingStrength': smoothingStrength,
    'pencilKitEnabled': pencilKitEnabled,
    'biometricUnlockEnabled': biometricUnlockEnabled,
    'syncEnabled': syncEnabled,
    'syncUrl': syncUrl,
    'syncAnonKey': syncAnonKey,
    if (lastSyncAt != null) 'lastSyncAt': lastSyncAt!.toIso8601String(),
    'keptPenColors': keptPenColors,
    'alarmEnabled': alarmEnabled,
    'alarmHour': alarmHour,
    'alarmMinute': alarmMinute,
    'alarmSoundId': alarmSoundId,
    'penPresets': penPresets.map((p) => p.toJson()).toList(),
    'redSheetColor': redSheetColor,
    'favoritePapers': favoritePapers,
    'recentPapers': recentPapers,
    'savedPapers': savedPapers.map((p) => p.toJson()).toList(),
    'favoriteTools': favoriteTools,
    'recentTools': recentTools,
    if (workspaceSession != null) 'workspaceSession': workspaceSession,
    if (leftHanded) 'leftHanded': true,
  };
  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(
    darkMode: j['darkMode'] as bool? ?? false,
    fingerDraws: j['fingerDraws'] as bool? ?? false,
    palmRejection: j['palmRejection'] as bool? ?? true,
    defaultPaper: PaperTemplate.fromName(j['defaultPaper'] as String?),
    themeId: j['themeId'] as String? ?? 'soda',
    weeklyGoalMinutes: (j['weeklyGoalMinutes'] as num?)?.toInt() ?? 300,
    bgImagePath: j['bgImagePath'] as String?,
    customTextColor: (j['customTextColor'] as num?)?.toInt(),
    customBgColor: (j['customBgColor'] as num?)?.toInt(),
    bgOpacity: (j['bgOpacity'] as num?)?.toDouble() ?? 0.35,
    lockEnabled: j['lockEnabled'] as bool? ?? false,
    lockPinHash: j['lockPinHash'] as String? ?? '',
    shapeSnapEnabled: j['shapeSnapEnabled'] as bool? ?? true,
    shapeHoldSnapEnabled: j['shapeHoldSnapEnabled'] as bool? ?? true,
    shapeGridSnapEnabled: j['shapeGridSnapEnabled'] as bool? ?? false,
    smoothingStrength: ((j['smoothingStrength'] as num?)?.toDouble() ?? 1.0)
        .clamp(0.0, 2.0),
    pencilKitEnabled: j['pencilKitEnabled'] as bool? ?? false,
    biometricUnlockEnabled: j['biometricUnlockEnabled'] as bool? ?? false,
    syncEnabled: j['syncEnabled'] as bool? ?? false,
    syncUrl: j['syncUrl'] as String? ?? '',
    syncAnonKey: j['syncAnonKey'] as String? ?? '',
    lastSyncAt: DateTime.tryParse(j['lastSyncAt'] as String? ?? ''),
    keptPenColors: (j['keptPenColors'] as List?)
        ?.map((e) => (e as num).toInt())
        .toList(),
    alarmEnabled: j['alarmEnabled'] as bool? ?? false,
    alarmHour: (j['alarmHour'] as num?)?.toInt() ?? 7,
    alarmMinute: (j['alarmMinute'] as num?)?.toInt() ?? 0,
    alarmSoundId: j['alarmSoundId'] as String? ?? 'chime',
    penPresets: ((j['penPresets'] as List?) ?? [])
        .map((e) => PenPreset.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    redSheetColor: (j['redSheetColor'] as num?)?.toInt() ?? 0xFFE05252,
    favoritePapers: ((j['favoritePapers'] as List?) ?? [])
        .map((e) => e.toString())
        .toList(),
    recentPapers: ((j['recentPapers'] as List?) ?? [])
        .map((e) => e.toString())
        .toList(),
    savedPapers: ((j['savedPapers'] as List?) ?? [])
        .map((e) => SavedPaper.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    favoriteTools: ((j['favoriteTools'] as List?) ?? [])
        .map((e) => e.toString())
        .toList(),
    recentTools: ((j['recentTools'] as List?) ?? [])
        .map((e) => e.toString())
        .toList(),
    workspaceSession: j['workspaceSession'] as String?,
    leftHanded: j['leftHanded'] as bool? ?? false,
  );
}

/// A class recording saved in app storage.
class Recording {
  Recording({
    String? id,
    required this.title,
    required this.path,
    required this.createdAt,
    this.seconds = 0,
    this.transcript = '',
    this.minutes = '',
  }) : id = id ?? newId();
  final String id;
  String title;
  final String path;
  final DateTime createdAt;
  int seconds;

  /// Legacy field kept only so old saved data still loads; no UI.
  String transcript;

  /// Legacy field kept only so old saved data still loads; no UI.
  String minutes;
  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'path': path,
    'createdAt': createdAt.toIso8601String(),
    'seconds': seconds,
    'transcript': transcript,
    'minutes': minutes,
  };
  factory Recording.fromJson(Map<String, dynamic> j) => Recording(
    id: j['id'] as String?,
    title: j['title'] as String? ?? '録音',
    path: j['path'] as String? ?? '',
    createdAt:
        DateTime.tryParse(j['createdAt'] as String? ?? '') ?? DateTime.now(),
    seconds: (j['seconds'] as num?)?.toInt() ?? 0,
    transcript: j['transcript'] as String? ?? '',
    minutes: j['minutes'] as String? ?? '',
  );
}

/// A scheduled test/exam for the countdown and task planning.
class Exam {
  Exam({
    String? id,
    required this.title,
    required this.date,
    this.subject = 'その他',
  }) : id = id ?? newId();
  final String id;
  String title;
  DateTime date;
  String subject;

  int get daysLeft {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(date.year, date.month, date.day);
    return day.difference(today).inDays;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'date': date.toIso8601String(),
    'subject': subject,
  };
  factory Exam.fromJson(Map<String, dynamic> j) => Exam(
    id: j['id'] as String?,
    title: j['title'] as String? ?? 'テスト',
    date: DateTime.tryParse(j['date'] as String? ?? '') ?? DateTime.now(),
    subject: j['subject'] as String? ?? 'その他',
  );
}

/// A study task, optionally tied to an exam.
class StudyTask {
  StudyTask({
    String? id,
    required this.title,
    this.examId,
    this.subject = 'その他',
    this.done = false,
    this.date,
  }) : id = id ?? newId();
  final String id;
  String title;
  String? examId;
  String subject;
  bool done;

  /// Optional day this task is planned for (shown on the calendar).
  DateTime? date;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'examId': examId,
    'subject': subject,
    'done': done,
    if (date != null) 'date': date!.toIso8601String(),
  };
  factory StudyTask.fromJson(Map<String, dynamic> j) => StudyTask(
    id: j['id'] as String?,
    title: j['title'] as String? ?? '',
    examId: j['examId'] as String?,
    subject: j['subject'] as String? ?? 'その他',
    done: j['done'] as bool? ?? false,
    date: DateTime.tryParse(j['date'] as String? ?? ''),
  );
}

/// A calendar schedule entry (lesson, cram school, club, ...), shown on
/// the calendar together with exams and dated tasks.
class ScheduleEvent {
  ScheduleEvent({
    String? id,
    required this.title,
    required this.date,
    this.startMinutes,
    this.subject = 'その他',
    this.colorValue,
    this.memo = '',
    this.repeatGroupId,
  }) : id = id ?? newId();
  final String id;
  String title;

  /// The day of the event (time part is ignored).
  DateTime date;

  /// Start time as minutes since midnight, or null for all-day.
  int? startMinutes;
  String subject;

  /// Display color; null falls back to the subject color.
  int? colorValue;
  String memo;

  /// Events created together by the weekly-repeat form share this id so
  /// the whole series can be deleted at once. Null for one-off events.
  String? repeatGroupId;

  String get timeLabel {
    final m = startMinutes;
    if (m == null) return '終日';
    final h = (m ~/ 60).toString().padLeft(2, '0');
    final min = (m % 60).toString().padLeft(2, '0');
    return '$h:$min';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'date': date.toIso8601String(),
    if (startMinutes != null) 'startMinutes': startMinutes,
    'subject': subject,
    if (colorValue != null) 'colorValue': colorValue,
    'memo': memo,
    if (repeatGroupId != null) 'repeatGroupId': repeatGroupId,
  };
  factory ScheduleEvent.fromJson(Map<String, dynamic> j) => ScheduleEvent(
    id: j['id'] as String?,
    title: j['title'] as String? ?? '予定',
    date: DateTime.tryParse(j['date'] as String? ?? '') ?? DateTime.now(),
    startMinutes: (j['startMinutes'] as num?)?.toInt(),
    subject: j['subject'] as String? ?? 'その他',
    colorValue: (j['colorValue'] as num?)?.toInt(),
    memo: j['memo'] as String? ?? '',
    repeatGroupId: j['repeatGroupId'] as String?,
  );
}

/// Days in [start]..[end] (inclusive) whose weekday is in [weekdays]
/// (DateTime.monday .. DateTime.sunday), as date-only values, ascending.
/// Empty when the range is inverted or no weekday is selected.
List<DateTime> weeklyEventDates({
  required Set<int> weekdays,
  required DateTime start,
  required DateTime end,
}) {
  if (weekdays.isEmpty) return const [];
  var day = DateTime(start.year, start.month, start.day);
  final last = DateTime(end.year, end.month, end.day);
  if (last.isBefore(day)) return const [];
  final result = <DateTime>[];
  while (!day.isAfter(last)) {
    if (weekdays.contains(day.weekday)) result.add(day);
    day = day.add(const Duration(days: 1));
  }
  return result;
}

/// One alarm in the alarm tab (multiple alarms supported). The legacy
/// single alarm in AppSettings still works alongside these.
class AlarmItem {
  AlarmItem({
    String? id,
    this.label = 'アラーム',
    this.hour = 7,
    this.minute = 0,
    this.enabled = true,
    this.soundId = 'chime',
    List<int>? weekdays,
  }) : id = id ?? newId(),
       weekdays = weekdays ?? [1, 2, 3, 4, 5, 6, 7];
  final String id;
  String label;
  int hour;
  int minute;
  bool enabled;
  String soundId;

  /// Days it rings (DateTime.monday..sunday). All 7 = every day.
  List<int> weekdays;

  String get timeLabel =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  String get weekdaysLabel {
    if (weekdays.length >= 7) return '毎日';
    const names = ['月', '火', '水', '木', '金', '土', '日'];
    final sorted = [...weekdays]..sort();
    if (sorted.join() == '12345') return '平日';
    if (sorted.join() == '67') return '週末';
    return sorted.map((d) => names[d - 1]).join('・');
  }

  /// Next time this alarm fires after [now], or null when disabled.
  DateTime? nextFire(DateTime now) {
    if (!enabled || weekdays.isEmpty) return null;
    for (var i = 0; i < 8; i++) {
      final day = DateTime(now.year, now.month, now.day + i);
      if (!weekdays.contains(day.weekday)) continue;
      final t = DateTime(day.year, day.month, day.day, hour, minute);
      if (t.isAfter(now)) return t;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'hour': hour,
    'minute': minute,
    'enabled': enabled,
    'soundId': soundId,
    'weekdays': weekdays,
  };
  factory AlarmItem.fromJson(Map<String, dynamic> j) => AlarmItem(
    id: j['id'] as String?,
    label: j['label'] as String? ?? 'アラーム',
    hour: (j['hour'] as num?)?.toInt() ?? 7,
    minute: (j['minute'] as num?)?.toInt() ?? 0,
    enabled: j['enabled'] as bool? ?? true,
    soundId: j['soundId'] as String? ?? 'chime',
    weekdays: ((j['weekdays'] as List?) ?? [1, 2, 3, 4, 5, 6, 7])
        .map((e) => (e as num).toInt())
        .where((d) => d >= 1 && d <= 7)
        .toList(),
  );
}

/// A small colored tag stuck on a calendar day (free text).
class DayLabel {
  DayLabel({
    String? id,
    required this.date,
    required this.text,
    this.colorValue = 0xFFF28BA8,
  }) : id = id ?? newId();
  final String id;

  /// The day the label is stuck on (time part ignored).
  DateTime date;
  String text;
  int colorValue;

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date.toIso8601String(),
    'text': text,
    'colorValue': colorValue,
  };
  factory DayLabel.fromJson(Map<String, dynamic> j) => DayLabel(
    id: j['id'] as String?,
    date: DateTime.tryParse(j['date'] as String? ?? '') ?? DateTime.now(),
    text: j['text'] as String? ?? '',
    colorValue: (j['colorValue'] as num?)?.toInt() ?? 0xFFF28BA8,
  );
}

/// Empty unit folder for flashcards (subject > unit hierarchy).
class CardUnit {
  CardUnit({String? id, required this.subject, required this.name})
    : id = id ?? newId();
  final String id;
  String subject;
  String name;
  Map<String, dynamic> toJson() => {'id': id, 'subject': subject, 'name': name};
  factory CardUnit.fromJson(Map<String, dynamic> j) => CardUnit(
    id: j['id'] as String?,
    subject: j['subject'] as String? ?? 'その他',
    name: j['name'] as String? ?? '単元',
  );
}

class Library {
  Library({
    List<Note>? notes,
    List<Folder>? folders,
    List<Flashcard>? cards,
    List<StudySession>? sessions,
    List<Exam>? exams,
    List<StudyTask>? tasks,
    List<ScheduleEvent>? events,
    List<Recording>? recordings,
    List<CardUnit>? cardUnits,
    List<String>? cardSubjects,
    List<CustomTemplate>? templates,
    List<AlarmItem>? alarms,
    List<DayLabel>? dayLabels,
    AppSettings? settings,
  }) : notes = notes ?? [],
       folders = folders ?? [],
       cards = cards ?? [],
       sessions = sessions ?? [],
       exams = exams ?? [],
       tasks = tasks ?? [],
       events = events ?? [],
       recordings = recordings ?? [],
       cardUnits = cardUnits ?? [],
       cardSubjects = cardSubjects ?? [],
       templates = templates ?? [],
       alarms = alarms ?? [],
       dayLabels = dayLabels ?? [],
       settings = settings ?? AppSettings();

  final List<Note> notes;
  final List<Folder> folders;
  final List<Flashcard> cards;
  final List<StudySession> sessions;
  final List<Exam> exams;
  final List<StudyTask> tasks;
  final List<ScheduleEvent> events;
  final List<Recording> recordings;
  final List<CardUnit> cardUnits;
  final List<String> cardSubjects;
  final List<CustomTemplate> templates;
  final List<AlarmItem> alarms;
  final List<DayLabel> dayLabels;
  AppSettings settings;

  Map<String, dynamic> toJson() => {
    'version': 1,
    'notes': notes.map((n) => n.toJson()).toList(),
    'folders': folders.map((f) => f.toJson()).toList(),
    'cards': cards.map((c) => c.toJson()).toList(),
    'sessions': sessions.map((s) => s.toJson()).toList(),
    'exams': exams.map((e) => e.toJson()).toList(),
    'tasks': tasks.map((t) => t.toJson()).toList(),
    'events': events.map((e) => e.toJson()).toList(),
    'recordings': recordings.map((r) => r.toJson()).toList(),
    'cardUnits': cardUnits.map((u) => u.toJson()).toList(),
    'cardSubjects': cardSubjects,
    'templates': templates.map((t) => t.toJson()).toList(),
    'alarms': alarms.map((a) => a.toJson()).toList(),
    'dayLabels': dayLabels.map((l) => l.toJson()).toList(),
    'settings': settings.toJson(),
  };

  factory Library.fromJson(Map<String, dynamic> j) => Library(
    notes: ((j['notes'] as List?) ?? [])
        .map((e) => Note.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    folders: ((j['folders'] as List?) ?? [])
        .map((e) => Folder.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    cards: ((j['cards'] as List?) ?? [])
        .map((e) => Flashcard.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    sessions: ((j['sessions'] as List?) ?? [])
        .map((e) => StudySession.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    exams: ((j['exams'] as List?) ?? [])
        .map((e) => Exam.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    tasks: ((j['tasks'] as List?) ?? [])
        .map((e) => StudyTask.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    events: ((j['events'] as List?) ?? [])
        .map((e) => ScheduleEvent.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    recordings: ((j['recordings'] as List?) ?? [])
        .map((e) => Recording.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    cardUnits: ((j['cardUnits'] as List?) ?? [])
        .map((e) => CardUnit.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    cardSubjects: ((j['cardSubjects'] as List?) ?? [])
        .map((e) => e.toString())
        .toList(),
    templates: ((j['templates'] as List?) ?? [])
        .map(
          (e) => CustomTemplate.fromJson(Map<String, dynamic>.from(e as Map)),
        )
        .toList(),
    alarms: ((j['alarms'] as List?) ?? [])
        .map((e) => AlarmItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    dayLabels: ((j['dayLabels'] as List?) ?? [])
        .map((e) => DayLabel.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    settings: j['settings'] is Map
        ? AppSettings.fromJson(Map<String, dynamic>.from(j['settings'] as Map))
        : AppSettings(),
  );
}

/// Subject presets with colors (students can still type a custom subject).
const subjectColors = <String, int>{
  '国語': 0xFFE05252,
  '数学': 0xFF4C7DD9,
  '英語': 0xFF7A5FD0,
  '理科': 0xFF2FA36B,
  '社会': 0xFFE08A2E,
  '物理': 0xFF2E8FB8,
  '化学': 0xFF3BA676,
  '生物': 0xFF6BAE3F,
  '地理': 0xFFC47B3A,
  '歴史': 0xFFA66A4A,
  '公民': 0xFF8A7A3A,
  'その他': 0xFF8A93A6,
};
