import 'package:flutter/material.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'provider_api.dart';
import 'provider_state.dart';
import 'provider_trips_tab.dart' show moneyOf;

class ProviderStatementTab extends StatelessWidget {
  final ProviderState st;
  const ProviderStatementTab({super.key, required this.st});

  @override
  Widget build(BuildContext context) {
    final s = st.statement;
    if (s == null) {
      return RefreshIndicator(
        onRefresh: () => st.refreshStatement(),
        child: ListView(children: [
          const SizedBox(height: 120),
          st.error != null
              ? const EmptyState(icon: Icons.cloud_off_rounded, title: 'تعذّر تحميل الكشف', hint: 'اسحب للأسفل لإعادة المحاولة.')
              : const Center(child: CircularProgressIndicator()),
        ]),
      );
    }
    return RefreshIndicator(
      onRefresh: () => st.refreshStatement(from: s.from, to: s.to),
      child: ListView(padding: const EdgeInsets.all(14), children: [
        Text('الفترة: ${s.from} إلى ${s.to}', textAlign: TextAlign.center, style: TextStyle(color: context.muted)),
        const SizedBox(height: 10),
        if (s.currencies.isEmpty)
          const EmptyState(icon: Icons.receipt_long_rounded, title: 'لا حركات في هذه الفترة', hint: 'تظهر مستحقاتك هنا بعد إتمام الرحلات.'),
        for (final c in s.currencies) ...[_CurrencyBlock(c), const SizedBox(height: 12)],
        if (s.payments.isNotEmpty)
          Section('الدفعات المستلمة', [
            for (final p in s.payments)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(p.voucher, textDirection: TextDirection.ltr, style: TextStyle(fontWeight: FontWeight.w700, color: context.ink)),
                      Text(p.at, textDirection: TextDirection.ltr, style: TextStyle(color: context.muted, fontSize: 12)),
                    ]),
                  ),
                  Text(moneyOf(p.amount, p.currency), style: TextStyle(fontWeight: FontWeight.w800, color: Brand.ok)),
                ]),
              ),
          ]),
        const SizedBox(height: 24),
      ]),
    );
  }
}

class _CurrencyBlock extends StatelessWidget {
  final PCurrencyStatement c;
  const _CurrencyBlock(this.c);
  @override
  Widget build(BuildContext context) {
    Widget kv(String k, String v, {bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Expanded(child: Text(k, style: TextStyle(color: context.muted))),
            Text(v, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600, color: context.ink)),
          ]),
        );
    return Section(c.currency == 'IQD' ? 'بالدينار العراقي' : 'بالدولار', [
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Brand.gold.withOpacity(.14), borderRadius: BorderRadius.circular(14)),
        child: Column(children: [
          Text('المستحق لك الآن', style: TextStyle(color: context.muted)),
          const SizedBox(height: 4),
          Text(moneyOf(c.due, c.currency), style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: context.strong)),
        ]),
      ),
      const SizedBox(height: 10),
      kv('رصيد أول الفترة', moneyOf(c.opening, c.currency)),
      kv('مستحقات الفترة', moneyOf(c.totalDue, c.currency)),
      kv('المدفوع لك', moneyOf(c.totalPaid, c.currency)),
      kv('رصيد آخر الفترة', moneyOf(c.closing, c.currency), bold: true),
      if (c.rows.isNotEmpty) ...[
        const Divider(height: 22),
        for (final r in c.rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(r.memo.isEmpty ? 'حركة' : r.memo, style: TextStyle(color: context.ink, fontWeight: FontWeight.w600)),
                  Text(r.date, textDirection: TextDirection.ltr, style: TextStyle(color: context.muted, fontSize: 12)),
                ]),
              ),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                if (r.owed > 0) Text('+ ${moneyOf(r.owed, c.currency)}', style: const TextStyle(color: Brand.ok, fontWeight: FontWeight.w700)),
                if (r.paid > 0) Text('− ${moneyOf(r.paid, c.currency)}', style: const TextStyle(color: Brand.bad, fontWeight: FontWeight.w700)),
                Text('الرصيد ${moneyOf(r.balance, c.currency)}', style: TextStyle(color: context.muted, fontSize: 12)),
              ]),
            ]),
          ),
      ],
    ]);
  }
}
