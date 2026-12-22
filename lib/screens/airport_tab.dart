import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../api.dart';
import '../config.dart';
import '../format.dart';
import '../models.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'airport_trip_screen.dart';

/// «درب المطار»: رحلات التكسي المسندة للكابتن (نفس حسابه ونفس التطبيق)، مع المناوبة وكشف الشهر.
class AirportTab extends StatefulWidget {
  final Session session;
  const AirportTab({super.key, required this.session});
  @override
  State<AirportTab> createState() => _AirportTabState();
}

class _AirportTabState extends State<AirportTab> with WidgetsBindingObserver {
  AirportTrips? _data;
  AirportStats? _stats;
  String? _error;
  bool _loading = true;
  Timer? _timer;
  Session get s => widget.session;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _cached();
    _load();
    _timer = Timer.periodic(AppConfig.pollEvery, (_) => _load(silent: true));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState st) {
    if (st == AppLifecycleState.resumed) _load(silent: true);
  }

  /// آخر ما وصل يظهر فورًا (وبلا اتصال) ريثما يصل الجديد
  Future<void> _cached() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString('airport_cache');
      if (raw == null || _data != null) return;
      final j = jsonDecode(raw) as Map<String, dynamic>;
      List<AirportTrip> m(dynamic l) => (l as List).map((e) => AirportTrip.fromJson(Map<String, dynamic>.from(e as Map))).toList();
      if (mounted && _data == null) setState(() => _data = AirportTrips(m(j['active']), m(j['done']), j['on_duty'] == true));
    } catch (_) {}
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final r = await s.api.airportTrips();
      AirportStats? st;
      try {
        st = await s.api.airportStats();
      } catch (_) {}
      try {
        final p = await SharedPreferences.getInstance();
        await p.setString('airport_cache', jsonEncode(r.raw));
      } catch (_) {}
      if (mounted) setState(() {
        _data = r.result;
        _stats = st ?? _stats;
        _error = null;
      });
    } on ApiError catch (e) {
      if (e.unauthorized) {
        await s.logout(remote: false);
        return;
      }
      if (mounted) setState(() => _error = e.network ? 'لا يوجد اتصال. المعروض آخر ما وصل.' : e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _duty(bool on) async {
    try {
      final v = await s.api.airportDuty(on);
      if (mounted) setState(() => _data = AirportTrips(_data?.active ?? const [], _data?.done ?? const [], v));
      if (mounted) toast(context, v ? 'أنت الآن في المناوبة: تصلك رحلات المطار.' : 'خرجت من المناوبة: لن تُسند إليك رحلات جديدة.');
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message, bad: true);
    }
  }

  void _open(AirportTrip t) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => AirportTripScreen(session: s, trip: t)));
    if (mounted) _load(silent: true);
  }

  String _earned(AirportStats st) {
    final parts = st.earned.entries.where((e) => e.value > 0).map((e) => moneyAmt(e.value, e.key)).toList();
    return parts.isEmpty ? '0' : parts.join(' + ');
  }

  Widget _card(AirportTrip t) => Card(
        margin: const EdgeInsets.only(bottom: 10),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _open(t),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(t.direction == 'to_airport' ? Icons.flight_takeoff_rounded : Icons.flight_land_rounded, color: context.accent),
                const SizedBox(width: 8),
                Expanded(child: Text(t.directionLabel, style: const TextStyle(fontWeight: FontWeight.w800))),
                StatusPill(t.status, t.statusLabel),
              ]),
              const SizedBox(height: 8),
              Text('${t.from} ← ${t.to}', style: const TextStyle(fontSize: 15, height: 1.5)),
              const SizedBox(height: 6),
              Text('${whenLabel(t.pickupAt)} · ${t.passenger} · ${t.pax} ركاب${t.flightNo.isEmpty ? '' : ' · رحلة ${t.flightNo}'}', style: TextStyle(color: context.muted)),
              if (t.collect != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('حصّل ${money(t.collect!)}', style: TextStyle(color: context.accent, fontWeight: FontWeight.w800))),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final st = _stats;
    return Scaffold(
      appBar: AppBar(title: const Text('درب المطار'), actions: [
        if (d != null)
          Row(children: [
            Text(d.onDuty ? 'مناوب' : 'خارج المناوبة', style: const TextStyle(fontWeight: FontWeight.w700)),
            Switch(value: d.onDuty, onChanged: _duty),
          ]),
      ]),
      body: RefreshIndicator(
        onRefresh: () => _load(silent: true),
        child: d == null && _loading
            ? const SkeletonList()
            : ListView(padding: const EdgeInsets.all(14), children: [
                if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Notice(Icons.cloud_off_rounded, _error!, Brand.warn)),
                if (st != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(children: [
                      Expanded(child: StatTile('رحلات الشهر', '${st.monthTrips}', icon: Icons.local_taxi_rounded)),
                      const SizedBox(width: 10),
                      Expanded(child: StatTile('أرباح الشهر', _earned(st), icon: Icons.payments_rounded)),
                    ]),
                  ),
                if (d != null && d.active.isEmpty) const EmptyState(icon: Icons.local_taxi_rounded, title: 'لا رحلات مطار الآن', hint: 'عند إسناد رحلة لك يصلك إشعار وتظهر هنا.'),
                if (d != null) ...[for (final t in d.active) _card(t)],
                if (d != null && d.done.isNotEmpty) ...[
                  const Padding(padding: EdgeInsets.fromLTRB(4, 14, 4, 8), child: Text('المنتهية خلال 14 يومًا', style: TextStyle(fontWeight: FontWeight.w800))),
                  for (final t in d.done) _card(t),
                ],
              ]),
      ),
    );
  }
}
