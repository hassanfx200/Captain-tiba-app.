import 'package:flutter/material.dart';

/// هوية أبراج طيبة: كحلي عميق وذهب دافئ. للوضع الليلي سطوح كحلية داكنة بدل الأسود الخالص.
class Brand {
  static const navy = Color(0xFF1B2A4A);
  static const navyDeep = Color(0xFF111B33);
  static const gold = Color(0xFFC9A24B);
  static const paper = Color(0xFFF5F6F9);
  static const ink = Color(0xFF1C2333);
  static const muted = Color(0xFF6B7488);
  static const ok = Color(0xFF1E8E5A);
  static const warn = Color(0xFFB7791F);
  static const bad = Color(0xFFC0392B);
  static const line = Color(0xFFE2E5EC);

  static const _darkBg = Color(0xFF0E1526);
  static const _darkCard = Color(0xFF1A2339);

  static ThemeData theme(Brightness b) {
    final dark = b == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: navy,
      brightness: b,
      primary: dark ? gold : navy,
      secondary: gold,
      surface: dark ? _darkCard : Colors.white,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: scheme,
      scaffoldBackgroundColor: dark ? _darkBg : paper,
      appBarTheme: const AppBarTheme(backgroundColor: navy, foregroundColor: Colors.white, elevation: 0, centerTitle: true),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: dark ? gold : navy,
          foregroundColor: dark ? navyDeep : Colors.white,
          minimumSize: const Size.fromHeight(54),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: dark ? Colors.white : navy,
          minimumSize: const Size(0, 48),
          side: BorderSide(color: dark ? const Color(0xFF34405C) : line, width: 1.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark ? _darkCard : Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: dark ? const Color(0xFF34405C) : line)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: dark ? const Color(0xFF34405C) : line)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: dark ? gold : navy, width: 2)),
      ),
    );
  }

  static Color statusColor(String s) {
    switch (s) {
      case 'in_progress':
        return ok;
      case 'assigned':
        return warn;
      case 'completed':
        return muted;
      default:
        return navy;
    }
  }
}

/// ألوان تتبع الوضع الحالي (فاتح/ليلي) بدل ثوابت.
extension Pal on BuildContext {
  bool get dark => Theme.of(this).brightness == Brightness.dark;
  Color get card => dark ? const Color(0xFF1A2339) : Colors.white;
  Color get line => dark ? const Color(0xFF2E384F) : Brand.line;
  Color get muted => dark ? const Color(0xFF9AA5BD) : Brand.muted;
  Color get ink => dark ? const Color(0xFFE8ECF5) : Brand.ink;
  Color get strong => dark ? Colors.white : Brand.navy;
  Color get warnBox => dark ? const Color(0xFF3A3220) : const Color(0xFFFFF6E0);
}
