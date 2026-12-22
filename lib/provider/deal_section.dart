import 'package:flutter/material.dart';
import '../api.dart' show ApiError;
import '../format.dart';
import '../partner_models.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// قسم «الاتفاق مع صاحب مركبة» داخل تفاصيل رحلة المزوّد: عرض الرحلة على صاحب مركبة بسعر خاص
/// (ثابت للرحلة أو للمقعد)، ومتابعة حالته وهامش المزوّد. سعر الشركة وهامشك لا يراهما صاحب المركبة.
class DealSection extends StatefulWidget {
  final Session session;
  final int departureId;
  final bool canOffer;
  final Future<void> Function() onChanged;
  const DealSection({super.key, required this.session, required this.departureId, required this.canOffer, required this.onChanged});
  @override
  State<DealSection> createState() => _DealSectionState();
}

class _DealSectionState extends State<DealSection> {
  Deal? _deal;
  bool _loading = true, _busy = false;
  String? _error;
  Session get s => widget.session;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await s.partner.tripDeal(widget.departureId);
      if (mounted) setState(() {
        _deal = d;
        _error = null;
      });
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.network ? 'لا يوجد اتصال بالإنترنت.' : e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _offer() async {
    List<OwnerRow> owners;
    try {
      owners = (await s.partner.owners()).where((o) => o.active).toList();
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message, bad: true);
      return;
    }
    if (!mounted) return;
    if (owners.isEmpty) {
      toast(context, 'لا أصحاب مركبات فعّالين. أضف واحدًا من تبويب «الشبكة».', bad: true);
      return;
    }
    final r = await showModalBottomSheet<({int owner, String mode, double price, String note, int hours})>(context: context, isScrollControlled: true, builder: (_) => _OfferSheet(owners: owners));
    if (r == null) return;
    setState(() => _busy = true);
    try {
      await s.partner.offer(widget.departureId, ownerId: r.owner, mode: r.mode, price: r.price, note: r.note, respondHours: r.hours);
      if (mounted) toast(context, 'أُرسل العرض. سيصله إشعار ليقبل أو يرفض.');
      await _load();
      await widget.onChanged();
    } on ApiError catch (e) {
      if (mounted) toast(context, e.network ? 'لا يوجد اتصال. أعد المحاولة.' : e.message, bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel(Deal d) async {
    if (!await confirm(context, 'إلغاء العرض', 'يُلغى الاتفاق مع ${d.ownerName} ويمكنك عرض الرحلة على غيره.', 'إلغاء العرض')) return;
    setState(() => _busy = true);
    try {
      await s.partner.dealCancel(d.id);
      if (mounted) toast(context, 'أُلغي العرض.');
      await _load();
      await widget.onChanged();
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message, bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Section('الاتفاق مع صاحب مركبة', [Skeleton(height: 40)]);
    final d = _deal;
    final live = d != null && (d.status == 'offered' || d.status == 'accepted');
    return Section('الاتفاق مع صاحب مركبة', [
      if (_error != null) Text(_error!, style: const TextStyle(color: Brand.bad)),
      if (d == null && _error == null) Text('الرحلة عندك مباشرةً. يمكنك عرضها على صاحب مركبة بسعر تتفقان عليه، فتبقى لك الفروق.', style: TextStyle(color: context.muted)),
      if (d != null) ...[
        Row(children: [
          Expanded(child: Text(d.ownerName, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900))),
          StatusPill(d.status, d.statusLabel),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: StatTile('سعر صاحب المركبة ${d.modeLabel}', moneyAmt(d.price, d.currency), color: Brand.bad)),
          if (d.companyAmount != null) ...[const SizedBox(width: 10), Expanded(child: StatTile('سعر الشركة لك', moneyAmt(d.companyAmount!, d.currency), color: Brand.ok))],
        ]),
        if (d.margin != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('هامشك التقديري: ${moneyAmt(d.margin!, d.currency)}${d.mode == 'per_seat' ? ' (يتغير مع المقاعد المحجوزة)' : ''}', style: TextStyle(fontWeight: FontWeight.w800, color: d.margin! >= 0 ? Brand.ok : Brand.bad))),
        if (d.driverName.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('الكابتن: ${d.driverName}', style: const TextStyle(fontWeight: FontWeight.w700))),
        if (d.status == 'offered' && d.expiresAt != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('مهلة الرد تنتهي ${whenLabel(d.expiresAt!)}', style: TextStyle(color: context.muted))),
        if (d.status == 'expired') Padding(padding: const EdgeInsets.only(top: 6), child: Text('انتهت المهلة دون رد. يمكنك عرض الرحلة على غيره.', style: TextStyle(color: context.muted))),
        if (d.status == 'rejected' && d.replyNote.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('سبب الرفض: ${d.replyNote}', style: TextStyle(color: context.muted))),
        if (d.accrued) Padding(padding: const EdgeInsets.only(top: 6), child: Text('رُحّل المبلغ إلى حساب صاحب المركبة.', style: TextStyle(color: context.muted, fontSize: 13))),
      ],
      if (d != null && d.canCancel) ...[const SizedBox(height: 10), OutlinedButton(onPressed: _busy ? null : () => _cancel(d), child: const Text('إلغاء العرض'))],
      if (widget.canOffer && !live && !(d?.accrued ?? false)) ...[
        const SizedBox(height: 10),
        FilledButton.icon(onPressed: _busy ? null : _offer, icon: const Icon(Icons.local_offer_rounded), label: Text(d == null ? 'عرض الرحلة على صاحب مركبة' : 'عرض جديد')),
      ],
    ]);
  }
}

class _OfferSheet extends StatefulWidget {
  final List<OwnerRow> owners;
  const _OfferSheet({required this.owners});
  @override
  State<_OfferSheet> createState() => _OfferSheetState();
}

class _OfferSheetState extends State<_OfferSheet> {
  int? _owner;
  String _mode = 'fixed_trip';
  int _hours = 0; // 0 = بلا مهلة (يحدده المزوّد، لا قيمة افتراضية من النظام)
  final _price = TextEditingController(), _note = TextEditingController();
  String? _err;

  @override
  void dispose() {
    _price.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 18, 18, 18 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('عرض الرحلة على صاحب مركبة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(height: 14),
          DropdownButtonFormField<int>(
            value: _owner,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'صاحب المركبة'),
            items: [for (final o in widget.owners) DropdownMenuItem(value: o.id, child: Text(o.name))],
            onChanged: (v) => setState(() => _owner = v),
          ),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: const [ButtonSegment(value: 'fixed_trip', label: Text('سعر ثابت للرحلة')), ButtonSegment(value: 'per_seat', label: Text('سعر للمقعد'))],
            selected: {_mode},
            onSelectionChanged: (v) => setState(() => _mode = v.first),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _price,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(labelText: _mode == 'fixed_trip' ? 'مبلغ الرحلة كاملة' : 'المبلغ عن كل مقعد محجوز', suffixText: 'د.ع', errorText: _err),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            value: _hours,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'مهلة الرد'),
            items: const [
              DropdownMenuItem(value: 0, child: Text('بلا مهلة')),
              DropdownMenuItem(value: 1, child: Text('ساعة واحدة')),
              DropdownMenuItem(value: 3, child: Text('3 ساعات')),
              DropdownMenuItem(value: 6, child: Text('6 ساعات')),
              DropdownMenuItem(value: 12, child: Text('12 ساعة')),
              DropdownMenuItem(value: 24, child: Text('24 ساعة')),
            ],
            onChanged: (v) => setState(() => _hours = v ?? 0),
          ),
          const SizedBox(height: 12),
          TextField(controller: _note, maxLength: 200, decoration: const InputDecoration(labelText: 'ملاحظة لصاحب المركبة (اختياري)')),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () {
              final p = double.tryParse(_price.text.trim().replaceAll(',', ''));
              if (_owner == null || p == null || p <= 0) {
                setState(() => _err = 'اختر صاحب المركبة واكتب سعرًا صحيحًا.');
                return;
              }
              Navigator.pop(context, (owner: _owner!, mode: _mode, price: p, note: _note.text.trim(), hours: _hours));
            },
            child: const Text('إرسال العرض'),
          ),
        ]),
      ),
    );
  }
}
