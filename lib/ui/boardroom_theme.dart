import 'package:flutter/material.dart';

abstract final class BoardroomColors {
  static const background = Color(0xFF0D0D0E);
  static const surface = Color(0xFF171718);
  static const surfaceHigh = Color(0xFF222021);
  static const wine = Color(0xFF7C1E1E);
  static const wineBright = Color(0xFFA52A25);
  static const gold = Color(0xFFE4BD78);
  static const goldMuted = Color(0xFF8E7349);
  static const text = Color(0xFFF1ECE4);
  static const textMuted = Color(0xFF9C9892);
  static const alive = Color(0xFF79C66B);
  static const danger = Color(0xFFD95952);
}

ThemeData buildBoardroomTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: BoardroomColors.wine,
        brightness: Brightness.dark,
        surface: BoardroomColors.surface,
      ).copyWith(
        primary: BoardroomColors.gold,
        onPrimary: const Color(0xFF291C0B),
        secondary: BoardroomColors.wineBright,
        onSecondary: Colors.white,
        error: BoardroomColors.danger,
      );
  return ThemeData(
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: BoardroomColors.background,
    fontFamily: 'sans-serif',
    appBarTheme: const AppBarTheme(
      backgroundColor: BoardroomColors.background,
      foregroundColor: BoardroomColors.text,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: BoardroomColors.text,
        fontFamily: 'serif',
        fontSize: 22,
        fontWeight: FontWeight.w600,
      ),
    ),
    cardTheme: CardThemeData(
      color: BoardroomColors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0xFF2C2927)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: BoardroomColors.surfaceHigh,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFF383330)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: BoardroomColors.gold),
      ),
      labelStyle: const TextStyle(color: BoardroomColors.textMuted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: BoardroomColors.wine,
        foregroundColor: const Color(0xFFFFE5B0),
        minimumSize: const Size.fromHeight(54),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: BoardroomColors.gold,
        minimumSize: const Size.fromHeight(50),
        side: const BorderSide(color: BoardroomColors.goldMuted),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      ),
    ),
    dividerColor: const Color(0xFF2D2927),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: BoardroomColors.surfaceHigh,
      contentTextStyle: TextStyle(color: BoardroomColors.text),
    ),
  );
}
