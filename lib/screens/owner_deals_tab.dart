import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../api.dart' show ApiError;
import '../config.dart';
import '../format.dart';
import '../partner_models.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// عروض الرحلات على صاحب المركبة: يقبل أو يرفض بسبب، ثم يعيّن نفسه أو أحد كباتنه ومركبته ويحدد أجر الكابتن.
class OwnerDealsTab extends StatefulWidget {
  final Session session;
  final ValueChanged<int>? onOffers;
  const OwnerDealsTab({super.key, required this.session, this.onOffers});
  @override
  State<OwnerDealsTab> createState() => _OwnerDealsTabState();
}

class _OwnerDealsTabState extends State<OwnerDealsTab> {
  OwnerDeals? _d;
  String? _error;
  bool _loading = true;
  bool _busy = false;
  Timer? _timer;
  final Set<int> _seenOffers = {};
  bool _first = true;
  Session get s => widget.session;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(AppConfig.pollEvery, (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) setState(() => _loading = true);
    try {
      final d = await s.partner.ownerDeals();
      if (!mounted) return;
      // تنبيه صوتي واهتزاز عند وصول عرض جديد أثناء فتح التطبيق (بعد أول تحميل)
      final fresh = d.offers.where((o) => !_seenOffers.contains(o.id)).toList();
      _seenOffers
        ..clear()
        ..addAll(d.offers.map((o) => o.id));
      if (!_first && fresh.isNotEmpty) {
        SystemSound.play(SystemSoundType.alert);
        HapticFeedback.heavyImpact();
        if (mounted) toast(context, fresh.length == 1 ? 'وصلك عرض رحلة جديد.' : 'وصلتك ${fresh.length} عروض جديدة.');
      }
      _first = false;
      setState(() {
        _d = d;
        _error = null;
      });
      widget.onOffers?.call(d.offers.length);
    } on ApiError catch (e) {
      if (e.unauthorized) {
        await s.logout(remote: false);
        return;
      }
      if (mounted && (!silent || _d == null)) setState(() => _error = e.network ? 'لا يوجد اتصال بالإنترنت.' : e.message);
    } finally {
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  Future<void> _run(Future<void> Function() f, String done) async {
    setState(() => _busy = true);
    try {
      await f();
      if (mounted) toast(context, done);
      await _load(silent: true);
    } on ApiError catch (e) {
      if (e.unauthorized) {
        await s.logout(remote: false);
      } else if (mounted) {
        toast(context, e.network ? 'لا يوجد اتصال. أعد المحاولة.' : e.message, bad: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _accept(Deal d) async {
    final price = '${moneyAmt(d.price, d.currency)} ${d.modeLabel}';
    if (!await confirm(context, 'قبول العرض', 'ستنفّذ الرحلة ${d.from} ← ${d.to} بسعر $price. بعد القبول تعيّن الكابتن والمركبة.', 'قبول')) return;
    await _run(() => s.partner.dealRespond(d.id, true), 'قبلت العرض. عيّن الكابتن والمركبة الآن.');
  }

  Future<void> _reject(Deal d) async {
    final r = await askText(context, 'رفض العرض', 'سبب الرفض (مطلوب)', minLen: 3, yes: 'رفض');
    if (r == null) return;
    await _run(() => s.partner.dealRespond(d.id, false, r), 'رُفض العرض وأُبلغ المزوّد.');
  }

  Future<void> _assign(Deal d) async {
    List<CaptainRow> caps;
    List<OwnerVehicle> vehicles;
    try {
      caps = (await s.partner.captains()).where((c) => c.active).toList();
      vehicles = (await s.partner.vehicles()).where((v) => v.active).toList();
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message, bad: true);
      return;
    }
    if (!mounted) return;
    final res = await showModalBottomSheet<({int driver, int? vehicle, double? fee})>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AssignSheet(deal: d, captains: caps, vehicles: vehicles, selfDriverId: s.driver?.id),
    );
    if (res == null) return;
    await _run(() => s.partner.dealAssign(d.id, driverId: res.driver, vehicleId: res.vehicle, driverFee: res.fee), 'تم التعيين. ستظهر الرحلة في تبويب «الرحلات» لدى الكابتن.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(appBar: AppBar(title: const Text('العروض')), body: _body());
  }

  Widget _body() {
    if (_loading && _d == null) return const SkeletonList();
    if (_error != null && _d == null) return ErrorRetry(message: _error!, onRetry: _load);
    final d = _d!;
    if (d.offers.isEmpty && d.active.isEmpty && d.past.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(children: [SizedBox(height: MediaQuery.of(context).size.height * .55, child: const EmptyState(icon: Icons.local_offer_rounded, title: 'لا عروض بعد', hint: 'عندما يعرض عليك المزوّد رحلة بسعر خاص تظهر هنا لتقبلها أو ترفضها.'))]),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.all(14), children: [
        if (_error != null) ...[Notice(Icons.cloud_off_rounded, _error!, Brand.warn), const SizedBox(height: 12)],
        if (d.offers.isNotEmpty) ...[_h('عروض بانتظار ردّك'), for (final x in d.offers) ...[_card(x), const SizedBox(height: 12)]],
        if (d.active.isNotEmpty) ...[_h('رحلاتك المقبولة'), for (final x in d.active) ...[_card(x), const SizedBox(height: 12)]],
        if (d.past.isNotEmpty) ...[_h('سابقة'), for (final x in d.past) ...[_card(x), const SizedBox(height: 12)]],
        const SizedBox(height: 30),
      ]),
    );
  }

  Widget _h(String t) => Padding(padding: const EdgeInsets.only(bottom: 8, top: 4), child: Text(t, style: TextStyle(color: context.muted, fontWeight: FontWeight.w800)));

  Widget _card(Deal d) {
    final fresh = d.status == 'offered';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: context.card, borderRadius: BorderRadius.circular(22), border: Border.all(color: fresh ? Brand.gold : context.line, width: fresh ? 2 : 1), boxShadow: context.shadow),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('${d.from} ← ${d.to}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900))),
          StatusPill(d.status, d.statusLabel),
        ]),
        const SizedBox(height: 6),
        if (d.departAt != null) Text(whenLabel(d.departAt!), style: TextStyle(color: context.muted, fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: StatTile('سعرك ${d.modeLabel}', moneyAmt(d.price, d.currency), color: Brand.ok)),
          const SizedBox(width: 10),
          Expanded(child: StatTile(d.mode == 'per_seat' ? 'مقاعد محجوزة' : 'مقاعد', '${d.seatsSold} / ${d.seatsTotal}')),
        ]),
        if (d.mode == 'per_seat') Padding(padding: const EdgeInsets.only(top: 8), child: Text('مستحقك الحالي: ${moneyAmt(d.ownerAmount, d.currency)} (يُحسب على المقاعد عند الانطلاق).', style: TextStyle(color: context.muted, fontSize: 13))),
        if (d.driverName.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('الكابتن: ${d.driverName}${d.driverFee != null ? ' — أجره ${moneyAmt(d.driverFee!, d.currency)}' : ''}', style: const TextStyle(fontWeight: FontWeight.w700))),
        if (d.status == 'offered' && d.expiresAt != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('رُدّ قبل ${whenLabel(d.expiresAt!)} وإلا تنتهي مهلة العرض.', style: const TextStyle(color: Brand.warn, fontWeight: FontWeight.w800))),
        if (d.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('ملاحظة المزوّد: ${d.note}', style: TextStyle(color: context.muted))),
        if (d.status == 'rejected' && d.replyNote.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('سبب رفضك: ${d.replyNote}', style: TextStyle(color: context.muted))),
        if (d.accrued) Padding(padding: const EdgeInsets.only(top: 8), child: Text('رُحّل المبلغ إلى حسابك: ${moneyAmt(d.ownerAmount, d.currency)}', style: const TextStyle(color: Brand.ok, fontWeight: FontWeight.w800))),
        if (d.canRespond) ...[
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: FilledButton(onPressed: _busy ? null : () => _accept(d), child: const Text('قبول'))),
            const SizedBox(width: 10),
            Expanded(child: OutlinedButton(onPressed: _busy ? null : () => _reject(d), child: const Text('رفض'))),
          ]),
        ],
        if (d.canAssign) ...[
          const SizedBox(height: 12),
          FilledButton.icon(onPressed: _busy ? null : () => _assign(d), icon: const Icon(Icons.assignment_ind_rounded), label: Text(d.driverId == null ? 'تعيين الكابتن والمركبة' : 'تغيير الكابتن أو المركبة')),
        ],
      ]),
    );
  }
}

class _AssignSheet extends StatefulWidget {
  final Deal deal;
  final List<CaptainRow> captains;
  final List<OwnerVehicle> vehicles;
  final int? selfDriverId;
  const _AssignSheet({required this.deal, required this.captains, required this.vehicles, required this.selfDriverId});
  @override
  State<_AssignSheet> createState() => _AssignSheetState();
}

class _AssignSheetState extends State<_AssignSheet> {
  int? _driver;
  int? _vehicle;
  final _fee = TextEditingController();

  @override
  void initState() {
    super.initState();
    _driver = widget.deal.driverId ?? widget.selfDriverId;
    if (_driver != null && !widget.captains.any((c) => c.id == _driver)) _driver = widget.captains.isNotEmpty ? widget.captains.first.id : null;
    if (widget.vehicles.length == 1) _vehicle = widget.vehicles.first.id;
    if (widget.deal.driverFee != null) _fee.text = widget.deal.driverFee!.toStringAsFixed(0);
  }

  @override
  void dispose() {
    _fee.dispose();
    super.dispose();
  }

  bool get _self => _driver == widget.selfDriverId;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 18, 18, 18 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('تعيين الكابتن والمركبة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(height: 14),
          DropdownButtonFormField<int>(
            value: _driver,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'الكابتن'),
            items: [for (final c in widget.captains) DropdownMenuItem(value: c.id, child: Text(c.self ? '${c.name} (أنا)' : c.name))],
            onChanged: (v) => setState(() => _driver = v),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            value: _vehicle,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'المركبة'),
            items: [for (final v in widget.vehicles) DropdownMenuItem(value: v.id, child: Text('${v.label.isEmpty ? 'مركبة ${v.id}' : v.label} — ${v.seats} مقاعد'))],
            onChanged: (v) => setState(() => _vehicle = v),
          ),
          if (_driver != null && !_self) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _fee,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(labelText: 'أجر الكابتن عن الرحلة (اختياري)', suffixText: widget.deal.currency == 'IQD' ? 'د.ع' : widget.deal.currency, helperText: 'يُسجَّل في حساب الكابتن عند انطلاق الرحلة.'),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _driver == null
                ? null
                : () {
                    final fee = double.tryParse(_fee.text.trim().replaceAll(',', ''));
                    Navigator.pop(context, (driver: _driver!, vehicle: _vehicle, fee: _self ? null : fee));
                  },
            child: const Text('حفظ التعيين'),
          ),
        ]),
      ),
    );
  }
}
