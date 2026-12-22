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
import 'departure_screen.dart';
import 'trip_screen.dart';

class HomeScreen extends StatefulWidget {
  final Session session;
  final AppSettings settings;
  final Widget? banner; // لصاحب المركبة: تنبيه العروض المنتظرة
  const HomeScreen({super.key, required this.session, required this.settings, this.banner});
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
          title: const Text('رحلاتي'),
          actions: [
            IconButton(
              tooltip: 'مسح تذكرة',
              icon: const Icon(Icons.qr_code_scanner_rounded),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ScanScreen(session: s))).then((_) => _load(silent: true)),
            ),
          ],
          bottom: TabBar(
            labelColor: context.strong,
            unselectedLabelColor: context.muted,
            indicatorColor: Brand.gold,
            tabs: [Tab(text: 'الحالية${_data == null ? '' : ' (${_data!.active.length})'}'), const Tab(text: 'المنتهية')],
          ),
        ),
        body: Column(children: [
          if (widget.banner != null) Padding(padding: const EdgeInsets.fromLTRB(14, 10, 14, 0), child: widget.banner),
          if (s.queue.length > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
              child: Notice(Icons.cloud_upload_rounded, 'بانتظار الإرسال (${s.queue.length}): ${s.queue.labels.take(3).join('، ')}${s.queue.length > 3 ? '…' : ''}. سيُرسل عند عودة الإنترنت.', Brand.warn,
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
    if (_loading && _data == null) return const SkeletonList();
    if (_error != null && _data == null) return ErrorRetry(message: _error!, onRetry: _load);
    if (_data == null) return const SkeletonList();
    return TabBarView(children: [
      _list(_data!.active, const EmptyState(icon: Icons.event_available_rounded, title: 'لا رحلات حالية', hint: 'ستظهر هنا الرحلات التي تخصّصها لك الإدارة.')),
      _list(_data!.done, const EmptyState(icon: Icons.history_rounded, title: 'لا رحلات منتهية', hint: 'تظهر رحلات آخر 7 أيام.')),
    ]);
  }

  /// الحجوزات المشتركة لرحلة مجدولة واحدة تُجمع في بطاقة واحدة؛ المفردة تبقى كما هي.
  List<Object> _grouped(List<Trip> items) {
    final out = <Object>[];
    final seen = <int>{};
    for (final t in items) {
      final d = t.departureId;
      if (d == null) {
        out.add(t);
      } else if (seen.add(d)) {
        out.add(items.where((x) => x.departureId == d).toList());
      }
    }
    return out;
  }

  Future<void> _openGroup(List<Trip> g) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => DepartureScreen(session: s, departureId: g.first.departureId!, initial: g)));
    _load(silent: true);
  }

  Widget _groupCard(List<Trip> g) {
    final first = g.first;
    final pax = g.fold<int>(0, (a, t) => a + t.pax);
    final boarded = g.where((t) => t.boarded).fold<int>(0, (a, t) => a + t.pax);
    final live = g.any((t) => t.status == 'in_progress');
    return Material(
      color: context.card,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => _openGroup(g),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), border: Border.all(color: live ? Brand.ok : Brand.gold, width: 2), boxShadow: context.shadow),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(whenLabel(first.pickupAt), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: context.strong))),
              StatusPill(first.status, live ? 'قيد التنفيذ' : first.statusLabel),
            ]),
            const SizedBox(height: 10),
            Text('${first.from} ← ${first.to}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const SizedBox(height: 10),
            Row(children: [
              Icon(Icons.groups_rounded, size: 20, color: context.muted),
              const SizedBox(width: 6),
              Expanded(child: Text('${g.length} حجز · $pax راكب · صعد $boarded', style: TextStyle(color: context.ink, fontWeight: FontWeight.w600))),
              Icon(Icons.chevron_left_rounded, color: context.muted),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _list(List<Trip> raw, Widget empty) {
    final items = _grouped(raw);
    return RefreshIndicator(
      onRefresh: _load,
      child: items.isEmpty
          ? ListView(children: [SizedBox(height: MediaQuery.of(context).size.height * .5, child: empty)])
          : ListView.separated(
              padding: const EdgeInsets.all(14),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (_, i) => items[i] is Trip ? _card(items[i] as Trip) : _groupCard(items[i] as List<Trip>),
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
