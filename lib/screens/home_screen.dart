import 'dart:async';
import 'package:flutter/material.dart';
import '../api.dart';
import '../app_settings.dart';
import '../config.dart';
import '../format.dart';
import '../models.dart';
import '../push.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'scan_screen.dart';
import 'settings_screen.dart';
import 'stats_screen.dart';
import 'trip_screen.dart';

class HomeScreen extends StatefulWidget {
  final Session session;
  final AppSettings settings;
  const HomeScreen({super.key, required this.session, required this.settings});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  TripsResult? _data;
  String? _error;
  bool _loading = true;
  Timer? _timer;
  Session get s => widget.session;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    s.queue.addListener(_onQueue);
    _load();
    _timer = Timer.periodic(AppConfig.pollEvery, (_) => _load(silent: true));
    PushService.start(s, (title, body) {
      if (!mounted) return;
      toast(context, '$title — $body');
      _load(silent: true);
    });
  }

  @override
  void dispose() {
    s.queue.removeListener(_onQueue);
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  void _onQueue() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState st) {
    if (st == AppLifecycleState.resumed) _load(silent: true);
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) setState(() => _loading = true);
    try {
      await s.queue.flush(s.api); // ما أُنجز دون اتصال يُرسل أولًا حتى لا نعرض حالة قديمة
      if (s.queue.failures.isNotEmpty && mounted) {
        final f = s.queue.failures.join('\n');
        s.queue.failures.clear();
        toast(context, 'تعذّر تنفيذ إجراء محفوظ:\n$f', bad: true);
      }
      final r = await s.api.trips();
      await s.cacheTrips(r.raw);
      if (mounted) setState(() {
        _data = r.result;
        _error = null;
      });
    } on ApiError catch (e) {
      if (e.unauthorized) {
        await s.logout(remote: false);
        return;
      }
      if (e.network) {
        final c = await s.cachedTrips();
        if (c != null && mounted) {
          setState(() {
            _data = c;
            _error = null;
          });
        } else if (mounted && !silent) {
          setState(() => _error = e.message);
        }
      } else if (mounted && !silent) {
        setState(() => _error = e.message);
      }
    } finally {
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  Future<void> _open(Trip t) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => TripScreen(session: s, tripId: t.id, initial: t)));
    _load(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('رحلاتي', style: TextStyle(fontWeight: FontWeight.w800)),
          actions: [
            IconButton(
              tooltip: 'مسح تذكرة',
              icon: const Icon(Icons.qr_code_scanner_rounded),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ScanScreen(session: s))).then((_) => _load(silent: true)),
            ),
            IconButton(
              tooltip: 'أرباحي',
              icon: const Icon(Icons.insights_rounded),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StatsScreen(session: s))),
            ),
            IconButton(
              tooltip: 'الإعدادات',
              icon: const Icon(Icons.settings_rounded),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SettingsScreen(session: s, settings: widget.settings))),
            ),
          ],
          bottom: TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: const Color(0xAAFFFFFF),
            indicatorColor: Brand.gold,
            tabs: [Tab(text: 'الحالية${_data == null ? '' : ' (${_data!.active.length})'}'), const Tab(text: 'المنتهية')],
          ),
        ),
        body: Column(children: [
          if (s.queue.length > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
              child: Notice(Icons.cloud_upload_rounded, 'بانتظار الإرسال: ${s.queue.length} إجراء. سيُرسل عند عودة الإنترنت.', Brand.warn,
                  action: TextButton(onPressed: () => _load(silent: true), child: const Text('أرسل الآن'))),
            ),
          if (_data?.cached == true)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
              child: Notice(Icons.wifi_off_rounded, 'لا يوجد اتصال. تعرض آخر بيانات محفوظة.', context.muted),
            ),
          Expanded(child: _body()),
        ]),
      ),
    );
  }

  Widget _body() {
    if (_loading && _data == null) return const Center(child: CircularProgressIndicator());
    if (_error != null && _data == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.cloud_off_rounded, size: 52, color: context.muted),
            const SizedBox(height: 12),
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(160, 48)), onPressed: _load, child: const Text('إعادة المحاولة')),
          ]),
        ),
      );
    }
    if (_data == null) return const Center(child: CircularProgressIndicator());
    return TabBarView(children: [
      _list(_data!.active, const EmptyState(icon: Icons.event_available_rounded, title: 'لا رحلات حالية', hint: 'ستظهر هنا الرحلات التي تخصّصها لك الإدارة.')),
      _list(_data!.done, const EmptyState(icon: Icons.history_rounded, title: 'لا رحلات منتهية', hint: 'تظهر رحلات آخر 7 أيام.')),
    ]);
  }

  Widget _list(List<Trip> items, Widget empty) {
    return RefreshIndicator(
      onRefresh: _load,
      child: items.isEmpty
          ? ListView(children: [SizedBox(height: MediaQuery.of(context).size.height * .5, child: empty)])
          : ListView.separated(
              padding: const EdgeInsets.all(14),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (_, i) => _card(items[i]),
            ),
    );
  }

  Widget _card(Trip t) {
    final live = t.status == 'in_progress';
    final fresh = t.status == 'assigned' && !t.acked;
    return Material(
      color: context.card,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _open(t),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: live ? Brand.ok : (fresh ? Brand.gold : context.line), width: live || fresh ? 2 : 1),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(whenLabel(t.pickupAt), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: context.strong))),
              if (fresh) const Padding(padding: EdgeInsets.only(left: 6), child: Text('جديدة', style: TextStyle(color: Brand.gold, fontWeight: FontWeight.w800))),
              StatusPill(t.status, t.statusLabel),
            ]),
            const SizedBox(height: 12),
            _stop(Icons.trip_origin_rounded, Brand.ok, t.fromLine),
            Padding(padding: const EdgeInsets.only(right: 11), child: Container(width: 2, height: 14, color: context.line)),
            _stop(Icons.place_rounded, Brand.bad, t.toLine),
            Divider(height: 24, color: context.line),
            Row(children: [
              Icon(Icons.person_rounded, size: 18, color: context.muted),
              const SizedBox(width: 6),
              Expanded(child: Text('${t.passenger} · ${t.pax} ركاب', style: TextStyle(color: context.ink))),
              if (t.boarded) const Padding(padding: EdgeInsets.only(left: 8), child: Icon(Icons.check_circle_rounded, color: Brand.ok, size: 20)),
              if (t.collect != null)
                Text('حصّل ${money(t.collect!)}', style: const TextStyle(color: Brand.warn, fontWeight: FontWeight.w800)),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _stop(IconData i, Color c, String text) => Row(children: [
        Icon(i, size: 22, color: c),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
      ]);
}
