import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_settings.dart';
import '../config.dart';
import '../provider/insights_screen.dart';
import '../provider/provider_state.dart';
import '../provider/provider_statement_tab.dart';
import '../provider/provider_trips_tab.dart';
import '../push.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'account_tab.dart';
import 'airport_tab.dart';
import 'finance_tab.dart';
import 'home_screen.dart';
import 'network_tab.dart';
import 'notifications_screen.dart';
import 'owner_deals_tab.dart';
import 'scan_screen.dart';

/// غلاف الأدوار الثلاثة بشريط تنقّل سفلي. التبويبات تُبنى عند أول فتح فقط (المسح يحتاج الكاميرا).
class RoleShell extends StatefulWidget {
  final Session session;
  final AppSettings settings;
  const RoleShell({super.key, required this.session, required this.settings});
  @override
  State<RoleShell> createState() => _RoleShellState();
}

class _RoleShellState extends State<RoleShell> with WidgetsBindingObserver {
  int _tab = 0;
  int _unread = 0;
  int _noticeTick = 0; // يزداد عند فتح تبويب الإشعارات فتُعاد الشاشة وتجلب الجديد
  int _offers = 0;
  bool _polled = false;
  final _opened = <int>{0};
  Timer? _timer;
  ProviderState? _pst;
  Session get s => widget.session;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (s.isProvider) {
      _pst = ProviderState(s)..loadAll();
    }
    _poll();
    PushService.onOpened = _openNotices;
    if (s.isProvider) {
      // الكابتن وصاحب المركبة يبدأ لديهما من شاشة الرحلات؛ المزوّد بلا شاشة رحلات كابتن فيبدأ هنا
      PushService.start(s, (title, body) {
        if (!mounted) return;
        toast(context, '$title — $body');
        _poll();
        _pst?.loadAll(silent: true);
      });
    }
    _timer = Timer.periodic(AppConfig.pollEvery, (_) {
      _poll();
      _pst?.loadAll(silent: true);
    });
  }

  void _openNotices() {
    if (!mounted) return;
    final i = _tabs().indexWhere((t) => t.label == 'الإشعارات');
    if (i < 0) return;
    setState(() {
      _tab = i;
      _opened.add(i);
      _noticeTick++;
    });
    _poll();
  }

  @override
  void dispose() {
    if (PushService.onOpened == _openNotices) PushService.onOpened = null;
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _pst?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState st) {
    if (st == AppLifecycleState.resumed) _poll();
  }

  Future<void> _poll() async {
    try {
      final n = await s.partner.unread();
      if (mounted && n > _unread && _polled) {
        SystemSound.play(SystemSoundType.alert); // إشعار جديد أثناء فتح التطبيق
        HapticFeedback.mediumImpact();
      }
      _polled = true;
      if (mounted && n != _unread) setState(() => _unread = n);
    } catch (_) {}
  }

  ({String label, IconData icon, Widget Function() build, int badge}) _noticeTab() => (
        label: 'الإشعارات',
        icon: Icons.notifications_rounded,
        badge: _unread,
        build: () => KeyedSubtree(key: ValueKey('notices$_noticeTick'), child: NotificationsScreen(session: s, onChanged: _poll)),
      );

  List<({String label, IconData icon, Widget Function() build, int badge})> _tabs() {
    if (s.isProvider) {
      final pst = _pst!;
      return [
        (label: 'الرحلات', icon: Icons.route_rounded, badge: pst.home?.pending ?? pst.trips?.requests.length ?? 0, build: () => _ProviderTrips(st: pst)),
        (label: 'الشبكة', icon: Icons.hub_rounded, badge: 0, build: () => NetworkTab(session: s, providerState: pst)),
        (label: 'المالية', icon: Icons.account_balance_wallet_rounded, badge: 0, build: () => _ProviderFinance(session: s, st: pst)),
        _noticeTab(),
        (label: 'حسابي', icon: Icons.person_rounded, badge: _unread, build: () => AccountTab(session: s, settings: widget.settings, unread: _unread)),
      ];
    }
    if (s.isOwner) {
      return [
        (label: 'الرحلات', icon: Icons.route_rounded, badge: 0, build: () => HomeScreen(session: s, settings: widget.settings)),
        (label: 'العروض', icon: Icons.local_offer_rounded, badge: _offers, build: () => OwnerDealsTab(session: s, onOffers: (n) {
              if (mounted && n != _offers) setState(() => _offers = n);
            })),
        if (s.hasAirport) (label: 'المطار', icon: Icons.local_taxi_rounded, badge: 0, build: () => AirportTab(session: s)),
        (label: 'المالية', icon: Icons.account_balance_wallet_rounded, badge: 0, build: () => FinanceTab(session: s)),
        (label: 'الشبكة', icon: Icons.hub_rounded, badge: 0, build: () => NetworkTab(session: s)),
        _noticeTab(),
        (label: 'حسابي', icon: Icons.person_rounded, badge: _unread, build: () => AccountTab(session: s, settings: widget.settings, unread: _unread)),
      ];
    }
    return [
      (label: 'الرحلات', icon: Icons.route_rounded, badge: 0, build: () => HomeScreen(session: s, settings: widget.settings)),
      (label: 'المسح', icon: Icons.qr_code_scanner_rounded, badge: 0, build: () => ScanScreen(session: s)),
      if (s.hasAirport) (label: 'المطار', icon: Icons.local_taxi_rounded, badge: 0, build: () => AirportTab(session: s)),
      (label: 'الأرباح', icon: Icons.account_balance_wallet_rounded, badge: 0, build: () => FinanceTab(session: s)),
      _noticeTab(),
      (label: 'حسابي', icon: Icons.person_rounded, badge: _unread, build: () => AccountTab(session: s, settings: widget.settings, unread: _unread)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final body = _pst == null ? _build() : ListenableBuilder(listenable: _pst!, builder: (_, __) => _build());
    return body;
  }

  Widget _build() {
    final tabs = _tabs();
    if (_tab >= tabs.length) _tab = 0;
    return Scaffold(
      body: IndexedStack(index: _tab, children: [
        // شاشة المسح لا تبقى حيّة في الخلفية: الكاميرا تعمل فقط حين تكون التبويب المعروض
        for (var i = 0; i < tabs.length; i++) (tabs[i].label == 'المسح' ? _tab == i : _opened.contains(i)) ? tabs[i].build() : const SizedBox.shrink(),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() {
          _tab = i;
          _opened.add(i);
          if (tabs[i].label == 'الإشعارات') _noticeTick++;
          if (i >= tabs.length - 2) _poll();
        }),
        destinations: [
          for (final t in tabs)
            NavigationDestination(icon: Badge(isLabelVisible: t.badge > 0, label: Text('${t.badge}'), child: Icon(t.icon)), label: t.label),
        ],
      ),
    );
  }
}

class _ProviderTrips extends StatelessWidget {
  final ProviderState st;
  const _ProviderTrips({required this.st});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('الرحلات')),
        body: Column(children: [
          if (st.error != null) Padding(padding: const EdgeInsets.fromLTRB(12, 10, 12, 0), child: Notice(Icons.cloud_off_rounded, st.error!, Brand.warn)),
          Expanded(child: ProviderTripsTab(st: st)),
        ]),
      );
}

/// مالية المزوّد: حسابه مع الشركة (كشف الناقل) وحسابه مع أصحاب المركبات.
class _ProviderFinance extends StatelessWidget {
  final Session session;
  final ProviderState st;
  const _ProviderFinance({required this.session, required this.st});
  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(title: const Text('المالية'), actions: [
            IconButton(
              tooltip: 'ربحية الاتفاقيات',
              icon: const Icon(Icons.insights_rounded),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => InsightsScreen(session: session))),
            ),
          ], bottom: const TabBar(tabs: [Tab(text: 'مع الشركة'), Tab(text: 'مع أصحاب المركبات')])),
          body: TabBarView(children: [
            ListenableBuilder(
              listenable: st,
              builder: (_, __) {
                if (st.statement == null && !st.loading) st.refreshStatement();
                return ProviderStatementTab(st: st);
              },
            ),
            FinanceTab(session: session, embedded: true),
          ]),
        ),
      );
}
