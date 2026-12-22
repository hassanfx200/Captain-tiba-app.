import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// هوية «دَرْب» البصرية = هوية منظومة أبراج طيبة نفسها (تناسق مع تطبيق المسافر): كحلي عميق وذهب دافئ (مطابقة للشعار والموقع).
/// كل البطاقات مستديرة بظلال ملوّنة ناعمة، والخط Cairo المدوّر الودود.
class Brand {
  // ألوان شعار الشركة: كحلي عميق وذهب دافئ (نفس لوحة الموقع ولوحة التحكم)
  static const navy = Color(0xFF1B2A4A);
  static const navy2 = Color(0xFF24365C);
  static const navy3 = Color(0xFF2F4470);
  static const navyDeep = Color(0xFF111B33);
  static const navySoft = Color(0xFFE8ECF4);
  static const gold = Color(0xFFB8924A);
  static const gold2 = Color(0xFFD4B67A);
  static const goldDeep = Color(0xFF8F6A24);
  static const goldSoft = Color(0xFFF6EFE2);
  static const bg = Color(0xFFF6F3EC);
  static const ink = Color(0xFF1D2433);
  static const muted = Color(0xFF6B7385);
  static const ok = Color(0xFF1E9E6A);
  static const warn = Color(0xFFD98E1A);
  static const bad = Color(0xFFD64550);
  static const line = Color(0xFFE7E0D2);

  static const _darkBg = Color(0xFF0B1224);
  static const _darkCard = Color(0xFF151F38);

  static const heroGradient = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [navy3, navy, navyDeep],
  );
  static const ctaGradient = LinearGradient(
    begin: Alignment.centerRight,
    end: Alignment.centerLeft,
    colors: [Color(0xFFE6CD94), gold2, gold],
  );

  static ThemeData theme(Brightness b) {
    final dark = b == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: navy,
      brightness: b,
      primary: dark ? gold2 : navy,
      secondary: gold,
      surface: dark ? _darkCard : Colors.white,
    );
    final base = ThemeData(useMaterial3: true, brightness: b, colorScheme: scheme);
    final text = GoogleFonts.cairoTextTheme(base.textTheme).apply(
      bodyColor: dark ? const Color(0xFFEAEEF7) : ink,
      displayColor: dark ? const Color(0xFFEAEEF7) : ink,
    );
    final border = dark ? const Color(0xFF2A3858) : line;
    return base.copyWith(
      textTheme: text,
      primaryTextTheme: text,
      scaffoldBackgroundColor: dark ? _darkBg : bg,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: dark ? Colors.white : navyDeep,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: GoogleFonts.cairo(fontSize: 19, fontWeight: FontWeight.w800, color: dark ? Colors.white : navyDeep),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: dark ? gold2 : navy,
          foregroundColor: dark ? navyDeep : Colors.white,
          minimumSize: const Size.fromHeight(56),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          textStyle: GoogleFonts.cairo(fontSize: 17, fontWeight: FontWeight.w800),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: dark ? Colors.white : navy,
          minimumSize: const Size(0, 52),
          side: BorderSide(color: dark ? const Color(0xFF3A4A70) : const Color(0xFFC9D2E6), width: 1.6),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
          textStyle: GoogleFonts.cairo(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: dark ? gold2 : goldDeep,
          textStyle: GoogleFonts.cairo(fontWeight: FontWeight.w700),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark ? _darkCard : Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        labelStyle: TextStyle(color: dark ? const Color(0xFFA3AEC6) : muted),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide(color: border)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide(color: border)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide(color: dark ? gold2 : gold, width: 2)),
      ),
      snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
    );
  }

  static Color statusColor(String s) {
    switch (s) {
      case 'in_progress':
      case 'accepted':
        return ok;
      case 'assigned':
      case 'offered':
      case 'pending':
        return warn;
      case 'cancelled':
      case 'rejected':
        return bad;
      case 'completed':
        return muted;
      default:
        return navy2;
    }
  }

  static const paper = bg; // اسم قديم تستعمله شاشات الكابتن
}

/// ألوان تتبع الوضع الحالي (فاتح/ليلي).
extension Pal on BuildContext {
  bool get dark => Theme.of(this).brightness == Brightness.dark;
  Color get card => dark ? const Color(0xFF151F38) : Colors.white;
  Color get line => dark ? const Color(0xFF2A3858) : Brand.line;
  Color get muted => dark ? const Color(0xFFA3AEC6) : Brand.muted;
  Color get ink => dark ? const Color(0xFFEAEEF7) : Brand.ink;
  Color get strong => dark ? Colors.white : Brand.navy;
  Color get accent => dark ? Brand.gold2 : Brand.goldDeep;
  Color get soft => dark ? const Color(0xFF1F2D4F) : Brand.goldSoft;
  Color get warnBox => dark ? const Color(0xFF3A3220) : const Color(0xFFFFF1CF);
  List<BoxShadow> get shadow => dark
      ? const []
      : [BoxShadow(color: Brand.navy.withOpacity(.10), blurRadius: 22, offset: const Offset(0, 8))];
}
