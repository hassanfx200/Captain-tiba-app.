import 'dart:async';
import 'package:flutter/material.dart';
import '../app_settings.dart';
import '../config.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'provider_account_tab.dart';
import 'provider_fleet_tab.dart';
import 'provider_state.dart';
import 'provider_statement_tab.dart';
import 'provider_trips_tab.dart';

/// غلاف المزوّد: أربع تبويبات (الرحلات، الأسطول، الحساب المالي، حسابي) مع تحديث تلقائي كل 30 ثانية.
class ProviderHome extends StatefulWidget {
  final Session session;
  final AppSettings settings;
  const ProviderHome({super.key, required this.session, required this.settings});
  @override
  State<ProviderHome> createState() => _ProviderHomeState();
}

class _ProviderHomeState extends State<ProviderHome> with WidgetsBindingObserver {
  late final ProviderState st = ProviderState(widget.session);
  int _tab = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    st.loadAll();
    _timer = Timer.periodic(AppConfig.pollEvery, (_) => st.loadAll(silent: true));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    st.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) st.loadAll(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.session.provider!;
    const titles = ['رحلاتي', 'المركبات والسائقون', 'حسابي المالي', 'الإعدادات'];
    return ListenableBuilder(
      listenable: st,
      builder: (_, __) {
        final pending = st.home?.pending ?? st.trips?.requests.length ?? 0;
        return Scaffold(
          appBar: AppBar(
            title: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(titles[_tab], style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              if (p.carrier.isNotEmpty) Text(p.carrier, style: const TextStyle(fontSize: 12, color: Color(0xCCFFFFFF))),
            ]),
          ),
          body: Column(children: [
            if (st.error != null)
              Padding(padding: const EdgeInsets.fromLTRB(12, 10, 12, 0), child: Notice(Icons.cloud_off_rounded, st.error!, Brand.warn)),
            Expanded(
              child: IndexedStack(index: _tab, children: [
                ProviderTripsTab(st: st),
                ProviderFleetTab(st: st),
                ProviderStatementTab(st: st),
                ProviderAccountTab(session: widget.session, settings: widget.settings),
              ]),
            ),
          ]),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) {
              setState(() => _tab = i);
              if (i == 2 && st.statement == null) st.refreshStatement();
            },
            destinations: [
              NavigationDestination(
                icon: Badge(isLabelVisible: pending > 0, label: Text('$pending'), child: const Icon(Icons.route_rounded)),
                label: 'الرحلات',
              ),
              const NavigationDestination(icon: Icon(Icons.directions_bus_rounded), label: 'الأسطول'),
              const NavigationDestination(icon: Icon(Icons.account_balance_wallet_rounded), label: 'الحساب'),
              const NavigationDestination(icon: Icon(Icons.settings_rounded), label: 'الإعدادات'),
            ],
          ),
        );
      },
    );
  }
}
