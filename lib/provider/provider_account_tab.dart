import 'package:flutter/material.dart';
import '../app_settings.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/common.dart';

class ProviderAccountTab extends StatelessWidget {
  final Session session;
  final AppSettings settings;
  const ProviderAccountTab({super.key, required this.session, required this.settings});

  double _nearest(double v) => [1.0, 1.2, 1.4].reduce((a, b) => (a - v).abs() <= (b - v).abs() ? a : b);

  @override
  Widget build(BuildContext context) {
    final p = session.provider!;
    return ListenableBuilder(
      listenable: settings,
      builder: (_, __) => ListView(padding: const EdgeInsets.all(14), children: [
        Section('الحساب', [
          Text(p.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          if (p.carrier.isNotEmpty) Text(p.carrier, style: TextStyle(color: context.muted, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(p.phone, textDirection: TextDirection.ltr, style: TextStyle(color: context.muted)),
          const SizedBox(height: 4),
          Text('الخادم: ${session.server}', textDirection: TextDirection.ltr, style: TextStyle(color: context.muted, fontSize: 12)),
        ]),
        const SizedBox(height: 12),
        Section('المظهر', [
          SegmentedButton<ThemeMode>(
            segments: const [
              ButtonSegment(value: ThemeMode.system, label: Text('تلقائي'), icon: Icon(Icons.brightness_auto_rounded)),
              ButtonSegment(value: ThemeMode.light, label: Text('فاتح'), icon: Icon(Icons.light_mode_rounded)),
              ButtonSegment(value: ThemeMode.dark, label: Text('ليلي'), icon: Icon(Icons.dark_mode_rounded)),
            ],
            selected: {settings.mode},
            onSelectionChanged: (v) => settings.setMode(v.first),
          ),
          const SizedBox(height: 16),
          Text('حجم الخط', style: TextStyle(color: context.muted, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          SegmentedButton<double>(
            segments: const [
              ButtonSegment(value: 1.0, label: Text('عادي')),
              ButtonSegment(value: 1.2, label: Text('كبير')),
              ButtonSegment(value: 1.4, label: Text('كبير جدًا')),
            ],
            selected: {_nearest(settings.textScale)},
            onSelectionChanged: (v) => settings.setScale(v.first),
          ),
        ]),
        const SizedBox(height: 12),
        Section('الجلسة', [
          OutlinedButton.icon(
            icon: const Icon(Icons.logout_rounded),
            label: const Text('تسجيل الخروج'),
            onPressed: () async {
              if (await confirm(context, 'تسجيل الخروج', 'ستحتاج إلى تسجيل الدخول من جديد لمتابعة رحلاتك.', 'خروج')) {
                await session.logout();
              }
            },
          ),
        ]),
      ]),
    );
  }
}
