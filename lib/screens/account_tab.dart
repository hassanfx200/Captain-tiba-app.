import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../app_settings.dart';
import '../config.dart';
import '../format.dart';
import '../lock.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'notifications_screen.dart';
import 'scope_screen.dart';

/// حسابي: الهوية، المظهر وحجم الخط، قفل PIN، الدعم والصفحات القانونية من إعدادات الخادم، والخروج.
class AccountTab extends StatefulWidget {
  final Session session;
  final AppSettings settings;
  final int unread;
  const AccountTab({super.key, required this.session, required this.settings, this.unread = 0});
  @override
  State<AccountTab> createState() => _AccountTabState();
}

class _AccountTabState extends State<AccountTab> {
  bool _pin = false;
  Session get s => widget.session;

  @override
  void initState() {
    super.initState();
    PinLock.enabled.then((v) {
      if (mounted) setState(() => _pin = v);
    });
  }

  double _nearest(double v) => [1.0, 1.2, 1.4].reduce((a, b) => (a - v).abs() <= (b - v).abs() ? a : b);

  Future<void> _togglePin(bool on) async {
    if (on) {
      final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const PinScreen(confirmNew: true)));
      if (ok == true) {
        setState(() => _pin = true);
        if (mounted) toast(context, 'فُعّل قفل التطبيق.');
      }
    } else {
      await PinLock.clear();
      setState(() => _pin = false);
    }
  }

  Future<void> _logout() async {
    final pending = s.queue.length;
    final body = pending > 0 ? 'لديك $pending إجراءً لم يُرسل بعد بسبب الاتصال. الخروج الآن يحذفها. الأفضل الانتظار حتى تُرسل.' : 'ستحتاج إلى تسجيل الدخول من جديد.';
    if (await confirm(context, 'تسجيل الخروج', body, 'خروج')) {
      await PinLock.clear();
      await s.logout();
    }
  }

  Future<void> _open(String? url) async {
    if (url == null || url.isEmpty) return;
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final cfg = s.config;
    final urls = cfg?.urls ?? const <String, String>{};
    Widget link(IconData i, String t, String? url) => (url == null || url.isEmpty)
        ? const SizedBox.shrink()
        : ListTile(contentPadding: EdgeInsets.zero, leading: Icon(i, color: context.accent), title: Text(t), trailing: const Icon(Icons.open_in_new_rounded, size: 18), onTap: () => _open(url));
    return Scaffold(
      appBar: AppBar(title: const Text('حسابي'), actions: [
        IconButton(
          tooltip: 'الإشعارات',
          icon: Badge(isLabelVisible: widget.unread > 0, label: Text('${widget.unread}'), child: const Icon(Icons.notifications_rounded)),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => NotificationsScreen(session: s))),
        ),
      ]),
      body: ListenableBuilder(
        listenable: widget.settings,
        builder: (_, __) => ListView(padding: const EdgeInsets.all(14), children: [
          Section('الحساب', [
            Row(children: [
              CircleAvatar(radius: 26, backgroundColor: Brand.gold, child: Text(s.name.isEmpty ? '؟' : s.name.characters.first, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Brand.navyDeep))),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.name, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
                  Text(s.roleLabel, style: TextStyle(color: context.accent, fontWeight: FontWeight.w800)),
                  Text(s.phone, textDirection: TextDirection.ltr, style: TextStyle(color: context.muted)),
                  if (s.isProvider && (s.provider?.carrier ?? '').isNotEmpty) Text(s.provider!.carrier, style: TextStyle(color: context.muted, fontSize: 13)),
                ]),
              ),
            ]),
          ]),
          const SizedBox(height: 12),
          if (s.isProvider || s.isOwner) ...[
            Section('الكباتن', [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.local_taxi_rounded, color: context.accent),
                title: const Text('نطاق عمل الكباتن'),
                subtitle: const Text('بين المحافظات أو «درب المطار» أو الاثنان'),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ScopeScreen(session: s))),
              ),
            ]),
            const SizedBox(height: 12),
          ],
          Section('المظهر', [
            SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.system, label: Text('تلقائي'), icon: Icon(Icons.brightness_auto_rounded)),
                ButtonSegment(value: ThemeMode.light, label: Text('فاتح'), icon: Icon(Icons.light_mode_rounded)),
                ButtonSegment(value: ThemeMode.dark, label: Text('ليلي'), icon: Icon(Icons.dark_mode_rounded)),
              ],
              selected: {widget.settings.mode},
              onSelectionChanged: (v) => widget.settings.setMode(v.first),
            ),
            const SizedBox(height: 16),
            Text('حجم الخط', style: TextStyle(color: context.muted, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            SegmentedButton<double>(
              segments: const [ButtonSegment(value: 1.0, label: Text('عادي')), ButtonSegment(value: 1.2, label: Text('كبير')), ButtonSegment(value: 1.4, label: Text('كبير جدًا'))],
              selected: {_nearest(widget.settings.textScale)},
              onSelectionChanged: (v) => widget.settings.setScale(v.first),
            ),
          ]),
          const SizedBox(height: 12),
          Section('الأمان', [
            SwitchListTile(contentPadding: EdgeInsets.zero, value: _pin, onChanged: _togglePin, title: const Text('قفل التطبيق برمز PIN'), subtitle: const Text('يُطلب الرمز عند فتح التطبيق بعد إغلاقه.')),
          ]),
          const SizedBox(height: 12),
          Section('المساعدة والسياسات', [
            if (cfg != null && cfg.supportPhone.isNotEmpty) ListTile(contentPadding: EdgeInsets.zero, leading: Icon(Icons.call_rounded, color: context.accent), title: const Text('اتصال بالدعم'), subtitle: Text(cfg.supportPhone, textDirection: TextDirection.ltr), onTap: () => callPhone(cfg.supportPhone)),
            if (cfg != null && cfg.supportWhatsapp.isNotEmpty) ListTile(contentPadding: EdgeInsets.zero, leading: Icon(Icons.chat_rounded, color: context.accent), title: const Text('واتساب الدعم'), onTap: () => whatsapp(cfg.supportWhatsapp)),
            link(Icons.help_outline_rounded, 'الأسئلة الشائعة', urls['faq']),
            link(Icons.support_agent_rounded, 'صفحة الدعم', urls['support']),
            link(Icons.privacy_tip_rounded, 'سياسة الخصوصية', urls['privacy']),
            link(Icons.description_rounded, 'الشروط والأحكام', urls['terms']),
            link(Icons.delete_forever_rounded, 'طلب حذف الحساب', urls['deletion']),
            if (cfg == null || (cfg.supportPhone.isEmpty && urls.values.every((e) => e.isEmpty))) Text('تتوفر روابط الدعم والسياسات عند الاتصال بالخادم.', style: TextStyle(color: context.muted)),
          ]),
          const SizedBox(height: 12),
          OutlinedButton.icon(icon: const Icon(Icons.logout_rounded), label: const Text('تسجيل الخروج'), onPressed: _logout),
          const SizedBox(height: 14),
          Center(child: Text('${AppConfig.appName} ${AppConfig.version}', style: TextStyle(color: context.muted, fontSize: 12))),
          Center(child: Text(s.server, textDirection: TextDirection.ltr, style: TextStyle(color: context.muted, fontSize: 11))),
          const SizedBox(height: 20),
        ]),
      ),
    );
  }
}
