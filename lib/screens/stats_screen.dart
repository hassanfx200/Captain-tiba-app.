import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../api.dart';
import '../models.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/common.dart';

class StatsScreen extends StatefulWidget {
  final Session session;
  const StatsScreen({super.key, required this.session});
  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  Stats? _s;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final s = await widget.session.api.stats();
      if (mounted) setState(() {
        _s = s;
        _error = null;
      });
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  String _cur(String c) => c == 'IQD' ? 'د.ع' : c;
  String _n(double v) => NumberFormat('#,##0.##', 'en').format(v);

  Widget _period(String title, PeriodStat p, double pct) {
    return Section(title, [
      Row(children: [
        Text('${p.trips}', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: context.strong)),
        const SizedBox(width: 8),
        Text('رحلة منتهية', style: TextStyle(color: context.muted)),
      ]),
      if (p.amounts.isEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('لا رحلات في هذه الفترة.', style: TextStyle(color: context.muted))),
      for (final a in p.amounts) ...[
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: Text('مجموع الأجور', style: TextStyle(color: context.muted))),
          Text('${_n(a.total)} ${_cur(a.currency)}', style: const TextStyle(fontWeight: FontWeight.w700)),
        ]),
        if (a.earn != null)
          Row(children: [
            Expanded(child: Text('أرباحك (${_n(pct)}%)', style: const TextStyle(fontWeight: FontWeight.w700))),
            Text('${_n(a.earn!)} ${_cur(a.currency)}', style: const TextStyle(fontWeight: FontWeight.w900, color: Brand.ok, fontSize: 17)),
          ]),
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    return Scaffold(
      appBar: AppBar(title: const Text('أرباحي')),
      body: s == null
          ? (_error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(28), child: Text(_error!, textAlign: TextAlign.center)))
              : const Center(child: CircularProgressIndicator()))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.all(14), children: [
                if (s.cashPending.isNotEmpty) ...[
                  Notice(Icons.account_balance_wallet_rounded,
                      'بذمّتك للإدارة: ${s.cashPending.map((a) => '${_n(a.total)} ${_cur(a.currency)}').join(' + ')}. سلّمها لتُعتمد.', Brand.warn),
                  const SizedBox(height: 12),
                ],
                _period('اليوم', s.periods['today']!, s.payPct),
                const SizedBox(height: 12),
                _period('آخر 7 أيام', s.periods['week']!, s.payPct),
                const SizedBox(height: 12),
                _period('آخر 30 يومًا', s.periods['month']!, s.payPct),
                const SizedBox(height: 12),
                Section('تقييم المسافرين', [
                  if (s.ratingCount == 0)
                    Text('لا تقييمات بعد.', style: TextStyle(color: context.muted))
                  else ...[
                    Row(children: [
                      Text(s.ratingAvg!.toStringAsFixed(1), style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: context.strong)),
                      const SizedBox(width: 8),
                      const Icon(Icons.star_rounded, color: Brand.gold, size: 28),
                      const SizedBox(width: 8),
                      Text('من ${s.ratingCount} تقييم', style: TextStyle(color: context.muted)),
                    ]),
                    for (final r in s.recent) ...[
                      Divider(height: 22, color: context.line),
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${r.stars}', style: const TextStyle(fontWeight: FontWeight.w800)),
                        const Icon(Icons.star_rounded, color: Brand.gold, size: 18),
                        const SizedBox(width: 8),
                        Expanded(child: Text(r.comment, style: const TextStyle(height: 1.5))),
                      ]),
                    ],
                  ],
                ]),
                if (s.payPct == 0) ...[
                  const SizedBox(height: 12),
                  Text('لم تحدّد الإدارة نسبة أجرك بعد، فتظهر مجاميع الأجور فقط.', textAlign: TextAlign.center, style: TextStyle(color: context.muted, fontSize: 12)),
                ],
              ]),
            ),
    );
  }
}
