import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/models.dart';

/// Study Desk design system.
///
/// One place for the whole look: design tokens (radii / spacing / shadow),
/// dress-up theme presets, user-made themes (テーマを作る), pastel color
/// adjustment, subject colors, the desk background pattern and the shared
/// empty-state widget. Screens should read colors from [ColorScheme] /
/// [StudyTokens] instead of hard-coding values.
///
/// Performance notes: no BackdropFilter, no always-on animations; the
/// background pattern is a single static [CustomPaint] behind a
/// [RepaintBoundary].

/// Corner style ids shared by presets and custom themes.
const cornerStyles = <(String, String)>[
  ('round', '丸い'),
  ('standard', '標準'),
  ('sharp', 'シャープ'),
];

/// Mood ids for the theme maker.
const themeMoods = <(String, String)>[
  ('fluffy', 'ふんわり'),
  ('fresh', 'さわやか'),
  ('stylish', 'おしゃれ'),
  ('solid', 'しっかり'),
  ('mono', 'モノトーン'),
];

/// Background pattern ids.
const bgPatterns = <(String, String)>[
  ('solid', '単色'),
  ('gradient', '淡いグラデーション'),
  ('dots', 'ドット'),
  ('grid', '方眼'),
  ('image', '画像'),
];

/// Design tokens carried by the theme. Radii follow the corner style:
/// card 20 / pill 999 / dialog & sheet 28 / toolbar 28-32 at "standard".
class StudyTokens extends ThemeExtension<StudyTokens> {
  const StudyTokens({
    required this.seed,
    required this.gradient,
    required this.gradientStrength,
    required this.bgPattern,
    required this.cornerStyle,
    required this.cardRadius,
    required this.pillRadius,
    required this.sheetRadius,
    required this.toolbarRadius,
    required this.isCustom,
  });

  final Color seed;
  final List<Color> gradient;
  final double gradientStrength;
  final String bgPattern;
  final String cornerStyle;
  final double cardRadius;
  final double pillRadius;
  final double sheetRadius;
  final double toolbarRadius;
  final bool isCustom;

  // Spacing scale (4pt based).
  static const double spaceXs = 4;
  static const double spaceSm = 8;
  static const double spaceMd = 12;
  static const double spaceLg = 16;
  static const double spaceXl = 24;

  LinearGradient get linearGradient => LinearGradient(
    colors: gradient,
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  /// The one soft shadow used by cards / floating bars.
  List<BoxShadow> softShadow(BuildContext context) => [
    BoxShadow(
      color: seed.withValues(
        alpha: Theme.of(context).brightness == Brightness.dark ? 0.18 : 0.22,
      ),
      blurRadius: 14,
      offset: const Offset(0, 5),
    ),
  ];

  static StudyTokens of(BuildContext context) =>
      Theme.of(context).extension<StudyTokens>() ?? fallback;

  static const fallback = StudyTokens(
    seed: Color(0xFF62B6E8),
    gradient: [Color(0xFFD6F0FF), Color(0xFFBDE3FA)],
    gradientStrength: 0.6,
    bgPattern: 'gradient',
    cornerStyle: 'round',
    cardRadius: 24,
    pillRadius: 999,
    sheetRadius: 32,
    toolbarRadius: 32,
    isCustom: false,
  );

  factory StudyTokens.forTheme(StudyTheme t) {
    final (card, pill, sheet, toolbar) = switch (t.cornerStyle) {
      'sharp' => (10.0, 16.0, 14.0, 14.0),
      'standard' => (20.0, 999.0, 28.0, 28.0),
      _ => (24.0, 999.0, 32.0, 32.0), // round
    };
    return StudyTokens(
      seed: t.seed,
      gradient: t.gradient,
      gradientStrength: t.gradientStrength,
      bgPattern: t.bgPattern,
      cornerStyle: t.cornerStyle,
      cardRadius: card,
      pillRadius: pill,
      sheetRadius: sheet,
      toolbarRadius: toolbar,
      isCustom: t.isCustom,
    );
  }

  @override
  StudyTokens copyWith({
    Color? seed,
    List<Color>? gradient,
    double? gradientStrength,
    String? bgPattern,
    String? cornerStyle,
    double? cardRadius,
    double? pillRadius,
    double? sheetRadius,
    double? toolbarRadius,
    bool? isCustom,
  }) => StudyTokens(
    seed: seed ?? this.seed,
    gradient: gradient ?? this.gradient,
    gradientStrength: gradientStrength ?? this.gradientStrength,
    bgPattern: bgPattern ?? this.bgPattern,
    cornerStyle: cornerStyle ?? this.cornerStyle,
    cardRadius: cardRadius ?? this.cardRadius,
    pillRadius: pillRadius ?? this.pillRadius,
    sheetRadius: sheetRadius ?? this.sheetRadius,
    toolbarRadius: toolbarRadius ?? this.toolbarRadius,
    isCustom: isCustom ?? this.isCustom,
  );

  @override
  StudyTokens lerp(StudyTokens? other, double t) {
    if (other == null) return this;
    return StudyTokens(
      seed: Color.lerp(seed, other.seed, t)!,
      gradient: [
        for (var i = 0; i < gradient.length; i++)
          Color.lerp(
            gradient[i],
            other.gradient[math.min(i, other.gradient.length - 1)],
            t,
          )!,
      ],
      gradientStrength:
          gradientStrength + (other.gradientStrength - gradientStrength) * t,
      bgPattern: t < 0.5 ? bgPattern : other.bgPattern,
      cornerStyle: t < 0.5 ? cornerStyle : other.cornerStyle,
      cardRadius: cardRadius + (other.cardRadius - cardRadius) * t,
      pillRadius: pillRadius + (other.pillRadius - pillRadius) * t,
      sheetRadius: sheetRadius + (other.sheetRadius - sheetRadius) * t,
      toolbarRadius: toolbarRadius + (other.toolbarRadius - toolbarRadius) * t,
      isCustom: t < 0.5 ? isCustom : other.isCustom,
    );
  }
}

/// Saturation cap per mood: pastel, never neon.
double _satCap(String mood) => switch (mood) {
  'fluffy' => 0.42,
  'fresh' => 0.58,
  'stylish' => 0.48,
  'solid' => 0.68,
  'mono' => 0.07,
  _ => 0.5,
};

/// Pastel-adjust a user-picked base color into a readable accent:
/// saturation capped by mood, lightness kept in a friendly band.
Color pastelAccent(Color base, String mood) {
  final hsl = HSLColor.fromColor(base);
  return hsl
      .withSaturation(math.min(hsl.saturation, _satCap(mood)))
      .withLightness(hsl.lightness.clamp(0.42, 0.66))
      .toColor();
}

/// Very light tint of [base] for backgrounds (lightness 94-98%).
Color pastelBackground(Color base, String mood, {double lightness = 0.965}) {
  final hsl = HSLColor.fromColor(base);
  return hsl
      .withSaturation(math.min(hsl.saturation * 0.55, 0.32))
      .withLightness(lightness.clamp(0.94, 0.98))
      .toColor();
}

/// Near-black text tinted with the theme hue.
Color inkColor(Color base, {bool dark = false}) {
  final hsl = HSLColor.fromColor(base);
  return hsl
      .withSaturation(math.min(hsl.saturation, 0.22))
      .withLightness(dark ? 0.92 : 0.14)
      .toColor();
}

/// A dress-up theme: either a built-in preset or a user-made theme
/// resolved into the same shape.
class StudyTheme {
  StudyTheme({
    required this.id,
    required this.name,
    required this.seed,
    this.mood = 'fluffy',
    this.gradientStrength = 0.6,
    this.bgPattern = 'gradient',
    this.cornerStyle = 'round',
    this.brightnessPref,
    this.bgImagePath,
    this.isCustom = false,
  });

  final String id;
  final String name;

  /// Base color as picked; [accent] is the pastel-adjusted version used
  /// for the ColorScheme seed and selected states.
  final Color seed;
  final String mood;
  final double gradientStrength;
  final String bgPattern;
  final String cornerStyle;

  /// Custom themes only: 'light' / 'dark' / 'auto'.
  final String? brightnessPref;
  final String? bgImagePath;
  final bool isCustom;

  Color get accent => pastelAccent(seed, mood);

  /// Two/three-stop pastel gradient for headers, covers and accents.
  /// [gradientStrength] 0 flattens it toward the background tint.
  List<Color> get gradient {
    final hsl = HSLColor.fromColor(seed);
    final cap = _satCap(mood);
    Color stop(double satMul, double light, double hueShift) => hsl
        .withHue((hsl.hue + hueShift) % 360)
        .withSaturation(math.min(hsl.saturation * satMul, cap))
        .withLightness(light)
        .toColor();
    final strong = [
      stop(0.85, 0.86, 0),
      stop(1.0, 0.79, 14),
      stop(0.9, 0.84, 34),
    ];
    final flat = pastelBackground(seed, mood, lightness: 0.93);
    return [
      for (final c in strong)
        Color.lerp(flat, c, 0.25 + 0.75 * gradientStrength.clamp(0.0, 1.0))!,
    ];
  }

  /// Light-mode scaffold background tint.
  Color get background => pastelBackground(seed, mood);

  LinearGradient get linearGradient => LinearGradient(
    colors: gradient,
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  factory StudyTheme.fromCustom(CustomTheme c) => StudyTheme(
    id: 'custom:${c.id}',
    name: c.name,
    seed: Color(c.seedColor),
    mood: c.mood,
    gradientStrength: c.gradientStrength,
    bgPattern: c.bgPattern,
    cornerStyle: c.cornerStyle,
    brightnessPref: c.brightnessPref,
    bgImagePath: c.bgImagePath,
    isCustom: true,
  );
}

/// Built-in presets. Ids of the original six are unchanged so existing
/// settings keep working; names/seeds were refreshed for Study Desk.
final studyThemes = <StudyTheme>[
  StudyTheme(
    id: 'sakura',
    name: 'さくらミルク',
    seed: const Color(0xFFF49AC1),
    mood: 'fluffy',
  ),
  StudyTheme(
    id: 'soda',
    name: 'ソーダスカイ',
    seed: const Color(0xFF62B6E8),
    mood: 'fresh',
  ),
  StudyTheme(
    id: 'matcha',
    name: 'まっちゃラテ',
    seed: const Color(0xFF8BC48A),
    mood: 'fluffy',
  ),
  StudyTheme(
    id: 'lavender',
    name: 'ラベンダーミスト',
    seed: const Color(0xFFB39DDB),
    mood: 'stylish',
  ),
  StudyTheme(
    id: 'sunset',
    name: 'サンセットソルベ',
    seed: const Color(0xFFFF9E7D),
    mood: 'fresh',
  ),
  StudyTheme(
    id: 'mono',
    name: 'インクモノトーン',
    seed: const Color(0xFF6B7280),
    mood: 'mono',
    cornerStyle: 'standard',
  ),
  StudyTheme(
    id: 'mintchoco',
    name: 'ミントチョコ',
    seed: const Color(0xFF5FB8A6),
    mood: 'fresh',
  ),
  StudyTheme(
    id: 'beige',
    name: 'ベージュ文具',
    seed: const Color(0xFFC8A87E),
    mood: 'stylish',
    cornerStyle: 'standard',
  ),
  StudyTheme(
    id: 'navy',
    name: '夜空ネイビー',
    seed: const Color(0xFF4A5FA5),
    mood: 'solid',
    brightnessPref: 'dark',
  ),
  StudyTheme(
    id: 'lemon',
    name: 'レモンソーダ',
    seed: const Color(0xFFF2C94C),
    mood: 'fresh',
  ),
];

StudyTheme themeById(String? id) =>
    studyThemes.firstWhere((t) => t.id == id, orElse: () => studyThemes[1]);

/// The theme actually in effect: a custom theme when [AppSettings.themeId]
/// is 'custom:<id>' and it still exists, otherwise the preset.
StudyTheme resolveTheme(AppSettings? settings) {
  final id = settings?.themeId;
  if (settings != null && id != null && id.startsWith('custom:')) {
    final cid = id.substring('custom:'.length);
    for (final c in settings.customThemes) {
      if (c.id == cid) return StudyTheme.fromCustom(c);
    }
  }
  return themeById(id);
}

/// Effective brightness preference: a custom theme's own setting wins,
/// then the global one, then the legacy dark-mode flag.
String resolveBrightnessPref(AppSettings? settings, StudyTheme theme) {
  if (theme.isCustom && theme.brightnessPref != null) {
    return theme.brightnessPref!;
  }
  if (settings != null) return settings.themeModePref;
  return 'light';
}

ThemeMode themeModeFor(String pref) => switch (pref) {
  'dark' => ThemeMode.dark,
  'auto' => ThemeMode.system,
  _ => ThemeMode.light,
};

/// Subject color used everywhere (folders, covers, calendar, analytics,
/// flashcards). Known subjects keep their fixed color; custom subjects
/// get a stable pastel derived from the name so they still look designed.
Color subjectColor(String subject, {Color? fallback}) {
  final known = subjectColors[subject];
  if (known != null) return Color(known);
  if (fallback != null) return fallback;
  var hash = 0;
  for (final unit in subject.codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return HSLColor.fromAHSL(1, (hash % 360).toDouble(), 0.45, 0.55).toColor();
}

/// Small colored dot + label for a subject, shared across screens.
class SubjectChip extends StatelessWidget {
  const SubjectChip({super.key, required this.subject, this.compact = false});

  final String subject;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = subjectColor(subject);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            subject,
            style: TextStyle(
              fontSize: compact ? 11 : 12,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

/// Builds the Material 3 theme for a dress-up theme. Dark mode is a
/// theme-tinted dark gray (never pure black); paper colors are untouched.
ThemeData buildStudyTheme(
  StudyTheme t, {
  required bool dark,
  int? customTextColor,
  int? customBgColor,
}) {
  final tokens = StudyTokens.forTheme(t);
  final accent = t.accent;
  var scheme = ColorScheme.fromSeed(
    seedColor: accent,
    brightness: dark ? Brightness.dark : Brightness.light,
  );
  final hsl = HSLColor.fromColor(t.seed);
  final ink = customTextColor != null
      ? Color(customTextColor)
      : inkColor(t.seed, dark: dark);
  if (dark) {
    // Theme-tinted dark gray surfaces.
    Color tinted(double lightness, double sat) => hsl
        .withSaturation(math.min(hsl.saturation, sat))
        .withLightness(lightness)
        .toColor();
    scheme = scheme.copyWith(
      surface: tinted(0.11, 0.14),
      surfaceContainerLowest: tinted(0.09, 0.14),
      surfaceContainerLow: tinted(0.13, 0.13),
      surfaceContainer: tinted(0.15, 0.12),
      surfaceContainerHigh: tinted(0.18, 0.11),
      surfaceContainerHighest: tinted(0.21, 0.10),
      onSurface: ink,
      onSurfaceVariant: ink.withValues(alpha: 0.72),
      outlineVariant: tinted(0.26, 0.10),
    );
  } else {
    scheme = scheme.copyWith(
      surface: Color.alphaBlend(accent.withValues(alpha: 0.05), Colors.white),
      onSurface: ink,
      onSurfaceVariant: ink.withValues(alpha: 0.66),
    );
  }
  final cardColor = dark
      ? scheme.surfaceContainer
      : Color.alphaBlend(accent.withValues(alpha: 0.06), Colors.white);
  final borderColor = dark
      ? scheme.outlineVariant
      : accent.withValues(alpha: 0.16);
  final pill = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(tokens.pillRadius),
  );
  final baseText = ThemeData(
    brightness: dark ? Brightness.dark : Brightness.light,
  ).textTheme;
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    extensions: [tokens],
    // Transparent so the desk background pattern shows through; the
    // pattern layer paints the actual background color.
    scaffoldBackgroundColor: customBgColor != null
        ? Color(customBgColor)
        : Colors.transparent,
    canvasColor: scheme.surface,
    textTheme: baseText
        .apply(bodyColor: ink, displayColor: ink)
        .copyWith(
          titleLarge: baseText.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: 0.2,
          ),
          titleMedium: baseText.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
          labelLarge: baseText.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w800,
        color: ink,
        letterSpacing: 0.2,
      ),
      iconTheme: IconThemeData(color: ink),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: cardColor,
      shadowColor: accent.withValues(alpha: 0.25),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.cardRadius),
        side: BorderSide(color: borderColor),
      ),
      margin: EdgeInsets.zero,
    ),
    chipTheme: ChipThemeData(
      shape: pill,
      side: BorderSide.none,
      backgroundColor: dark
          ? scheme.surfaceContainerHigh
          : Color.alphaBlend(accent.withValues(alpha: 0.12), Colors.white),
      selectedColor: accent.withValues(alpha: 0.30),
      labelStyle: TextStyle(fontWeight: FontWeight.w600, color: ink),
      checkmarkColor: scheme.primary,
    ),
    searchBarTheme: SearchBarThemeData(
      elevation: const WidgetStatePropertyAll(0),
      textStyle: WidgetStatePropertyAll(TextStyle(color: ink)),
      hintStyle: WidgetStatePropertyAll(
        TextStyle(color: ink.withValues(alpha: 0.5)),
      ),
      backgroundColor: WidgetStatePropertyAll(cardColor),
      side: WidgetStatePropertyAll(BorderSide(color: borderColor)),
      shape: WidgetStatePropertyAll(pill),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 16),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: cardColor,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(tokens.cardRadius * 0.8),
        borderSide: BorderSide(color: borderColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(tokens.cardRadius * 0.8),
        borderSide: BorderSide(color: borderColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(tokens.cardRadius * 0.8),
        borderSide: BorderSide(color: scheme.primary, width: 2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: pill,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: pill,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        side: BorderSide(color: borderColor),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: pill,
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      shape: pill,
      elevation: 3,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: dark ? scheme.surfaceContainer : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.sheetRadius),
      ),
      titleTextStyle: TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w800,
        color: ink,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: dark ? scheme.surfaceContainer : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(tokens.sheetRadius),
        ),
      ),
      showDragHandle: true,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: dark ? scheme.surfaceContainerHigh : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.cardRadius * 0.8),
      ),
      elevation: 6,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? scheme.surfaceContainerHighest : ink,
      contentTextStyle: TextStyle(
        color: dark ? ink : Colors.white,
        fontWeight: FontWeight.w600,
      ),
      shape: pill,
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: Colors.transparent,
      indicatorColor: accent.withValues(alpha: 0.32),
      selectedIconTheme: IconThemeData(color: scheme.primary),
      selectedLabelTextStyle: TextStyle(
        color: scheme.primary,
        fontWeight: FontWeight.w700,
      ),
      unselectedIconTheme: IconThemeData(color: scheme.onSurfaceVariant),
      unselectedLabelTextStyle: TextStyle(color: scheme.onSurfaceVariant),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: cardColor,
      indicatorColor: accent.withValues(alpha: 0.32),
      elevation: 0,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          color: states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.onSurfaceVariant,
        ),
      ),
    ),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.cardRadius * 0.7),
      ),
      selectedTileColor: accent.withValues(alpha: 0.14),
      selectedColor: scheme.primary,
      iconColor: scheme.onSurfaceVariant,
    ),
    dividerTheme: DividerThemeData(color: borderColor, thickness: 1),
    sliderTheme: SliderThemeData(
      activeTrackColor: scheme.primary,
      thumbColor: scheme.primary,
      inactiveTrackColor: accent.withValues(alpha: 0.25),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Colors.white : null,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? scheme.primary : null,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        shape: pill,
        selectedBackgroundColor: accent.withValues(alpha: 0.30),
        selectedForegroundColor: ink,
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: scheme.primary,
      linearTrackColor: accent.withValues(alpha: 0.2),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: ink.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(10),
      ),
      textStyle: TextStyle(
        color: dark ? scheme.surface : Colors.white,
        fontSize: 12,
      ),
    ),
  );
}

/// The desk surface behind the whole app: solid / pale gradient / dots /
/// grid / photo, from the active theme. Static paint, repaint-isolated.
class DeskBackground extends StatelessWidget {
  const DeskBackground({
    super.key,
    required this.theme,
    this.imagePath,
    this.imageOpacity = 0.35,
    required this.child,
  });

  final StudyTheme theme;

  /// Photo background (theme image, or the legacy settings image).
  final String? imagePath;
  final double imageOpacity;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = dark
        ? HSLColor.fromColor(theme.seed)
              .withSaturation(
                math.min(HSLColor.fromColor(theme.seed).saturation, 0.14),
              )
              .withLightness(0.10)
              .toColor()
        : theme.background;
    final pattern = imagePath != null && File(imagePath!).existsSync()
        ? 'image'
        : theme.bgPattern;
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(
            painter: _DeskPainter(
              base: base,
              gradient: theme.gradient,
              accent: theme.accent,
              pattern: pattern,
              strength: theme.gradientStrength,
              dark: dark,
            ),
          ),
        ),
        if (pattern == 'image')
          RepaintBoundary(
            child: Opacity(
              opacity: imageOpacity.clamp(0.05, 0.9),
              child: Image.file(File(imagePath!), fit: BoxFit.cover),
            ),
          ),
        child,
      ],
    );
  }
}

class _DeskPainter extends CustomPainter {
  _DeskPainter({
    required this.base,
    required this.gradient,
    required this.accent,
    required this.pattern,
    required this.strength,
    required this.dark,
  });

  final Color base;
  final List<Color> gradient;
  final Color accent;
  final String pattern;
  final double strength;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = base);
    if (pattern == 'gradient' || pattern == 'image') {
      final colors = dark
          ? [
              for (final c in gradient)
                Color.lerp(base, c, 0.10 + 0.18 * strength)!,
            ]
          : gradient;
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            colors: colors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ).createShader(rect),
      );
      // Soften toward the base so text stays readable.
      canvas.drawRect(
        rect,
        Paint()..color = base.withValues(alpha: dark ? 0.55 : 0.62),
      );
    }
    final mark = Paint()..color = accent.withValues(alpha: dark ? 0.16 : 0.20);
    if (pattern == 'dots') {
      const step = 26.0;
      var row = 0;
      for (var y = step / 2; y < size.height; y += step, row++) {
        for (
          var x = step / 2 + (row.isOdd ? step / 2 : 0);
          x < size.width;
          x += step
        ) {
          canvas.drawCircle(Offset(x, y), 2.2, mark);
        }
      }
    } else if (pattern == 'grid') {
      const step = 28.0;
      mark.strokeWidth = 1;
      for (var x = step; x < size.width; x += step) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), mark);
      }
      for (var y = step; y < size.height; y += step) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), mark);
      }
    }
  }

  @override
  bool shouldRepaint(_DeskPainter old) =>
      old.base != base ||
      old.pattern != pattern ||
      old.strength != strength ||
      old.dark != dark ||
      old.accent != accent;
}

/// Shared empty state: pastel icon disc, title, hint, optional action.
class StudyEmptyState extends StatelessWidget {
  const StudyEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = StudyTokens.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(StudyTokens.spaceXl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                gradient: tokens.linearGradient,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 38, color: scheme.primary),
            ),
            const SizedBox(height: StudyTokens.spaceLg),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            if (message != null) ...[
              const SizedBox(height: StudyTokens.spaceSm),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.onSurfaceVariant, height: 1.5),
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: StudyTokens.spaceLg),
              FilledButton.icon(
                onPressed: onAction,
                icon: const Icon(Icons.add),
                label: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
