import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// تفضيلات العرض: الوضع (نظام/فاتح/ليلي) وحجم الخط. تُحفظ على الجهاز.
class AppSettings extends ChangeNotifier {
  ThemeMode mode = ThemeMode.system;
  double textScale = 1.0;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    mode = switch (p.getString('theme')) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    textScale = (p.getDouble('text_scale') ?? 1.0).clamp(0.9, 1.5);
  }

  Future<void> setMode(ThemeMode m) async {
    mode = m;
    final p = await SharedPreferences.getInstance();
    await p.setString('theme', m == ThemeMode.light ? 'light' : m == ThemeMode.dark ? 'dark' : 'system');
    notifyListeners();
  }

  Future<void> setScale(double s) async {
    textScale = s;
    final p = await SharedPreferences.getInstance();
    await p.setDouble('text_scale', s);
    notifyListeners();
  }
}
