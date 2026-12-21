import 'package:flutter/material.dart';
import '../format.dart';
import '../models.dart' show Collect;
import '../theme.dart';
import '../widgets/common.dart';
import 'provider_api.dart';
import 'provider_state.dart';
import 'provider_trip_screen.dart';

String moneyOf(double amount, String currency) => money(Collect(amount, currency));

class ProviderTripsTab extends StatelessWidget {
  final ProviderState st;
  const ProviderTripsTab({super.key, required this.st});

  void _open(BuildContext c, PTrip t) {
    Navigator.of(c).push(MaterialPageRoute(builder: (_) => ProviderTripScreen(st: st, tripId: t.id, initial: t)));
  }

  @override
  Widget build(BuildContext context) {
    final t = st.trips;
    if (t == null) {
      return st.loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: st.loadAll,
              child: ListView(children: const [
                SizedBox(height: 120),
                EmptyState(icon: Icons.cloud_off_rounded, title: 'تعذّر تحميل الرحلات', hint: 'اسحب للأسفل لإعادة المحاولة.'),
              ]),
            );
    }
    final h = st.home;
    return RefreshIndicator(
      onRefresh: () => st.loadAll(silent: true),
      child: ListView(padding: const EdgeInsets.all(14), children: [
        if (h != null) _Summary(h),
        if (h != null) const SizedBox(height: 14),
        if (t.requests.isNotEmpty) ...[
          _Head('طلبات بانتظار ردّك (${t.requests.length})', Brand.warn),
          for (final x in t.requests) _TripCard(x, onTap: () => _open(context, x), highlight: true),
          const SizedBox(height: 10),
        ],
        _Head('الرحلات القادمة', null),
        if (t.upcoming.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: EmptyState(icon: Icons.event_available_rounded, title: 'لا رحلات قادمة', hint: 'تظهر هنا الرحلات التي تقبلها من الإدارة.'),
          ),
        for (final x in t.upcoming) _TripCard(x, onTap: () => _open(context, x)),
        if (t.past.isNotEmpty) ...[
          const SizedBox(height: 10),
          _Head('رحلات سابقة (آخر 30 يومًا)', null),
          for (final x in t.past) _TripCard(x, onTap: () => _open(context, x), dim: true),
        ],
        if (t.cached) ...[
          const SizedBox(height: 10),
          Text('بيانات محفوظة من آخر اتصال.', textAlign: TextAlign.center, style: TextStyle(color: context.muted)),
        ],
      ]),
    );
  }
}

class _Head extends StatelessWidget {
  final String text;
  final Color? color;
  const _Head(this.text, this.color);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
        child: Text(text, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: color ?? context.strong)),
      );
}

class _Summary extends StatelessWidget {
  final PHome h;
  const _Summary(this.h);
  @override
  Widget build(BuildContext context) {
    Widget cell(String label, String value, {Color? color}) => Expanded(
          child: Column(children: [
            Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: color ?? context.strong)),
            const SizedBox(height: 2),
            Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: context.muted)),
          ]),
        );
    final dues = h.due.entries.where((e) => e.value.abs() >= 0.005).map((e) => moneyOf(e.value, e.key)).toList();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: context.card, borderRadius: BorderRadius.circular(18), border: Border.all(color: context.line)),
      child: Column(children: [
        Row(children: [
          cell('بانتظار ردّك', '${h.pending}', color: h.pending > 0 ? Brand.warn : null),
          cell('قادمة', '${h.upcoming}'),
          cell('بلا سائق', '${h.unassigned}', color: h.unassigned > 0 ? Brand.bad : null),
        ]),
        const Divider(height: 24),
        Row(children: [
          Icon(Icons.account_balance_wallet_rounded, color: context.muted, size: 20),
          const SizedBox(width: 8),
          Text('المستحق لك: ', style: TextStyle(color: context.muted)),
          Expanded(
            child: Text(dues.isEmpty ? 'لا مستحقات' : dues.join('  •  '),
                style: TextStyle(fontWeight: FontWeight.w800, color: context.strong)),
          ),
        ]),
      ]),
    );
  }
}

class _TripCard extends StatelessWidget {
  final PTrip t;
  final VoidCallback onTap;
  final bool highlight, dim;
  const _TripCard(this.t, {required this.onTap, this.highlight = false, this.dim = false});

  @override
  Widget build(BuildContext context) {
    final needDriver = t.canAssign && t.driver == null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: context.card,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: highlight ? Brand.warn : context.line, width: highlight ? 2 : 1),
            ),
            child: Opacity(
              opacity: dim ? .75 : 1,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text('${t.from} ← ${t.to}', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: context.ink))),
                  _Pill(t),
                ]),
                const SizedBox(height: 8),
                Row(children: [
                  Icon(Icons.schedule_rounded, size: 18, color: context.muted),
                  const SizedBox(width: 6),
                  Text(whenLabel(t.departAt), style: TextStyle(color: context.muted, fontWeight: FontWeight.w600)),
                  const Spacer(),
                  Icon(Icons.event_seat_rounded, size: 18, color: context.muted),
                  const SizedBox(width: 4),
                  Text('${t.seatsSold}/${t.seatsTotal}', style: TextStyle(color: context.muted, fontWeight: FontWeight.w700)),
                ]),
                if (t.driver != null) ...[
                  const SizedBox(height: 8),
                  Row(children: [
                    Icon(Icons.person_rounded, size: 18, color: context.muted),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        [t.driver!.name, if (t.vehicle != null) '${t.vehicle!.model} ${t.vehicle!.plate}'.trim()].join(' — '),
                        style: TextStyle(color: context.muted),
                      ),
                    ),
                  ]),
                ],
                if (needDriver) ...[
                  const SizedBox(height: 10),
                  const Notice(Icons.warning_amber_rounded, 'لم يُعيَّن سائق بعد', Brand.bad),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final PTrip t;
  const _Pill(this.t);
  @override
  Widget build(BuildContext context) {
    final (String label, Color c) = switch (t.providerStatus) {
      'pending' => ('بانتظار ردّك', Brand.warn),
      'accepted' => t.status == 'departed' ? ('انطلقت', Brand.muted) : ('مقبولة', Brand.ok),
      'rejected' => ('مرفوضة', Brand.bad),
      _ => (t.status == 'departed' ? 'انطلقت' : 'مسندة', Brand.navy),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: c.withOpacity(.14), borderRadius: BorderRadius.circular(20)),
      child: Text(label, style: TextStyle(color: context.dark && c == Brand.navy ? context.muted : c, fontWeight: FontWeight.w700, fontSize: 13)),
    );
  }
}
