import 'package:flutter/material.dart';

// Light sky-blue palette shared by the whole app.
const ink = Color(0xFF14324A);
const inkSoft = Color(0xFF4F6B82);
const accent = Color(0xFF0277BD);
const lineBlue = Color(0xFFD3EAF9);
const pageTop = Color(0xFFDCF1FF);
const pageBottom = Color(0xFFF8FCFF);
const winGreen = Color(0xFF12805C);
const warnOrange = Color(0xFFB45309);

ThemeData appTheme(TextTheme textTheme) {
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF29B6F6),
  ).copyWith(primary: accent, surface: Colors.white, onSurface: ink);
  final rounded = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(16),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    textTheme: textTheme.apply(bodyColor: ink, displayColor: ink),
    scaffoldBackgroundColor: pageBottom,
    appBarTheme: const AppBarTheme(
      backgroundColor: pageTop,
      foregroundColor: ink,
      centerTitle: true,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: lineBlue),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.white,
      side: const BorderSide(color: lineBlue),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: rounded),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: accent,
      foregroundColor: Colors.white,
    ),
  );
}
