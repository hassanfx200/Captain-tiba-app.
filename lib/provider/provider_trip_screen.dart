import 'package:flutter/material.dart';
import '../api.dart' show ApiError;
import '../format.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'deal_section.dart';
import 'provider_api.dart';
import 'provider_state.dart';
import 'provider_trips_tab.dart' show moneyOf;

class ProviderTripScreen extends StatefulWidget {
  final ProviderState st;
  final int tripId;
  final PTrip initial;
  const ProviderTripScreen({super.key, required this.st, required this.tripId, required this.initial});
  @override
  State<ProviderTripScreen> createState() => _ProviderTripScreenState();
}

class _ProviderTripScreenState extends State<ProviderTripScreen> {
  late PTrip _t = widget.initial;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    try {
      final t = await widget.st.api.trip(widget.tripId);
      if (mounted) setState(() {
        _t = t;
        _error = null;
      });
    } on ApiError catch (e) {
      if (e.unauthorized) {
        await widget.st.session.logout(remote: false);
        if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
        return;
      }
      if (mounted) setState(() => _error = e.network ? 'لا يوجد اتصال. تُعرض آخر بيانات محفوظة.' : e.message);
    }
  }

  /// ينفّذ إجراءً على الخادم ثم يحدّث القوائم. يعيد true عند النجاح.
  Future<bool> _act(Future<void> Function() f, String done) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await f();
      if (mounted) toast(context, done);
      await widget.st.afterAction();
      return true;
    } on ApiError catch (e) {
      if (e.unauthorized) {
        await widget.st.session.logout(remote: false);
        if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
      } else if (mounted) {
        toast(context, e.message, bad: true);
      }
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _accept() async {
    if (!await confirm(context, 'قبول الرحلة', 'ستلتزم بتنفيذ هذه الرحلة بسائق ومركبة من عندك. بعد القبول تُعيّن السائق والمركبة.', 'قبول')) return;
    final ok = await _act(() async {
      final t = await widget.st.api.respond(_t.id, true);
      if (t != null && mounted) setState(() => _t = t);
    }, 'تم قبول الرحلة. عيّن السائق والمركبة الآن.');
    if (ok) await _reload();
  }

  Future<void> _reject() async {
    final c = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('رفض الرحلة'),
        content: TextField(
          controller: c,
          maxLength: 200,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'سبب الرفض (مطلوب)', hintText: 'مثال: لا تتوفر مركبة في هذا الموعد'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('تراجع')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(110, 44), backgroundColor: Brand.bad),
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: const Text('رفض'),
          ),
        ],
      ),
    );
    if (reason == null) return;
    if (reason.length < 3) {
      if (mounted) toast(context, 'اكتب سبب الرفض.', bad: true);
      return;
    }
    final ok = await _act(() async {
      await widget.st.api.respond(_t.id, false, reason);
    }, 'تم رفض الرحلة وأُعيدت للإدارة.');
    if (ok && mounted) Navigator.of(context).pop(); // الرحلة لم تعد لك
  }

  Future<void> _assign() async {
    if (widget.st.fleet == null) await widget.st.refreshFleet();
    final fleet = widget.st.fleet;
    if (!mounted) return;
    if (fleet == null || fleet.drivers.isEmpty) {
      toast(context, 'لا سائقين مسجّلين عندك. اطلب من الإدارة إضافة سائقيك.', bad: true);
      return;
    }
    final vehicles = fleet.vehicles.where((v) => v.active).toList();
    final res = await showModalBottomSheet<({int driver, int? vehicle})>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _AssignSheet(drivers: fleet.drivers, vehicles: vehicles, current: _t),
    );
    if (res == null) return;
    await _act(() async {
      final t = await widget.st.api.assign(_t.id, res.driver, res.vehicle);
      if (mounted) setState(() => _t = t);
    }, 'تم تعيين السائق والمركبة.');
  }

  @override
  Widget build(BuildContext context) {
    final t = _t;
    return Scaffold(
      appBar: AppBar(title: const Text('تفاصيل الرحلة')),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: ListView(padding: const EdgeInsets.all(14), children: [
          if (_error != null) ...[Notice(Icons.error_outline_rounded, _error!, Brand.warn), const SizedBox(height: 12)],
          Section('الرحلة', [
            Text('${t.from} ← ${t.to}', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: context.ink)),
            const SizedBox(height: 8),
            Row(children: [
              Icon(Icons.schedule_rounded, size: 18, color: context.muted),
              const SizedBox(width: 6),
              Text(whenLabel(t.departAt), style: TextStyle(color: context.muted, fontWeight: FontWeight.w600)),
            ]),
            const SizedBox(height: 6),
            Row(children: [
              Icon(Icons.event_seat_rounded, size: 18, color: context.muted),
              const SizedBox(width: 6),
              Text('المقاعد المحجوزة: ${t.seatsSold} من ${t.seatsTotal}', style: TextStyle(color: context.muted, fontWeight: FontWeight.w600)),
            ]),
            if (t.costAmount != null) ...[
              const SizedBox(height: 6),
              Row(children: [
                Icon(Icons.payments_rounded, size: 18, color: context.muted),
                const SizedBox(width: 6),
                Text('مستحقك التقديري: ${moneyOf(t.costAmount!, t.costCurrency)}', style: TextStyle(color: context.muted, fontWeight: FontWeight.w600)),
              ]),
            ],
            if (t.note.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('ملاحظة: ${t.note}', style: TextStyle(color: context.muted)),
            ],
          ]),
          if (t.canRespond) ...[
            const SizedBox(height: 12),
            const Notice(Icons.hourglass_top_rounded, 'الإدارة تنتظر ردّك على هذه الرحلة.', Brand.warn),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _busy ? null : _accept,
              icon: const Icon(Icons.check_circle_rounded),
              label: const Text('قبول الرحلة'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _busy ? null : _reject,
              icon: const Icon(Icons.cancel_rounded, color: Brand.bad),
              label: const Text('رفض مع ذكر السبب', style: TextStyle(color: Brand.bad)),
            ),
          ],
          if (t.providerStatus != 'pending') ...[
            const SizedBox(height: 12),
            Section('السائق والمركبة', [
              if (t.driver == null)
                Text('لم يُعيَّن سائق بعد.', style: TextStyle(color: t.canAssign ? Brand.bad : context.muted, fontWeight: FontWeight.w700))
              else ...[
                Text(t.driver!.name, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: context.ink)),
                const SizedBox(height: 4),
                Text(t.driver!.phone, textDirection: TextDirection.ltr, style: TextStyle(color: context.muted)),
                if (t.vehicle != null) ...[
                  const SizedBox(height: 6),
                  Text([t.vehicle!.model, t.vehicle!.color, t.vehicle!.plate].where((e) => e.isNotEmpty).join(' — '), style: TextStyle(color: context.muted)),
                ],
              ],
              if (t.canAssign) ...[
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _busy ? null : _assign,
                  icon: const Icon(Icons.assignment_ind_rounded),
                  label: Text(t.driver == null ? 'تعيين السائق والمركبة' : 'تغيير السائق أو المركبة'),
                ),
              ],
            ]),
            const SizedBox(height: 12),
            DealSection(session: widget.st.session, departureId: t.id, canOffer: t.canAssign, onChanged: () async {
              await _reload();
              await widget.st.afterAction();
            }),
            const SizedBox(height: 12),
            Section('الركاب (${t.passengers.fold<int>(0, (a, p) => a + p.pax)})', [
              if (t.passengers.isEmpty) Text('لا حجوزات مؤكدة حتى الآن.', style: TextStyle(color: context.muted)),
              for (final p in t.passengers)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(p.name, style: TextStyle(fontWeight: FontWeight.w700, color: context.ink)),
                        Text('${p.pax} مقعد${p.bags > 0 ? ' — ${p.bags} حقيبة' : ''}', style: TextStyle(color: context.muted, fontSize: 13)),
                      ]),
                    ),
                    if (p.phone.isNotEmpty) ...[
                      IconButton(onPressed: () => callPhone(p.phone), icon: const Icon(Icons.call_rounded)),
                      IconButton(onPressed: () => whatsapp(p.phone), icon: const Icon(Icons.chat_rounded)),
                    ],
                  ]),
                ),
            ]),
          ],
          const SizedBox(height: 24),
        ]),
      ),
    );
  }
}

class _AssignSheet extends StatefulWidget {
  final List<PDriver> drivers;
  final List<PVehicle> vehicles;
  final PTrip current;
  const _AssignSheet({required this.drivers, required this.vehicles, required this.current});
  @override
  State<_AssignSheet> createState() => _AssignSheetState();
}

class _AssignSheetState extends State<_AssignSheet> {
  int? _driver;
  int? _vehicle;

  @override
  void initState() {
    super.initState();
    _driver = widget.current.driver?.id;
    _vehicle = widget.current.vehicle?.id;
    if (_driver != null && !widget.drivers.any((d) => d.id == _driver)) _driver = null;
    if (_vehicle != null && !widget.vehicles.any((v) => v.id == _vehicle)) _vehicle = null;
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 18, 18, 18 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('تعيين السائق والمركبة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: context.ink)),
          const SizedBox(height: 14),
          DropdownButtonFormField<int>(
            value: _driver,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'السائق'),
            items: [for (final d in widget.drivers) DropdownMenuItem(value: d.id, child: Text(d.name))],
            onChanged: (v) => setState(() {
              if (v == null) return;
              _driver = v;
              // نقترح مركبة السائق المعتادة إن كانت فعّالة ولم يختر المزوّد مركبة بعد
              final d = widget.drivers.firstWhere((x) => x.id == v);
              if (d.vehicleId != null && widget.vehicles.any((x) => x.id == d.vehicleId)) _vehicle = d.vehicleId;
            }),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            value: _vehicle,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'المركبة (اختياري)'),
            items: [
              for (final v in widget.vehicles) DropdownMenuItem(value: v.id, child: Text('${v.label.isEmpty ? 'مركبة ${v.id}' : v.label} — ${v.seats} مقاعد')),
            ],
            onChanged: (v) => setState(() => _vehicle = v),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _driver == null ? null : () => Navigator.pop(context, (driver: _driver!, vehicle: _vehicle)),
            child: const Text('حفظ التعيين'),
          ),
        ]),
      ),
    );
  }
}
