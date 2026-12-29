import 'package:flutter/material.dart';

/// Colours with a fixed meaning, the same in both themes.
abstract final class BrandInk {
  /// Stamp-pad blue of the sidebar and the brand.
  static const deep = Color(0xFF14265E);
  static const deepRaised = Color(0xFF22387D);
  static const onDeep = Color(0xFFFFFFFF);
  static const onDeepMuted = Color(0xFFB9C5EC);
}

/// Paper neutrals with stamp-ink blue; black is kept for redaction and red
/// for deletion.
ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  Color pick(int light, int night) => Color(dark ? night : light);
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF1F3A8A),
    brightness: brightness,
  ).copyWith(
    primary: pick(0xFF1F3A8A, 0xFFAFC1FF),
    onPrimary: pick(0xFFFFFFFF, 0xFF0B1A4A),
    primaryContainer: pick(0xFFE2E8F8, 0xFF25325A),
    onPrimaryContainer: pick(0xFF14265E, 0xFFDCE4FF),
    secondaryContainer: pick(0xFFDCE4F8, 0xFF2A3860),
    onSecondaryContainer: pick(0xFF14265E, 0xFFDCE4FF),
    surface: pick(0xFFF5F6FA, 0xFF10141F),
    onSurface: pick(0xFF141B2E, 0xFFEDF0F8),
    onSurfaceVariant: pick(0xFF4B556E, 0xFFB3BCD0),
    surfaceContainerLow: pick(0xFFFFFFFF, 0xFF181E2C),
    surfaceContainerHighest: pick(0xFFDFE4EF, 0xFF0B0E16),
    outline: pick(0xFF7C88A3, 0xFF6E7C99),
    outlineVariant: pick(0xFFD5DBE8, 0xFF2C364B),
  );
  const shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(8)));
  const minSize = Size(48, 48);
  const label = TextStyle(
      fontFamily: 'Public Sans', fontSize: 15, fontWeight: FontWeight.w600);
  const tight = TextStyle(letterSpacing: 0);
  final base = ThemeData(
    colorScheme: scheme,
    // Public Sans is drawn wide enough without Material's extra spacing.
    textTheme: const TextTheme(
      titleSmall: tight,
      bodyLarge: tight,
      bodyMedium: tight,
      bodySmall: tight,
      labelLarge: tight,
      labelMedium: tight,
      labelSmall: tight,
    ),
    fontFamily: 'Public Sans',
    fontFamilyFallback: const ['Segoe UI', 'Roboto', 'SF Pro Text'],
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface, scrolledUnderElevation: 0),
    dividerTheme:
        DividerThemeData(color: scheme.outlineVariant, thickness: 1, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerLow,
      border: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(8))),
      enabledBorder: OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radius.circular(8)),
          borderSide: BorderSide(color: scheme.outline)),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
            minimumSize: minSize, shape: shape, textStyle: label)),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
            minimumSize: minSize, shape: shape, textStyle: label)),
  );
  TextStyle? head(TextStyle? s, double size, [FontWeight w = FontWeight.w700]) =>
      s?.copyWith(
          fontFamily: 'Archivo',
          fontSize: size,
          fontWeight: w,
          height: 1.12,
          letterSpacing: 0);
  final t = base.textTheme;
  return base.copyWith(
    textTheme: t.copyWith(
      displaySmall: head(t.displaySmall, 46)?.copyWith(height: 1.02),
      headlineMedium: head(t.headlineMedium, 32),
      headlineSmall: head(t.headlineSmall, 28),
      titleLarge: head(t.titleLarge, 21),
      titleMedium: head(t.titleMedium, 18, FontWeight.w600),
      titleSmall: t.titleSmall
          ?.copyWith(fontSize: 15, fontWeight: FontWeight.w600, height: 1.25),
    ),
  );
}
