import 'package:flutter/material.dart';

/// A dress-up theme preset. Adding a preset here automatically makes it
/// selectable in Settings (着せ替え).
class StudyTheme {
  const StudyTheme({
    required this.id,
    required this.name,
    required this.seed,
    required this.gradient,
    required this.background,
  });

  final String id;
  final String name;
  final Color seed;

  /// Two-stop gradient used for headers, covers and accents.
  final List<Color> gradient;

  /// Light-mode scaffold background tint.
  final Color background;

  LinearGradient get linearGradient => LinearGradient(
    colors: gradient,
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

const studyThemes = <StudyTheme>[
  // All presets are pale pastels (sakura-like): light gradient and
  // background, with a slightly deeper seed kept only as a readable
  // accent for icons and selected states.
  StudyTheme(
    id: 'sakura',
    name: 'さくらピンク',
    seed: Color(0xFFE87FA2),
    gradient: [Color(0xFFFFD9E4), Color(0xFFFFC2D4), Color(0xFFE7C6F5)],
    background: Color(0xFFFFF7F9),
  ),
  StudyTheme(
    id: 'soda',
    name: 'ソーダブルー',
    seed: Color(0xFF5FA8D3),
    gradient: [Color(0xFFD6F0FF), Color(0xFFBDE3FA), Color(0xFFC9D7FA)],
    background: Color(0xFFF5FAFF),
  ),
  StudyTheme(
    id: 'matcha',
    name: 'まっちゃグリーン',
    seed: Color(0xFF6FBF87),
    gradient: [Color(0xFFDDF3DF), Color(0xFFC4EAD0), Color(0xFFC8EDE6)],
    background: Color(0xFFF6FCF7),
  ),
  StudyTheme(
    id: 'lavender',
    name: 'ラベンダー',
    seed: Color(0xFF9B86D9),
    gradient: [Color(0xFFE6DEFA), Color(0xFFD5C8F5), Color(0xFFC9DDF7)],
    background: Color(0xFFF9F7FF),
  ),
  StudyTheme(
    id: 'sunset',
    name: 'サンセット',
    seed: Color(0xFFF0A868),
    gradient: [Color(0xFFFFE8D2), Color(0xFFFFD3B3), Color(0xFFFFC9D6)],
    background: Color(0xFFFFFAF4),
  ),
  StudyTheme(
    id: 'mono',
    name: 'モノトーン',
    seed: Color(0xFF7E97A6),
    gradient: [Color(0xFFE8EEF1), Color(0xFFD3DDE3), Color(0xFFC2CED6)],
    background: Color(0xFFF8FAFB),
  ),
];

StudyTheme themeById(String? id) =>
    studyThemes.firstWhere((t) => t.id == id, orElse: () => studyThemes[1]);

/// Builds the Material theme for a preset. Dark mode keeps the same seed
/// so the dress-up color survives the switch.
ThemeData buildStudyTheme(
  StudyTheme t, {
  required bool dark,
  int? customTextColor,
  int? customBgColor,
}) {
  final scheme = ColorScheme.fromSeed(
    seedColor: t.seed,
    brightness: dark ? Brightness.dark : Brightness.light,
  );
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    scaffoldBackgroundColor: customBgColor != null
        ? Color(customBgColor)
        : dark
        ? const Color(0xFF14161C)
        : t.background,
    textTheme: customTextColor == null
        ? null
        : ThemeData(brightness: dark ? Brightness.dark : Brightness.light)
              .textTheme
              .apply(
                bodyColor: Color(customTextColor),
                displayColor: Color(customTextColor),
              ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w800,
        color: customTextColor != null
            ? Color(customTextColor)
            : scheme.onSurface,
        letterSpacing: 0.2,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: dark
          ? const Color(0xFF1E2129)
          : Color.alphaBlend(t.seed.withValues(alpha: 0.07), Colors.white),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: dark ? const Color(0xFF2C303C) : const Color(0x14000000),
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      side: BorderSide.none,
      backgroundColor: dark
          ? const Color(0xFF232733)
          : Color.alphaBlend(t.seed.withValues(alpha: 0.10), Colors.white),
      selectedColor: t.seed.withValues(alpha: 0.28),
      labelStyle: TextStyle(
        fontWeight: FontWeight.w600,
        color: customTextColor != null
            ? Color(customTextColor)
            : scheme.onSurface,
      ),
      checkmarkColor: t.seed,
    ),
    searchBarTheme: SearchBarThemeData(
      elevation: const WidgetStatePropertyAll(0),
      textStyle: WidgetStatePropertyAll(TextStyle(color: scheme.onSurface)),
      hintStyle: WidgetStatePropertyAll(
        TextStyle(color: scheme.onSurface.withValues(alpha: 0.55)),
      ),
      backgroundColor: WidgetStatePropertyAll(
        dark
            ? const Color(0xFF1E2129)
            : Color.alphaBlend(t.seed.withValues(alpha: 0.10), Colors.white),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: dark
          ? const Color(0xFF191C24)
          : Color.alphaBlend(t.seed.withValues(alpha: 0.10), Colors.white),
      indicatorColor: t.seed.withValues(alpha: 0.30),
      selectedIconTheme: IconThemeData(color: scheme.primary),
      selectedLabelTextStyle: TextStyle(
        color: scheme.primary,
        fontWeight: FontWeight.w700,
      ),
      unselectedIconTheme: IconThemeData(color: scheme.onSurfaceVariant),
      unselectedLabelTextStyle: TextStyle(color: scheme.onSurfaceVariant),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark
          ? const Color(0xFF191C24)
          : Color.alphaBlend(t.seed.withValues(alpha: 0.10), Colors.white),
      indicatorColor: t.seed.withValues(alpha: 0.30),
      elevation: 0,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          color: states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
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
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      elevation: 3,
    ),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      selectedTileColor: t.seed.withValues(alpha: 0.12),
      selectedColor: scheme.primary,
    ),
  );
}
