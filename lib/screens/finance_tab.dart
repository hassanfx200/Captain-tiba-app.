import 'dart:async';
import 'package:flutter/material.dart';
import '../api.dart' show ApiError;
import '../config.dart';
import '../format.dart';
import '../partner_models.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'closings_screen.dart';
import 'statement_screen.dart';
import 'stats_screen.dart';

/// المالية لكل دور: الرصيد بكل عملة، حركة 14 يومًا، دفعات بانتظار تأكيدك، والأطراف المقابلة
/// (المزوّد ← أصحاب المركبات، وصاحب المركبة ← كباتنه، والكابتن ← صاحب مركبته). الدفع يسجّله الدافع ويؤكده المستلم.
class FinanceTab extends StatefulWidget {
  final Session session;
  final VoidCallback? onChanged;
  final bool embedded; // داخل تبويب آخر: بلا شريط عنوان
  const FinanceTab({super.key, required this.session, this.onChanged, this.embedded = false});
  @override
  State<FinanceTab> createState() => _FinanceTabState();
}

class _FinanceTabState extends State<FinanceTab> {
  Finance? _f;
  String? _error;
  bool _loading = true;
  String _cur = 'IQD';
  Timer? _timer;
  Session get s => widget.session;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(AppConfig.pollEvery * 2, (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) setState(() => _loading = true);
    try {
      final f = await s.partner.finance();
      if (!mounted) return;
      setState(() {
        _f = f;
        _error = null;
        if (!f.balances.containsKey(_cur) && f.balances.isNotEmpty) _cur = f.balances.keys.first;
      });
    } on ApiError catch (e) {
      if (e.unauthorized) {
        await s.logout(remote: false);
        return;
      }
      if (mounted && (!silent || _f == null)) setState(() => _error = e.network ? 'لا يوجد اتصال بالإنترنت.' : e.message);
    } finally {
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  Future<void> _act(Future<void> Function() f, String done) async {
    try {
      await f();
      if (mounted) toast(context, done);
      widget.onChanged?.call();
      await _load(silent: true);
    } on ApiError catch (e) {
      if (e.unauthorized) {
        await s.logout(remote: false);
      } else if (mounted) {
        toast(context, e.network ? 'لا يوجد اتصال. أعد المحاولة.' : e.message, bad: true);
      }
    }
  }

  Future<void> _decide(PartnerPay p, bool ok) async {
    String note = '';
    if (!ok) {
      final r = await askText(context, 'رفض الدفعة', 'سبب الرفض (مطلوب)', minLen: 3, yes: 'رفض');
      if (r == null) return;
      note = r;
    } else if (!await confirm(context, 'تأكيد الاستلام', 'هل استلمت ${moneyAmt(p.amount, p.currency)} من ${p.party}؟ بعد التأكيد تُسجَّل في حسابك ولا يمكن التراجع.', 'نعم، استلمت')) {
      return;
    }
    await _act(() => s.partner.decide(p.id, ok, note), ok ? 'سُجّل استلام الدفعة.' : 'رُفضت الدفعة.');
  }

  Future<void> _cancel(PartnerPay p) async {
    if (!await confirm(context, 'إلغاء الدفعة', 'تُلغى الدفعة قبل أن يؤكدها المستلم.', 'إلغاء')) return;
    await _act(() => s.partner.cancelPayment(p.id), 'أُلغيت الدفعة.');
  }

  Future<void> _pay(String type, int id, String name, Bal? due) async {
    final r = await showModalBottomSheet<({double amount, String cur, String method, String note})>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _PaySheet(name: name, currency: _cur, owed: due == null ? 0 : (due.balance < 0 ? -due.balance : 0)),
    );
    if (r == null) return;
    await _act(() => s.partner.pay(payeeType: type, payeeId: id, amount: r.amount, currency: r.cur, method: r.method, note: r.note), 'سُجّلت الدفعة وبانتظار تأكيد $name.');
  }

  void _statement(String title, {String? type, int? id}) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => StatementScreen(session: s, title: title, partyType: type, partyId: id)));
  }

  String _role() => s.role;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: widget.embedded ? null : AppBar(title: Text(s.isDriver ? 'أرباحي' : 'المالية')),
      body: _body(),
    );
  }

  Widget _body() {
    if (_loading && _f == null) return const SkeletonList(count: 3);
    if (_error != null && _f == null) return ErrorRetry(message: _error!, onRetry: _load);
    final f = _f!;
    final bal = f.balances[_cur];
    final cur = f.balances.keys.toList();
    final pts = f.series[_cur] ?? const <SeriesPoint>[];
    final heading = switch (_role()) {
      'provider' => 'صافي حسابك مع أصحاب المركبات',
      'owner' => 'صافي حسابك',
      _ => 'مستحقاتك',
    };
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.all(14), children: [
        if (_error != null) ...[Notice(Icons.cloud_off_rounded, _error!, Brand.warn), const SizedBox(height: 12)],
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(gradient: Brand.heroGradient, borderRadius: BorderRadius.circular(26), boxShadow: context.shadow),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(heading, style: const TextStyle(color: Color(0xCCFFFFFF), fontWeight: FontWeight.w700))),
              if (cur.length > 1)
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  style: const ButtonStyle(visualDensity: VisualDensity.compact),
                  segments: [for (final c in cur) ButtonSegment(value: c, label: Text(c == 'IQD' ? 'د.ع' : r'$'))],
                  selected: {_cur},
                  onSelectionChanged: (v) => setState(() => _cur = v.first),
                ),
            ]),
            const SizedBox(height: 10),
            Text(moneyAmt(bal?.balance ?? 0, _cur), style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: (bal?.balance ?? 0) < 0 ? const Color(0xFFFFB4B4) : Colors.white)),
            const SizedBox(height: 4),
            Text(
              (bal?.balance ?? 0) == 0 ? 'لا مستحقات معلّقة.' : ((bal!.balance > 0) ? 'مستحق لك.' : 'مستحق عليك.'),
              style: const TextStyle(color: Brand.gold2, fontWeight: FontWeight.w700),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        if (s.isProvider && f.companyDue != null) ...[
          StatTile('مستحقك عند الشركة', moneyAmt(f.companyDue!, 'IQD'), icon: Icons.apartment_rounded, color: Brand.ok),
          const SizedBox(height: 12),
        ],
        if (pts.isNotEmpty && pts.any((p) => p.value != 0)) ...[
          Section('حركة آخر 14 يومًا', [Bars(pts, color: s.isProvider ? Brand.bad : Brand.ok)]),
          const SizedBox(height: 12),
        ],
        if (f.toConfirm.isNotEmpty) ...[
          Section('دفعات بانتظار تأكيدك', [for (final p in f.toConfirm) _payRow(p, confirmable: true)]),
          const SizedBox(height: 12),
        ],
        if (f.awaiting.isNotEmpty) ...[
          Section('دفعات سجّلتها بانتظار التأكيد', [for (final p in f.awaiting) _payRow(p, cancellable: true)]),
          const SizedBox(height: 12),
        ],
        if (s.isProvider) ..._providerParties(f),
        if (s.isOwner) ..._ownerParties(f),
        OutlinedButton.icon(icon: const Icon(Icons.receipt_long_rounded), label: const Text('كشف الحساب الكامل'), onPressed: () => _statement('كشف الحساب')),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          icon: const Icon(Icons.event_available_rounded),
          label: const Text('الإغلاق الشهري'),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ClosingsScreen(session: s))),
        ),
        if (s.isDriver) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            icon: const Icon(Icons.insights_rounded),
            label: const Text('إحصاءات الرحلات والتقييم'),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StatsScreen(session: s))),
          ),
        ],
        if (f.payments.isNotEmpty) ...[
          const SizedBox(height: 12),
          Section('آخر الدفعات', [for (final p in f.payments.take(8)) _payRow(p)]),
        ],
        const SizedBox(height: 30),
      ]),
    );
  }

  List<Widget> _providerParties(Finance f) => [
        Section('أصحاب المركبات', [
          if (f.partners.isEmpty) Text('لا أصحاب مركبات بعد. أضفهم من تبويب «الشبكة».', style: TextStyle(color: context.muted)),
          for (final o in f.partners) _party('owner', o.id, o.name, o.balances[_cur], active: o.active),
        ]),
        const SizedBox(height: 12),
      ];

  List<Widget> _ownerParties(Finance f) => [
        Section('كباتني', [
          if (f.captains.isEmpty) Text('لا كباتن بعد. أضفهم من تبويب «الشبكة». أجر الكابتن يظهر هنا بعد انطلاق الرحلة.', style: TextStyle(color: context.muted)),
          for (final c in f.captains) _party('driver', c.id, c.name, c.balances[_cur], active: c.active),
        ]),
        const SizedBox(height: 12),
      ];

  Widget _party(String type, int id, String name, Bal? b, {required bool active}) {
    final v = b?.balance ?? 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        Expanded(
          child: InkWell(
            onTap: () => _statement(name, type: type, id: id),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$name${active ? '' : ' (موقوف)'}', style: const TextStyle(fontWeight: FontWeight.w800)),
              Text(v == 0 ? 'لا مستحقات' : (v < 0 ? 'عليك ${moneyAmt(-v, _cur)}' : 'لك ${moneyAmt(v, _cur)}'),
                  style: TextStyle(color: v < 0 ? Brand.bad : (v > 0 ? Brand.ok : context.muted), fontWeight: FontWeight.w700, fontSize: 13)),
            ]),
          ),
        ),
        TextButton.icon(onPressed: () => _pay(type, id, name, b), icon: const Icon(Icons.payments_rounded, size: 18), label: const Text('دفعة')),
      ]),
    );
  }

  Widget _payRow(PartnerPay p, {bool confirmable = false, bool cancellable = false}) {
    final label = switch (p.status) { 'pending' => 'بانتظار التأكيد', 'confirmed' => 'مؤكدة', 'rejected' => 'مرفوضة', _ => 'ملغاة' };
    final col = switch (p.status) { 'confirmed' => Brand.ok, 'rejected' => Brand.bad, 'pending' => Brand.warn, _ => context.muted };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('${p.incoming || confirmable ? 'من' : 'إلى'} ${p.party}', style: const TextStyle(fontWeight: FontWeight.w800))),
          Text(moneyAmt(p.amount, p.currency), style: const TextStyle(fontWeight: FontWeight.w900)),
        ]),
        const SizedBox(height: 2),
        Row(children: [
          Text(label, style: TextStyle(color: col, fontWeight: FontWeight.w700, fontSize: 12.5)),
          if (p.note.isNotEmpty) Expanded(child: Text(' · ${p.note}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.muted, fontSize: 12.5))),
        ]),
        if (p.status == 'rejected' && p.replyNote.isNotEmpty) Text('السبب: ${p.replyNote}', style: TextStyle(color: context.muted, fontSize: 12.5)),
        if (confirmable)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              Expanded(child: FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(0, 44), backgroundColor: Brand.ok, foregroundColor: Colors.white), onPressed: () => _decide(p, true), child: const Text('استلمت'))),
              const SizedBox(width: 10),
              Expanded(child: OutlinedButton(onPressed: () => _decide(p, false), child: const Text('لم أستلم'))),
            ]),
          ),
        if (cancellable) Align(alignment: AlignmentDirectional.centerStart, child: TextButton(onPressed: () => _cancel(p), child: const Text('إلغاء الدفعة'))),
      ]),
    );
  }
}

class _PaySheet extends StatefulWidget {
  final String name, currency;
  final double owed;
  const _PaySheet({required this.name, required this.currency, required this.owed});
  @override
  State<_PaySheet> createState() => _PaySheetState();
}

class _PaySheetState extends State<_PaySheet> {
  late final TextEditingController _amount = TextEditingController(text: widget.owed > 0 ? widget.owed.toStringAsFixed(0) : '');
  final _note = TextEditingController();
  late String _cur = widget.currency;
  String _method = 'cash';
  String? _err;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 18, 18, 18 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('دفعة إلى ${widget.name}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Text('تدخل الدفعة حسابكما بعد أن يؤكد المستلم استلامها من تطبيقه.', style: TextStyle(color: context.muted, fontSize: 13)),
          const SizedBox(height: 14),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(labelText: 'المبلغ', suffixText: _cur == 'IQD' ? 'د.ع' : r'$', errorText: _err),
          ),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: const [ButtonSegment(value: 'IQD', label: Text('دينار')), ButtonSegment(value: 'USD', label: Text('دولار'))],
            selected: {_cur},
            onSelectionChanged: (v) => setState(() => _cur = v.first),
          ),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: const [ButtonSegment(value: 'cash', label: Text('نقدًا')), ButtonSegment(value: 'transfer', label: Text('تحويل')), ButtonSegment(value: 'other', label: Text('أخرى'))],
            selected: {_method},
            onSelectionChanged: (v) => setState(() => _method = v.first),
          ),
          const SizedBox(height: 12),
          TextField(controller: _note, maxLength: 200, decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)')),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () {
              final v = double.tryParse(_amount.text.trim().replaceAll(',', '').replaceAll('٫', '.'));
              if (v == null || v <= 0) {
                setState(() => _err = 'اكتب مبلغًا صحيحًا');
                return;
              }
              Navigator.pop(context, (amount: v, cur: _cur, method: _method, note: _note.text.trim()));
            },
            child: const Text('سجّل الدفعة'),
          ),
        ]),
      ),
    );
  }
}
