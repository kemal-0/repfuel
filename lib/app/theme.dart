import 'package:custom_tracker/app/brand.dart';
import 'package:flutter/material.dart';

class _Tones {
  const _Tones({
    required this.primary,
    required this.onPrimary,
    required this.secondary,
    required this.tertiary,
    required this.surface,
    required this.low,
    required this.mid,
    required this.high,
    required this.onSurface,
    required this.variant,
    required this.outline,
    required this.outlineVariant,
  });

  final Color primary;
  final Color onPrimary;
  final Color secondary;
  final Color tertiary;
  final Color surface;
  final Color low;
  final Color mid;
  final Color high;
  final Color onSurface;
  final Color variant;
  final Color outline;
  final Color outlineVariant;
}

enum AppPalette {
  mango(
    'Mango',
    _Tones(
      primary: Color(0xFFF2542D),
      onPrimary: Color(0xFFFFFFFF),
      secondary: Color(0xFF8A5A44),
      tertiary: Color(0xFF7A4DE8),
      surface: Color(0xFFFFFAF5),
      low: Color(0xFFFFF1E6),
      mid: Color(0xFFFCE9DA),
      high: Color(0xFFF7DFCC),
      onSurface: Color(0xFF26160F),
      variant: Color(0xFF6E564B),
      outline: Color(0xFFA38C80),
      outlineVariant: Color(0xFFF0DCCD),
    ),
    _Tones(
      primary: Color(0xFFFF8A65),
      onPrimary: Color(0xFF3A1206),
      secondary: Color(0xFFD9B4A3),
      tertiary: Color(0xFFB79CFF),
      surface: Color(0xFF17110E),
      low: Color(0xFF211814),
      mid: Color(0xFF2A1F1A),
      high: Color(0xFF342721),
      onSurface: Color(0xFFF7EAE3),
      variant: Color(0xFFC2ABA0),
      outline: Color(0xFF8C7569),
      outlineVariant: Color(0xFF3E302A),
    ),
    Color(0xFFFF2E7E),
  ),
  lagoon(
    'Lagoon',
    _Tones(
      primary: Color(0xFF1463FF),
      onPrimary: Color(0xFFFFFFFF),
      secondary: Color(0xFF4F6687),
      tertiary: Color(0xFFFF7A1A),
      surface: Color(0xFFF7FAFF),
      low: Color(0xFFEDF3FF),
      mid: Color(0xFFE4ECFB),
      high: Color(0xFFD9E3F6),
      onSurface: Color(0xFF101A2B),
      variant: Color(0xFF4D5B71),
      outline: Color(0xFF8393AB),
      outlineVariant: Color(0xFFD6E0F0),
    ),
    _Tones(
      primary: Color(0xFF7FA8FF),
      onPrimary: Color(0xFF071B45),
      secondary: Color(0xFFA9BAD6),
      tertiary: Color(0xFFFFAE73),
      surface: Color(0xFF0D121C),
      low: Color(0xFF131A27),
      mid: Color(0xFF192232),
      high: Color(0xFF212B3D),
      onSurface: Color(0xFFE6EDF9),
      variant: Color(0xFFA3B0C6),
      outline: Color(0xFF6B7891),
      outlineVariant: Color(0xFF283349),
    ),
    Color(0xFF00C9A7),
  ),
  berry(
    'Berry',
    _Tones(
      primary: Color(0xFF7B3FF2),
      onPrimary: Color(0xFFFFFFFF),
      secondary: Color(0xFF6B5A86),
      tertiary: Color(0xFF00A58E),
      surface: Color(0xFFFCF9FF),
      low: Color(0xFFF4EEFF),
      mid: Color(0xFFEDE5FC),
      high: Color(0xFFE4DAF7),
      onSurface: Color(0xFF1D1530),
      variant: Color(0xFF5E5373),
      outline: Color(0xFF9688AD),
      outlineVariant: Color(0xFFE3D9F5),
    ),
    _Tones(
      primary: Color(0xFFB79CFF),
      onPrimary: Color(0xFF250B5C),
      secondary: Color(0xFFC5B8DB),
      tertiary: Color(0xFF5FD9C3),
      surface: Color(0xFF130F1C),
      low: Color(0xFF1A1526),
      mid: Color(0xFF221B31),
      high: Color(0xFF2B233D),
      onSurface: Color(0xFFEFE9FA),
      variant: Color(0xFFB4A9C9),
      outline: Color(0xFF7C7092),
      outlineVariant: Color(0xFF342B48),
    ),
    Color(0xFFFF4D8D),
  ),
  graphite(
    'Graphite',
    _Tones(
      primary: Color(0xFF2B2D31),
      onPrimary: Color(0xFFFFFFFF),
      secondary: Color(0xFF5C6470),
      tertiary: Color(0xFF8A6A2F),
      surface: Color(0xFFFAFAF8),
      low: Color(0xFFF2F2EF),
      mid: Color(0xFFECECE8),
      high: Color(0xFFE4E4DF),
      onSurface: Color(0xFF1B1C1E),
      variant: Color(0xFF5A5D63),
      outline: Color(0xFF8B8E94),
      outlineVariant: Color(0xFFD6D6D1),
    ),
    _Tones(
      primary: Color(0xFFE6E6E2),
      onPrimary: Color(0xFF1B1C1E),
      secondary: Color(0xFFA8AEB8),
      tertiary: Color(0xFFD2B27A),
      surface: Color(0xFF141516),
      low: Color(0xFF1B1C1E),
      mid: Color(0xFF212325),
      high: Color(0xFF2A2C2F),
      onSurface: Color(0xFFE8E8E4),
      variant: Color(0xFFA9ACB2),
      outline: Color(0xFF74777D),
      outlineVariant: Color(0xFF33363A),
    ),
    Color(0xFF8A6A2F),
  ),
  forest(
    'Forest',
    _Tones(
      primary: Color(0xFF2F5D50),
      onPrimary: Color(0xFFFFFFFF),
      secondary: Color(0xFF5B6F66),
      tertiary: Color(0xFF9A6B2E),
      surface: Color(0xFFF8F8F3),
      low: Color(0xFFF0F1EA),
      mid: Color(0xFFE9EBE2),
      high: Color(0xFFE1E4D9),
      onSurface: Color(0xFF1A1F1C),
      variant: Color(0xFF56605A),
      outline: Color(0xFF87918B),
      outlineVariant: Color(0xFFD3D8CD),
    ),
    _Tones(
      primary: Color(0xFF8FC1AE),
      onPrimary: Color(0xFF10261F),
      secondary: Color(0xFFA5B8AE),
      tertiary: Color(0xFFD9B27E),
      surface: Color(0xFF111614),
      low: Color(0xFF171D1A),
      mid: Color(0xFF1D2420),
      high: Color(0xFF252D28),
      onSurface: Color(0xFFE4E9E5),
      variant: Color(0xFFA3ADA7),
      outline: Color(0xFF6F7973),
      outlineVariant: Color(0xFF2F3833),
    ),
    Color(0xFF6FA86B),
  ),
  clay(
    'Clay',
    _Tones(
      primary: Color(0xFFA5532F),
      onPrimary: Color(0xFFFFFFFF),
      secondary: Color(0xFF7A645A),
      tertiary: Color(0xFF3F6B7A),
      surface: Color(0xFFFBF8F4),
      low: Color(0xFFF4EFE8),
      mid: Color(0xFFEEE7DE),
      high: Color(0xFFE6DED3),
      onSurface: Color(0xFF221C18),
      variant: Color(0xFF655A52),
      outline: Color(0xFF978B82),
      outlineVariant: Color(0xFFDED5CA),
    ),
    _Tones(
      primary: Color(0xFFE3A583),
      onPrimary: Color(0xFF3A1C0D),
      secondary: Color(0xFFBCA99E),
      tertiary: Color(0xFF93BFCF),
      surface: Color(0xFF171310),
      low: Color(0xFF1E1915),
      mid: Color(0xFF251F1A),
      high: Color(0xFF2E2721),
      onSurface: Color(0xFFEDE6DF),
      variant: Color(0xFFB1A79E),
      outline: Color(0xFF7E746C),
      outlineVariant: Color(0xFF3A322B),
    ),
    Color(0xFFE0913A),
  ),
  harbor(
    'Harbor',
    _Tones(
      primary: Color(0xFF2F4B6E),
      onPrimary: Color(0xFFFFFFFF),
      secondary: Color(0xFF5C6B7D),
      tertiary: Color(0xFF8A5A44),
      surface: Color(0xFFF7F8FA),
      low: Color(0xFFEFF1F4),
      mid: Color(0xFFE8EBEF),
      high: Color(0xFFE0E4EA),
      onSurface: Color(0xFF1A1E24),
      variant: Color(0xFF565E69),
      outline: Color(0xFF868F9B),
      outlineVariant: Color(0xFFD2D8E0),
    ),
    _Tones(
      primary: Color(0xFF9DB7D5),
      onPrimary: Color(0xFF14263B),
      secondary: Color(0xFFA9B5C4),
      tertiary: Color(0xFFD4A78F),
      surface: Color(0xFF11141A),
      low: Color(0xFF171B21),
      mid: Color(0xFF1D2229),
      high: Color(0xFF252B33),
      onSurface: Color(0xFFE3E7EC),
      variant: Color(0xFFA2ABB6),
      outline: Color(0xFF6E7783),
      outlineVariant: Color(0xFF2E353E),
    ),
    Color(0xFF3E9BB5),
  );

  const AppPalette(this.label, this._light, this._dark, this.accent);

  final String label;
  final _Tones _light;
  final _Tones _dark;
  final Color accent;

  Color swatch(Brightness brightness) =>
      (brightness == Brightness.dark ? _dark : _light).primary;

  ThemeData theme(Brightness brightness) {
    final tones = brightness == Brightness.dark ? _dark : _light;
    final dark = brightness == Brightness.dark;
    Color tint(Color color) =>
        Color.alphaBlend(color.withValues(alpha: 0.16), tones.surface);

    final scheme = ColorScheme(
      brightness: brightness,
      primary: tones.primary,
      onPrimary: tones.onPrimary,
      primaryContainer: tint(tones.primary),
      onPrimaryContainer: tones.onSurface,
      secondary: tones.secondary,
      onSecondary: tones.onPrimary,
      secondaryContainer: tint(tones.secondary),
      onSecondaryContainer: tones.onSurface,
      tertiary: tones.tertiary,
      onTertiary: tones.onPrimary,
      tertiaryContainer: tint(tones.tertiary),
      onTertiaryContainer: tones.onSurface,
      error: dark ? const Color(0xFFF2B8B5) : const Color(0xFFB3261E),
      onError: dark ? const Color(0xFF601410) : const Color(0xFFFFFFFF),
      surface: tones.surface,
      onSurface: tones.onSurface,
      onSurfaceVariant: tones.variant,
      surfaceContainerLowest: tones.surface,
      surfaceContainerLow: tones.low,
      surfaceContainer: tones.mid,
      surfaceContainerHigh: tones.high,
      surfaceContainerHighest: tones.high,
      surfaceTint: Colors.transparent,
      outline: tones.outline,
      outlineVariant: tones.outlineVariant,
    );

    final corners = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    );
    final base = ThemeData(brightness: brightness).textTheme;
    TextStyle? bold(TextStyle? style, FontWeight weight, [double? spacing]) =>
        style?.copyWith(fontWeight: weight, letterSpacing: spacing);

    return ThemeData(
      colorScheme: scheme,
      extensions: [
        Brand(
          gradient: [tones.primary, accent],
          onGradient: Colors.white,
          protein: dark ? const Color(0xFFFF8A80) : const Color(0xFFE5484D),
          carbs: dark ? const Color(0xFFFFD166) : const Color(0xFFE09B00),
          fat: dark ? const Color(0xFF6EE7D2) : const Color(0xFF0FA58C),
          success: dark ? const Color(0xFF7CE38B) : const Color(0xFF1F9D45),
        ),
      ],
      textTheme: base.copyWith(
        displayLarge: bold(base.displayLarge, FontWeight.w800, -1.5),
        displayMedium: bold(base.displayMedium, FontWeight.w800, -1),
        displaySmall: bold(base.displaySmall, FontWeight.w800, -0.5),
        headlineLarge: bold(base.headlineLarge, FontWeight.w800, -0.5),
        headlineMedium: bold(base.headlineMedium, FontWeight.w800, -0.5),
        headlineSmall: bold(base.headlineSmall, FontWeight.w700),
        titleLarge: bold(base.titleLarge, FontWeight.w700),
        titleMedium: bold(base.titleMedium, FontWeight.w700),
        titleSmall: bold(base.titleSmall, FontWeight.w600),
        labelLarge: bold(base.labelLarge, FontWeight.w700),
      ),
      scaffoldBackgroundColor: tones.surface,
      dividerTheme: DividerThemeData(color: tones.outlineVariant, space: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: tones.surface,
        foregroundColor: tones.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: bold(base.titleLarge, FontWeight.w800)?.copyWith(
          color: tones.onSurface,
        ),
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: BorderSide(color: tones.outlineVariant),
        selectedColor: tint(tones.primary),
        labelStyle: TextStyle(color: tones.onSurface),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: tones.surface,
        indicatorColor: tint(tones.primary),
        elevation: 0,
        height: 64,
      ),
      cardTheme: CardThemeData(
        color: tones.low,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: tones.outlineVariant),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: tones.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: tones.surface,
        modalBackgroundColor: tones.surface,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: corners,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: tones.primary,
        foregroundColor: tones.onPrimary,
        elevation: 3,
        highlightElevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: corners,
          minimumSize: const Size(64, 48),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: corners,
          minimumSize: const Size(64, 48),
        ),
      ),
    );
  }
}
