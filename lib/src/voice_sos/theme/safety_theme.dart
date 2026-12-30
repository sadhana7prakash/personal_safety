import 'package:flutter/material.dart';

/// Shared visual design system for the Personal Safety & Emergency Response
/// Assistant (aligned with Member 1's dashboard and Member 5's SOS screens).
class SafetyTheme {
  static const Color emergencyRed = Color(0xFFD92D20);
  static const Color emergencyRedDark = Color(0xFFB42318);
  static const Color emergencyRedSoft = Color(0xFFFEE4E2);

  static const Color safeGreen = Color(0xFF067647);
  static const Color safeGreenSoft = Color(0xFFDCFAE6);

  static const Color warningAmber = Color(0xFFB54708);
  static const Color warningAmberSoft = Color(0xFFFEF0C7);

  static const Color surfaceBg = Color(0xFFF7F8FA);
  static const Color cardSurface = Colors.white;
  static const Color borderSubtle = Color(0xFFE4E7EC);
  static const Color textPrimary = Color(0xFF101828);
  static const Color textSecondary = Color(0xFF475467);
  static const Color accentIndigo = Color(0xFF3538CD);

  static ThemeData lightTheme() {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: emergencyRed,
        primary: emergencyRed,
        surface: cardSurface,
        brightness: Brightness.light,
      ),
      scaffoldBackgroundColor: surfaceBg,
    );

    return base.copyWith(
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: textPrimary,
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: cardSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: borderSubtle),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFFF9FAFB),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: borderSubtle),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: borderSubtle),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: emergencyRed, width: 1.5),
        ),
      ),
    );
  }
}
