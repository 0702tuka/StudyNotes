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
  StudyTheme(
    id: 'sakura',
    name: 'さくらピンク',
    seed: Color(0xFFEC5F8F),
    gradient: [Color(0xFFFF8FB1), Color(0xFFFF6B9D), Color(0xFFC86DD7)],
    background: Color(0xFFFFF5F8),
  ),
  StudyTheme(
    id: 'soda',
    name: 'ソーダブルー',
    seed: Color(0xFF2E9BE6),
    gradient: [Color(0xFF4FC3F7), Color(0xFF2E9BE6), Color(0xFF5E7CE2)],
    background: Color(0xFFF2F9FF),
  ),
  StudyTheme(
    id: 'matcha',
    name: 'まっちゃグリーン',
    seed: Color(0xFF3FA46A),
    gradient: [Color(0xFF7ED491), Color(0xFF3FA46A), Color(0xFF2E8B8B)],
    background: Color(0xFFF3FBF4),
  ),
  StudyTheme(
    id: 'lavender',
    name: 'ラベンダー',
    seed: Color(0xFF8B6FD8),
    gradient: [Color(0xFFB39DDB), Color(0xFF8B6FD8), Color(0xFF6A8FE0)],
    background: Color(0xFFF7F4FF),
  ),
  StudyTheme(
    id: 'sunset',
    name: 'サンセット',
    seed: Color(0xFFF0763C),
    gradient: [Color(0xFFFFB74D), Color(0xFFF0763C), Color(0xFFE84E7A)],
    background: Color(0xFFFFF7F0),
  ),
  StudyTheme(
    id: 'mono',
    name: 'モノトーン',
    seed: Color(0xFF455A64),
    gradient: [Color(0xFF78909C), Color(0xFF455A64), Color(0xFF263238)],
    background: Color(0xFFF5F7F8),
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
      color: dark ? const Color(0xFF1E2129) : Colors.white,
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
      backgroundColor: dark ? const Color(0xFF232733) : Colors.white,
      selectedColor: t.seed.withValues(alpha: 0.18),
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
        dark ? const Color(0xFF1E2129) : Colors.white,
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: dark ? const Color(0xFF191C24) : Colors.white,
      indicatorColor: t.seed.withValues(alpha: 0.18),
      selectedIconTheme: IconThemeData(color: t.seed),
      selectedLabelTextStyle: TextStyle(
        color: t.seed,
        fontWeight: FontWeight.w700,
      ),
      unselectedIconTheme: IconThemeData(color: scheme.onSurfaceVariant),
      unselectedLabelTextStyle: TextStyle(color: scheme.onSurfaceVariant),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark ? const Color(0xFF191C24) : Colors.white,
      indicatorColor: t.seed.withValues(alpha: 0.18),
      elevation: 0,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          color: states.contains(WidgetState.selected)
              ? t.seed
              : scheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? t.seed
              : scheme.onSurfaceVariant,
        ),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: t.seed,
      foregroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      elevation: 3,
    ),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      selectedTileColor: t.seed.withValues(alpha: 0.12),
      selectedColor: t.seed,
    ),
  );
}
