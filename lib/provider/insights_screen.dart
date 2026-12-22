import 'package:flutter/material.dart';
import '../api.dart' show ApiError;
import '../format.dart';
import '../partner_models.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// تحليلات المزوّد: هامشه بين سعر الشركة وسعر صاحب المركبة، حسب صاحب المركبة وحسب المسار، والرحلات الخاسرة.
/// تُحسب من الاتفاقيات المرحَّلة فقط، ولا يراها أصحاب المركبات.
class InsightsScreen extends StatefulWidget {
  final Session session;
  const InsightsScreen({super.key, required this.session});
  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  late DateTime _from, _to;
  Insights? _d;
  String? _error;
  bool _loading = true;
  String _preset = 'this';

  @override
  void initState() {
    super.initState();
    _apply('this');
  }

  void _apply(String p) {
    final now = DateTime.now();
    _preset = p;
    switch (p) {
      case 'last':
        _from = DateTime(now.year, now.month - 1, 1);
        _to = DateTime(now.year, now.month, 0);
      case '30':
        _from = now.subtract(const Duration(days: 30));
        _to = now;
      default:
        _from = DateTime(now.year, now.month, 1);
        _to = now;
    }
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await widget.session.partner.insights(from: dayKey(_from), to: dayKey(_to));
      if (mounted) setState(() => _d = r);
    } on ApiError catch (e) {
      if (e.unauthorized) {
        await widget.session.logout(remote: false);
        if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
        return;
      }
      if (mounted) setState(() => _error = e.network ? 'لا يوجد اتصال بالإنترنت.' : e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _rows(String title, List<InsightRow> rows) {
    if (rows.isEmpty) return const SizedBox.shrink();
    return Section(title, [
      for (final r in rows)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.label, style: const TextStyle(fontWeight: FontWeight.w800)),
                Text('${r.trips} رحلة · الشركة ${moneyAmt(r.company, r.currency)} · صاحب المركبة ${moneyAmt(r.owner, r.currency)}', style: TextStyle(color: context.muted, fontSize: 12)),
              ]),
            ),
            Text(moneyAmt(r.margin, r.currency), style: TextStyle(fontWeight: FontWeight.w900, color: r.margin < 0 ? Brand.bad : Brand.ok)),
          ]),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    return Scaffold(
      appBar: AppBar(title: const Text('ربحية الاتفاقيات')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(14), children: [
          Wrap(spacing: 8, children: [
            for (final e in {'this': 'هذا الشهر', 'last': 'الشهر الماضي', '30': 'آخر 30 يومًا'}.entries)
              ChoiceChip(label: Text(e.value), selected: _preset == e.key, onSelected: (_) => _apply(e.key)),
          ]),
          const SizedBox(height: 12),
          if (_loading && d == null) const SkeletonList(),
          if (_error != null) Notice(Icons.cloud_off_rounded, _error!, Brand.warn),
          if (d != null) ...[
            if (d.totals.isEmpty)
              const EmptyState(icon: Icons.insights_rounded, title: 'لا اتفاقيات مرحَّلة في هذه الفترة', hint: 'تظهر الأرقام بعد انطلاق رحلات منفّذة باتفاق مع أصحاب المركبات وكان لها سعر شركة معروف.')
            else ...[
              for (final t in d.totals.values)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(children: [
                    Expanded(child: StatTile('هامشك (${t.currency})', moneyAmt(t.margin, t.currency), color: t.margin < 0 ? Brand.bad : Brand.ok)),
                    const SizedBox(width: 10),
                    Expanded(child: StatTile('رحلات', '${t.trips}')),
                  ]),
                ),
              if (d.lossTrips > 0) Padding(padding: const EdgeInsets.only(bottom: 10), child: Notice(Icons.warning_amber_rounded, '${d.lossTrips} رحلة هامشها سالب: سعر صاحب المركبة أعلى من سعر الشركة لك.', Brand.warn)),
              _rows('حسب صاحب المركبة', d.byOwner),
              const SizedBox(height: 12),
              _rows('حسب المسار', d.byRoute),
            ],
          ],
          const SizedBox(height: 30),
        ]),
      ),
    );
  }
}
