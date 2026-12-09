import 'package:flutter/material.dart';

/// Palette lifted from the live Yovia app: #0d0e12 ground, slate #5d7186,
/// gold #c9a14a, IBM Plex Sans Arabic.
class YoviaColors {
  static const bg = Color(0xFF0D0E12);
  static const surface = Color(0xFF14161D);
  static const surface2 = Color(0xFF1B1E27);
  static const hair = Color(0xFF23262F);
  static const text = Color(0xFFE8E9EE);
  static const muted = Color(0xFF8B8FA4);
  static const slate = Color(0xFF5D7186);
  static const gold = Color(0xFFC9A14A);
  static const goldSoft = Color(0xFFD4B870);
  static const danger = Color(0xFFE5484D);
  static const outgoing = Color(0xFF221E15);
}

const String kFontFamily = 'PlexArabic';

ThemeData buildTheme() {
  const scheme = ColorScheme.dark(
    primary: YoviaColors.gold,
    onPrimary: Color(0xFF1A1508),
    secondary: YoviaColors.goldSoft,
    onSecondary: Color(0xFF1A1508),
    surface: YoviaColors.surface,
    onSurface: YoviaColors.text,
    surfaceContainerHighest: YoviaColors.surface2,
    outline: YoviaColors.hair,
    error: YoviaColors.danger,
    onError: Colors.white,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    fontFamily: kFontFamily,
    scaffoldBackgroundColor: YoviaColors.bg,
    splashFactory: InkSparkle.splashFactory,
  );

  return base.copyWith(
    appBarTheme: const AppBarTheme(
      backgroundColor: YoviaColors.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: kFontFamily,
        fontSize: 19,
        fontWeight: FontWeight.w600,
        color: YoviaColors.text,
      ),
      iconTheme: IconThemeData(color: YoviaColors.text),
    ),
    dividerTheme: const DividerThemeData(color: YoviaColors.hair, thickness: 1, space: 1),
    textTheme: base.textTheme.apply(
      fontFamily: kFontFamily,
      bodyColor: YoviaColors.text,
      displayColor: YoviaColors.text,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: YoviaColors.surface2,
      hintStyle: const TextStyle(color: YoviaColors.muted, fontFamily: kFontFamily, fontSize: 15),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: YoviaColors.hair),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: YoviaColors.hair),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: YoviaColors.gold, width: 1.4),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: YoviaColors.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: YoviaColors.danger, width: 1.4),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: YoviaColors.gold,
        foregroundColor: const Color(0xFF1A1508),
        minimumSize: const Size.fromHeight(52),
        textStyle: const TextStyle(fontFamily: kFontFamily, fontSize: 16, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: YoviaColors.goldSoft,
        textStyle: const TextStyle(fontFamily: kFontFamily, fontSize: 15, fontWeight: FontWeight.w500),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: YoviaColors.surface2,
      contentTextStyle: TextStyle(fontFamily: kFontFamily, color: YoviaColors.text),
      behavior: SnackBarBehavior.floating,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: YoviaColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      titleTextStyle: const TextStyle(
        fontFamily: kFontFamily,
        fontSize: 18,
        fontWeight: FontWeight.w600,
        color: YoviaColors.text,
      ),
      contentTextStyle: const TextStyle(fontFamily: kFontFamily, fontSize: 15, color: YoviaColors.text),
    ),
  );
}
