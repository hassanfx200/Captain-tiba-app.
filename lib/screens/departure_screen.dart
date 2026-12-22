import 'dart:async';
import 'package:flutter/material.dart';
import '../api.dart';
import '../config.dart';
import '../format.dart';
import '../models.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'scan_screen.dart';
import 'trip_screen.dart';

/// رحلة مجدولة مشتركة: كل ركابها في شاشة واحدة (حالة الصعود، اتصال، مسح، صعود يدوي، بدء/إنهاء للجميع).
class DepartureScreen extends StatefulWidget {
  final Session session;
  final int departureId;
  final List<Trip> initial;
  const DepartureScreen({super.key, required this.session, required this.departureId, required this.initial});
  @override
  State<DepartureScreen> createState() => _DepartureScreenState();
}

class _DepartureScreenState extends State<DepartureScreen> {
  late List<Trip> _trips = widget.initial;
  Timer? _timer;
  bool _busy = false;
  Session get s => widget.session;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(AppConfig.pollEvery, (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await s.api.trips();
      final mine = [...r.result.active, ...r.result.done].where((t) => t.departureId == widget.departureId).toList();
      if (mounted && mine.isNotEmpty) setState(() => _trips = mine);
    } on ApiError catch (e) {
      if (e.unauthorized) {
        await s.logout(remote: false);
        if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
      }
    }
  }

  Future<void> _bulk(String what) async {
    final targets = _trips.where((t) => what == 'start' ? t.canStart : t.canComplete).toList();
    if (targets.isEmpty) return;
    final label = what == 'start' ? 'بدء الرحلة' : 'إنهاء الرحلة';
    final extra = what == 'start' ? 'سيرى المسافرون موقعك أثناء الطريق.' : 'تأكد أن كل الركاب وصلوا.';
    if (!await confirm(context, label, '$label لـ${targets.length} حجز. $extra', what == 'start' ? 'ابدأ' : 'أنهِ')) return;
    setState(() => _busy = true);
    var okCount = 0;
    String? err;
    for (final t in targets) {
      try {
        if (what == 'start') {
          await s.api.start(t.id);
        } else {
          await s.api.complete(t.id);
        }
        okCount++;
      } on ApiError catch (e) {
        err = e.network ? 'لا يوجد اتصال. أعد المحاولة عند عودة الإنترنت.' : e.message;
        break;
      }
    }
    await _load();
    if (what == 'start' && okCount > 0 && _trips.isNotEmpty) {
      final live = _trips.where((t) => t.status == 'in_progress').toList();
      if (live.isNotEmpty && mounted && await locationDisclosure(context)) s.loc.start(live.first.id);
    }
    if (!mounted) return;
    setState(() => _busy = false);
    toast(context, err ?? (what == 'start' ? 'بدأت الرحلة لـ$okCount حجز.' : 'أُنهيت الرحلة لـ$okCount حجز.'), bad: err != null);
  }

  Future<void> _board(Trip t) async {
    setState(() => _busy = true);
    try {
      await s.api.boardManual(t.id);
      await _load();
      if (mounted) toast(context, 'سُجّل صعود ${t.passenger}.');
    } on ApiError catch (e) {
      if (mounted) toast(context, e.network ? 'لا يوجد اتصال.' : e.message, bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final first = _trips.isNotEmpty ? _trips.first : widget.initial.first;
    final live = _trips.where((t) => t.status == 'assigned' || t.status == 'in_progress').toList();
    final totalPax = _trips.fold<int>(0, (a, t) => a + t.pax);
    final boardedPax = _trips.where((t) => t.boarded).fold<int>(0, (a, t) => a + t.pax);
    final canStart = _trips.any((t) => t.canStart);
    final canComplete = _trips.any((t) => t.canComplete);
    return Scaffold(
      appBar: AppBar(title: const Text('رحلة مجدولة')),
      bottomNavigationBar: (canStart || canComplete)
          ? SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                decoration: BoxDecoration(color: context.card, border: Border(top: BorderSide(color: context.line))),
                child: canComplete
                    ? FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: Brand.ok, foregroundColor: Colors.white),
                        onPressed: _busy ? null : () => _bulk('complete'),
                        icon: const Icon(Icons.flag_rounded),
                        label: const Text('إنهاء الرحلة للجميع'))
                    : FilledButton.icon(onPressed: _busy ? null : () => _bulk('start'), icon: const Icon(Icons.play_arrow_rounded), label: const Text('بدء الرحلة للجميع')),
              ),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(14), children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(gradient: Brand.heroGradient, borderRadius: BorderRadius.circular(22)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${first.from} ← ${first.to}', style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              Text(whenLabel(first.pickupAt), style: const TextStyle(color: Color(0xCCFFFFFF), fontWeight: FontWeight.w700)),
              if (first.vehicle.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(first.vehicle, style: const TextStyle(color: Brand.gold2, fontWeight: FontWeight.w700))),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(value: totalPax == 0 ? 0 : boardedPax / totalPax, minHeight: 10, backgroundColor: const Color(0x33FFFFFF), color: Brand.gold2),
              ),
              const SizedBox(height: 8),
              Text('صعد $boardedPax من $totalPax راكب', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
            ]),
          ),
          const SizedBox(height: 12),
          if (live.isNotEmpty)
            OutlinedButton.icon(
              icon: const Icon(Icons.qr_code_scanner_rounded),
              label: const Text('مسح تذكرة'),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ScanScreen(session: s))).then((_) => _load()),
            ),
          const SizedBox(height: 12),
          for (final t in _trips) ...[_passenger(t), const SizedBox(height: 10)],
          const SizedBox(height: 40),
        ]),
      ),
    );
  }

  Widget _passenger(Trip t) {
    final canBoard = !t.boarded && (t.status == 'assigned' || t.status == 'in_progress');
    return Material(
      color: context.card,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () async {
          await Navigator.of(context).push(MaterialPageRoute(builder: (_) => TripScreen(session: s, tripId: t.id, initial: t)));
          _load();
        },
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: t.boarded ? Brand.ok : context.line, width: t.boarded ? 2 : 1)),
          child: Row(children: [
            Icon(t.boarded ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, color: t.boarded ? Brand.ok : context.muted, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t.passenger, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text('${t.pax} ${t.pax == 1 ? 'مقعد' : 'مقاعد'}${t.bags > 0 ? ' · ${t.bags} حقائب' : ''}${t.collect != null ? ' · حصّل ${money(t.collect!)}' : ''}', style: TextStyle(color: context.muted, fontSize: 13)),
              ]),
            ),
            IconButton(tooltip: 'اتصال', icon: const Icon(Icons.call_rounded), onPressed: () => callPhone(t.phone)),
            if (canBoard) IconButton(tooltip: 'تأكيد الصعود', icon: const Icon(Icons.how_to_reg_rounded, color: Brand.gold), onPressed: _busy ? null : () => _board(t)),
          ]),
        ),
      ),
    );
  }
}
