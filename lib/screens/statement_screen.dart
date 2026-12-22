import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../api.dart' show ApiError;
import '../config.dart';
import '../format.dart';
import '../partner_models.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// كشف حساب مع طرف (أو كل الأطراف): فلتر تاريخ، رصيد افتتاحي وجارٍ وختامي، ونسخ/مشاركة نصية.
class StatementScreen extends StatefulWidget {
  final Session session;
  final String title;
  final String? partyType;
  final int? partyId;
  const StatementScreen({super.key, required this.session, required this.title, this.partyType, this.partyId});
  @override
  State<StatementScreen> createState() => _StatementScreenState();
}

class _StatementScreenState extends State<StatementScreen> {
  PartnerStatement? _st;
  String? _error;
  bool _loading = true;
  late DateTime _from = DateTime.now().subtract(const Duration(days: 60));
  late DateTime _to = DateTime.now();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await widget.session.partner.statement(from: dayKey(_from), to: dayKey(_to), partyType: widget.partyType, partyId: widget.partyId);
      if (mounted) setState(() => _st = r);
    } on ApiError catch (e) {
      if (e.unauthorized) {
        await widget.session.logout(remote: false);
        if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
        return;
      }
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pick() async {
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
      initialDateRange: DateTimeRange(start: _from, end: _to),
      locale: const Locale('ar'),
    );
    if (r == null) return;
    _from = r.start;
    _to = r.end;
    _load();
  }

  String _kind(String k) => switch (k) { 'deal' => 'رحلة', 'driver_fee' => 'أجر كابتن', 'payment' => 'دفعة', _ => k };

  String _asText() {
    final st = _st;
    if (st == null) return '';
    final b = StringBuffer('${AppConfig.appName} — كشف حساب: ${widget.title}\nمن ${st.from} إلى ${st.to}\n');
    for (final c in st.currencies) {
      b.writeln('\n[${c.currency}] رصيد افتتاحي: ${moneyAmt(c.opening, c.currency)}');
      for (final r in c.rows) {
        final amt = r.inn > 0 ? '+${moneyAmt(r.inn, c.currency)}' : '-${moneyAmt(r.out, c.currency)}';
        b.writeln('${r.date} | ${_kind(r.kind)}${r.party.isEmpty ? '' : ' (${r.party})'} | $amt | الرصيد ${moneyAmt(r.balance, c.currency)}');
      }
      b.writeln('الرصيد الختامي: ${moneyAmt(c.closing, c.currency)}');
    }
    return b.toString();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            tooltip: 'نسخ الكشف',
            icon: const Icon(Icons.copy_rounded),
            onPressed: _st == null
                ? null
                : () async {
                    await Clipboard.setData(ClipboardData(text: _asText()));
                    if (mounted) toast(context, 'نُسخ الكشف. الصقه في أي تطبيق.');
                  },
          ),
          IconButton(
            tooltip: 'إرسال عبر واتساب',
            icon: const Icon(Icons.share_rounded),
            onPressed: _st == null ? null : () => launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(_asText())}'), mode: LaunchMode.externalApplication),
          ),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
          child: Wrap(spacing: 8, children: [
            ActionChip(label: const Text('هذا الشهر'), onPressed: () {
              final n = DateTime.now();
              _from = DateTime(n.year, n.month, 1);
              _to = n;
              _load();
            }),
            ActionChip(label: const Text('الشهر الماضي'), onPressed: () {
              final n = DateTime.now();
              _from = DateTime(n.year, n.month - 1, 1);
              _to = DateTime(n.year, n.month, 0);
              _load();
            }),
            ActionChip(label: const Text('آخر 3 أشهر'), onPressed: () {
              final n = DateTime.now();
              _from = DateTime(n.year, n.month - 3, n.day);
              _to = n;
              _load();
            }),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.all(14),
          child: OutlinedButton.icon(
            icon: const Icon(Icons.date_range_rounded),
            label: Text('${dayKey(_from)}  ←  ${dayKey(_to)}', textDirection: TextDirection.ltr),
            onPressed: _pick,
          ),
        ),
        Expanded(child: _body()),
      ]),
    );
  }

  Widget _body() {
    if (_loading && _st == null) return const SkeletonList(count: 3);
    if (_error != null && _st == null) return ErrorRetry(message: _error!, onRetry: _load);
    final st = _st!;
    if (st.currencies.isEmpty) return const EmptyState(icon: Icons.receipt_long_rounded, title: 'لا حركات', hint: 'لا توجد حركات في هذه الفترة. غيّر التاريخ أو ارجع بعد أول رحلة منتهية.');
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.fromLTRB(14, 0, 14, 30), children: [
        for (final c in st.currencies) ...[
          Section('العملة: ${c.currency == 'IQD' ? 'دينار عراقي' : 'دولار'}', [
            Row(children: [
              Expanded(child: Text('رصيد افتتاحي', style: TextStyle(color: context.muted))),
              Text(moneyAmt(c.opening, c.currency), style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
            Divider(height: 22, color: context.line),
            for (final r in c.rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${_kind(r.kind)}${r.party.isEmpty ? '' : ' — ${r.party}'}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text('${dayLabel(r.date)}${r.memo.isEmpty ? '' : ' · ${r.memo}'}', style: TextStyle(color: context.muted, fontSize: 12.5)),
                    ]),
                  ),
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(r.inn > 0 ? '+${moneyAmt(r.inn, c.currency)}' : '-${moneyAmt(r.out, c.currency)}', style: TextStyle(fontWeight: FontWeight.w800, color: r.inn > 0 ? Brand.ok : Brand.bad)),
                    Text(moneyAmt(r.balance, c.currency), style: TextStyle(color: context.muted, fontSize: 12)),
                  ]),
                ]),
              ),
            Divider(height: 22, color: context.line),
            Row(children: [
              const Expanded(child: Text('الرصيد الختامي', style: TextStyle(fontWeight: FontWeight.w800))),
              Text(moneyAmt(c.closing, c.currency), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: c.closing >= 0 ? Brand.ok : Brand.bad)),
            ]),
            const SizedBox(height: 4),
            Text(c.closing >= 0 ? 'الموجب: مستحق لك.' : 'السالب: مستحق عليك.', style: TextStyle(color: context.muted, fontSize: 12)),
          ]),
          const SizedBox(height: 12),
        ],
      ]),
    );
  }
}
