import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'app_settings.dart';
import 'config.dart';
import 'errors.dart';
import 'lock.dart';
import 'partner_models.dart';
import 'screens/login_screen.dart';
import 'screens/shell.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets/common.dart';

Future<void> main() async {
  await runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    FlutterError.onError = (d) {
      FlutterError.presentError(d);
      if (!kDebugMode) ErrorReporter.report(d.exception, d.stack);
    };
    await initializeDateFormatting('ar');
    final session = Session();
    final settings = AppSettings();
    await settings.load();
    await session.load();
    ErrorReporter.server = session.server;
    runApp(DarbApp(session: session, settings: settings));
  }, (e, st) {
    if (!kDebugMode) ErrorReporter.report(e, st);
  });
}

class DarbApp extends StatelessWidget {
  final Session session;
  final AppSettings settings;
  const DarbApp({super.key, required this.session, required this.settings});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (_, __) => MaterialApp(
        title: AppConfig.appName,
        debugShowCheckedModeBanner: false,
        theme: Brand.theme(Brightness.light),
        darkTheme: Brand.theme(Brightness.dark),
        themeMode: settings.mode,
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: const [GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
        builder: (ctx, child) => MediaQuery(data: MediaQuery.of(ctx).copyWith(textScaler: TextScaler.linear(settings.textScale)), child: child!),
        home: Gate(session: session, settings: settings),
      ),
    );
  }
}

/// البوابة: قفل PIN عند الفتح ← حالة الخادم (صيانة / تحديث إلزامي) ← الدخول أو غلاف الدور.
class Gate extends StatefulWidget {
  final Session session;
  final AppSettings settings;
  const Gate({super.key, required this.session, required this.settings});
  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> with WidgetsBindingObserver {
  bool _locked = false;
  bool _checked = false;
  DateTime? _bgAt;
  Session get s => widget.session;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _boot();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _boot() async {
    final pin = s.loggedIn && await PinLock.enabled;
    await s.loadConfig();
    if (mounted) setState(() {
      _locked = pin;
      _checked = true;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState st) async {
    if (st == AppLifecycleState.paused) {
      _bgAt = DateTime.now();
    } else if (st == AppLifecycleState.resumed) {
      // نقفل بعد أكثر من دقيقة في الخلفية (لا نزعج من يبدّل تطبيقًا بسرعة)
      if (_bgAt != null && DateTime.now().difference(_bgAt!).inSeconds > 60 && s.loggedIn && await PinLock.enabled && mounted) setState(() => _locked = true);
      s.loadConfig().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: s,
      builder: (_, __) {
        if (!_checked) return const Scaffold(body: Center(child: DarbMark(size: 84)));
        final cfg = s.config;
        if (cfg != null && cfg.maintenance) {
          return _Message(
            icon: Icons.construction_rounded,
            title: 'الخدمة في صيانة مؤقتة',
            body: cfg.maintenanceMessage.isEmpty ? 'نعود قريبًا. شكرًا لصبرك.' : cfg.maintenanceMessage,
            action: FilledButton(onPressed: () async {
              await s.loadConfig();
              if (mounted) setState(() {});
            }, child: const Text('إعادة المحاولة')),
          );
        }
        if (cfg != null && versionLess(AppConfig.version, cfg.minVersion)) {
          return _Message(
            icon: Icons.system_update_rounded,
            title: 'يلزم تحديث التطبيق',
            body: 'هذا الإصدار (${AppConfig.version}) قديم ولا يعمل مع الخادم الحالي. ثبّت أحدث إصدار ثم افتح التطبيق.',
          );
        }
        if (!s.loggedIn) return LoginScreen(session: s);
        if (_locked) {
          return PinScreen(
            onUnlocked: () => setState(() => _locked = false),
            onForgot: () async {
              await PinLock.clear();
              await s.logout();
              if (mounted) setState(() => _locked = false);
            },
          );
        }
        return RoleShell(key: ValueKey(s.role), session: s, settings: widget.settings);
      },
    );
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final String title, body;
  final Widget? action;
  const _Message({required this.icon, required this.title, required this.body, this.action});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 64, color: Brand.gold),
                const SizedBox(height: 16),
                Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                const SizedBox(height: 10),
                Text(body, textAlign: TextAlign.center, style: TextStyle(color: context.muted, height: 1.6)),
                if (action != null) ...[const SizedBox(height: 20), action!],
              ]),
            ),
          ),
        ),
      );
}
