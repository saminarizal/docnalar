import 'package:flutter/material.dart';

/// Paper neutrals with stamp-ink blue; red is kept for redaction and deletion.
ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF1F3A8A),
    brightness: brightness,
  ).copyWith(
    primary: dark ? const Color(0xFFAFC1FF) : const Color(0xFF1F3A8A),
    onPrimary: dark ? const Color(0xFF0B1A4A) : Colors.white,
    surface: dark ? const Color(0xFF14161B) : const Color(0xFFFAFAF7),
    surfaceContainerLow:
        dark ? const Color(0xFF1B1E25) : const Color(0xFFFFFFFF),
    surfaceContainerHighest:
        dark ? const Color(0xFF2A2E38) : const Color(0xFFE7E8E3),
  );
  const shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(10)));
  const minSize = Size(48, 48);
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(10))),
    ),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: minSize, shape: shape)),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(minimumSize: minSize, shape: shape)),
  );
}
