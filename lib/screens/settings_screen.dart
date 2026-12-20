import 'package:flutter/material.dart';
import '../app_settings.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/common.dart';

class SettingsScreen extends StatefulWidget {
  final Session session;
  final AppSettings settings;
  const SettingsScreen({super.key, required this.session, required this.settings});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  AppSettings get st => widget.settings;

  @override
  Widget build(BuildContext context) {
    final d = widget.session.driver!;
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: ListenableBuilder(
        listenable: st,
        builder: (_, __) => ListView(padding: const EdgeInsets.all(14), children: [
          Section('الحساب', [
            Text(d.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(d.phone, textDirection: TextDirection.ltr, style: TextStyle(color: context.muted)),
            const SizedBox(height: 4),
            Text('الخادم: ${widget.session.server}', textDirection: TextDirection.ltr, style: TextStyle(color: context.muted, fontSize: 12)),
          ]),
          const SizedBox(height: 12),
          Section('المظهر', [
            SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.system, label: Text('تلقائي'), icon: Icon(Icons.brightness_auto_rounded)),
                ButtonSegment(value: ThemeMode.light, label: Text('فاتح'), icon: Icon(Icons.light_mode_rounded)),
                ButtonSegment(value: ThemeMode.dark, label: Text('ليلي'), icon: Icon(Icons.dark_mode_rounded)),
              ],
              selected: {st.mode},
              onSelectionChanged: (v) => st.setMode(v.first),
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
              selected: {_nearest(st.textScale)},
              onSelectionChanged: (v) => st.setScale(v.first),
            ),
          ]),
          const SizedBox(height: 12),
          Section('الجلسة', [
            OutlinedButton.icon(
              icon: const Icon(Icons.logout_rounded),
              label: const Text('تسجيل الخروج'),
              onPressed: () async {
                final pending = widget.session.queue.length;
                final msg = pending > 0
                    ? 'عندك $pending إجراء لم يُرسل بعد، وسيضيع إن خرجت الآن. الأفضل أن تنتظر عودة الإنترنت.'
                    : 'سيتوقف التطبيق عن استقبال رحلاتك على هذا الجهاز.';
                if (await confirm(context, 'تسجيل الخروج', msg, 'خروج')) {
                  Navigator.of(context).popUntil((r) => r.isFirst);
                  await widget.session.logout();
                }
              },
            ),
          ]),
        ]),
      ),
    );
  }

  double _nearest(double v) => [1.0, 1.2, 1.4].reduce((a, b) => (a - v).abs() <= (b - v).abs() ? a : b);
}
