import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../api.dart';
import '../format.dart';
import '../models.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'scan_screen.dart';

/// رحلة مطار واحدة: بيانات المسافر والموعد، اتصال/واتساب/ملاحة، وخطوات الحالة المسموحة من الخادم فقط.
class AirportTripScreen extends StatefulWidget {
  final Session session;
  final AirportTrip trip;
  const AirportTripScreen({super.key, required this.session, required this.trip});
  @override
  State<AirportTripScreen> createState() => _AirportTripScreenState();
}

class _AirportTripScreenState extends State<AirportTripScreen> {
  late AirportTrip t = widget.trip;
  bool _busy = false;

  static const _labels = {
    'accepted': 'قبول الرحلة',
    'on_way': 'انطلقت إلى المسافر',
    'arrived': 'وصلت',
    'picked': 'استلمت المسافر',
    'completed': 'إنهاء الرحلة',
    'no_show': 'المسافر لم يحضر',
    'pending_assign': 'اعتذار عن الرحلة',
  };

  Future<void> _go(String to) async {
    var note = '';
    if (to == 'pending_assign' || to == 'no_show' || to == 'completed') {
      final yes = await confirm(context, _labels[to] ?? to, to == 'completed' && t.collect != null ? 'تأكد أنك حصّلت ${money(t.collect!)} من المسافر.' : 'هل أنت متأكد؟', 'نعم');
      if (!yes) return;
    }
    if (to == 'pending_assign') {
      note = await askText(context, 'سبب الاعتذار', 'السبب (اختياري)') ?? '';
    }
    setState(() => _busy = true);
    try {
      final n = await widget.session.api.airportStatus(t.id, to, note: note);
      if (mounted) setState(() => t = n);
      if (mounted && (to == 'pending_assign')) Navigator.of(context).pop();
    } on ApiError catch (e) {
      if (e.unauthorized) {
        await widget.session.logout(remote: false);
        return;
      }
      if (mounted) toast(context, e.network ? 'لا يوجد اتصال. حاول عند توفر الإنترنت.' : e.message, bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _scan() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ScanScreen(session: widget.session, airport: true)));
    try {
      final n = await widget.session.api.airportTrip(t.id);
      if (mounted) setState(() => t = n);
    } catch (_) {}
  }

  Widget _row(String k, String v) => v.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 96, child: Text(k, style: TextStyle(color: context.muted))),
            Expanded(child: Text(v, style: const TextStyle(fontWeight: FontWeight.w700, height: 1.5))),
          ]),
        );

  Future<void> _nav(String url) async {
    if (url.isEmpty) return;
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final steps = t.next.where((k) => _labels.containsKey(k) && k != 'picked').toList();
    return Scaffold(
      appBar: AppBar(title: Text('رحلة ${t.ref}')),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        Section(t.statusLabel, [
          _row('الاتجاه', t.directionLabel),
          _row('الموعد', whenLabel(t.pickupAt)),
          _row('المطار', t.airport + (t.flightNo.isEmpty ? '' : ' · رحلة ${t.flightNo}')),
          _row('من', t.from),
          _row('إلى', t.to),
          _row('نقطة الالتقاء', t.meetingPoint + (t.placeDetails.isEmpty ? '' : '\n${t.placeDetails}')),
          _row('المسافر', '${t.passenger} · ${t.pax} ركاب · ${t.bags} حقائب'),
          _row('الانتظار المجاني', t.freeWaitMin > 0 ? '${t.freeWaitMin} دقيقة' : ''),
          _row('ملاحظات', t.notes),
          if (t.collect != null) _row('المطلوب تحصيله', money(t.collect!)),
          if (t.payout != null) _row('أجرتك', money(t.payout!)),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(onPressed: () => callPhone(t.phone), icon: const Icon(Icons.call_rounded), label: const Text('اتصال')),
          OutlinedButton.icon(onPressed: () => whatsapp(t.phone), icon: const Icon(Icons.chat_rounded), label: const Text('واتساب')),
          if (t.navPickup.isNotEmpty) OutlinedButton.icon(onPressed: () => _nav(t.navPickup), icon: const Icon(Icons.navigation_rounded), label: const Text('الاستلام')),
          if (t.navAirport.isNotEmpty) OutlinedButton.icon(onPressed: () => _nav(t.navAirport), icon: const Icon(Icons.flight_rounded), label: const Text('المطار')),
        ]),
        const SizedBox(height: 14),
        if (t.canBoardScan) FilledButton.icon(onPressed: _busy ? null : _scan, icon: const Icon(Icons.qr_code_scanner_rounded), label: const Text('مسح تذكرة المسافر')),
        for (final k in steps)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: (k == 'pending_assign' || k == 'no_show')
                ? OutlinedButton(onPressed: _busy ? null : () => _go(k), child: Text(_labels[k]!))
                : FilledButton(onPressed: _busy ? null : () => _go(k), child: Text(_labels[k]!)),
          ),
        if (t.next.contains('picked') && !t.canBoardScan)
          Padding(padding: const EdgeInsets.only(top: 8), child: FilledButton(onPressed: _busy ? null : () => _go('picked'), child: Text(_labels['picked']!))),
        if (t.canBoardScan && t.next.contains('picked'))
          Padding(padding: const EdgeInsets.only(top: 8), child: TextButton(onPressed: _busy ? null : () => _go('picked'), child: const Text('تعذّر المسح: تأكيد الاستلام يدويًا'))),
      ]),
    );
  }
}
