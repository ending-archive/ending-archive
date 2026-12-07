import 'package:material_ui/material_ui.dart';

/// Editorial, warm "archive" look: ink on parchment, oxblood / amber accents.
abstract final class AppTheme {
  static const _serif = TextStyle(
      fontFamily: 'serif', fontWeight: FontWeight.w600, letterSpacing: .3);

  static ThemeData light() => _build(
        Brightness.light,
        bg: const Color(0xFFF4EEE3),
        ink: const Color(0xFF2A211B),
        surface: const Color(0xFFEBE2D0),
        accent: const Color(0xFF8C3B2A),
      );

  static ThemeData dark() => _build(
        Brightness.dark,
        bg: const Color(0xFF14110F),
        ink: const Color(0xFFE6DCCB),
        surface: const Color(0xFF1F1A16),
        accent: const Color(0xFFD2A35F),
      );

  static ThemeData _build(Brightness b,
      {required Color bg,
      required Color ink,
      required Color surface,
      required Color accent}) {
    final scheme =
        ColorScheme.fromSeed(seedColor: accent, brightness: b).copyWith(
      primary: accent,
      surface: bg,
      onSurface: ink,
      surfaceContainerHighest: surface,
      outlineVariant: ink.withValues(alpha: .18),
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: _serif.copyWith(fontSize: 22, color: ink),
        shape: Border(bottom: BorderSide(color: ink.withValues(alpha: .15))),
      ),
      drawerTheme: DrawerThemeData(backgroundColor: bg),
      navigationDrawerTheme: NavigationDrawerThemeData(
        backgroundColor: bg,
        indicatorColor: accent.withValues(alpha: .18),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: bg,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          side: BorderSide(color: ink.withValues(alpha: .2)),
        ),
      ),
      chipTheme:
          ChipThemeData(side: BorderSide(color: ink.withValues(alpha: .25))),
    );
  }
}
