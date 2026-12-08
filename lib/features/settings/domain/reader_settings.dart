import 'package:material_ui/material_ui.dart';

enum ReaderTheme { paper, sepia, dark }

enum ReaderFont { sans, serif, mono }

enum ReaderAlign { left, justified }

final Expando<ThemeData> _chromeThemeCache = Expando<ThemeData>('chromeTheme');

@immutable
class ReaderPalette {
  const ReaderPalette(this.bg, this.ink, this.muted, this.surface, this.accent,
      this.brightness);
  final Color bg, ink, muted, surface, accent;
  final Brightness brightness;

  ThemeData chromeTheme() => _chromeThemeCache[this] ??= _buildChromeTheme();

  ThemeData _buildChromeTheme() => ThemeData(
        useMaterial3: true,
        brightness: brightness,
        scaffoldBackgroundColor: bg,
        colorScheme:
            ColorScheme.fromSeed(seedColor: accent, brightness: brightness)
                .copyWith(
          primary: accent,
          surface: bg,
          onSurface: ink,
          surfaceContainerHighest: surface,
        ),
        bottomSheetTheme: BottomSheetThemeData(backgroundColor: bg),
      );
}

extension ReaderThemeX on ReaderTheme {
  ReaderPalette get palette => switch (this) {
        ReaderTheme.paper => const ReaderPalette(
            Color(0xFFF7F1E3),
            Color(0xFF2B241D),
            Color(0xFF8A7D6C),
            Color(0xFFEDE4D0),
            Color(0xFF8C3B2A),
            Brightness.light),
        ReaderTheme.sepia => const ReaderPalette(
            Color(0xFFF0E0C4),
            Color(0xFF4A3622),
            Color(0xFF8D7557),
            Color(0xFFE6D2AB),
            Color(0xFF8A4B1F),
            Brightness.light),
        ReaderTheme.dark => const ReaderPalette(
            Color(0xFF14110F),
            Color(0xFFE3D8C6),
            Color(0xFF8E8372),
            Color(0xFF1F1A16),
            Color(0xFFD2A35F),
            Brightness.dark),
      };
}

extension ReaderFontX on ReaderFont {
  String get family => switch (this) {
        ReaderFont.sans => 'sans-serif',
        ReaderFont.serif => 'serif',
        ReaderFont.mono => 'monospace',
      };
}

@immutable
class ReaderSettings {
  const ReaderSettings({
    this.theme = ReaderTheme.paper,
    this.font = ReaderFont.serif,
    this.align = ReaderAlign.left,
    this.fontSize = 18,
    this.lineHeight = 1.6,
    this.hPad = 20,
    this.vPad = 10,
  });

  final ReaderTheme theme;
  final ReaderFont font;
  final ReaderAlign align;
  final double fontSize, lineHeight, hPad, vPad;

  ReaderSettings copyWith({
    ReaderTheme? theme,
    ReaderFont? font,
    ReaderAlign? align,
    double? fontSize,
    double? lineHeight,
    double? hPad,
    double? vPad,
  }) =>
      ReaderSettings(
        theme: theme ?? this.theme,
        font: font ?? this.font,
        align: align ?? this.align,
        fontSize: fontSize ?? this.fontSize,
        lineHeight: lineHeight ?? this.lineHeight,
        hPad: hPad ?? this.hPad,
        vPad: vPad ?? this.vPad,
      );

  bool layoutDiffers(ReaderSettings o) =>
      font != o.font ||
      fontSize != o.fontSize ||
      lineHeight != o.lineHeight ||
      hPad != o.hPad ||
      vPad != o.vPad ||
      align != o.align;
}
