import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../api.dart';
import '../format.dart';
import '../models.dart';
import '../session.dart';
import '../theme.dart';

/// مسح QR التذكرة لتأكيد صعود المسافر. التحقق كله على الخادم: التوقيع، وأن الرحلة لهذا السائق، وحالتها.
class ScanScreen extends StatefulWidget {
  final Session session;
  const ScanScreen({super.key, required this.session});
  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _ctl = MobileScannerController(formats: const [BarcodeFormat.qrCode], detectionSpeed: DetectionSpeed.noDuplicates);
  bool _busy = false;
  bool _torch = false;
  ({bool ok, String title, String detail, Trip? trip})? _result;

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  /// يستخرج رقم الحجز والتوقيع من رابط التحقق: .../verify/123?s=abc
  ({int id, String code})? _parse(String raw) {
    final u = Uri.tryParse(raw.trim());
    if (u == null) return null;
    final code = u.queryParameters['s'] ?? '';
    int? id;
    for (final seg in u.pathSegments.reversed) {
      id = int.tryParse(seg);
      if (id != null) break;
    }
    if (id == null || code.isEmpty) return null;
    return (id: id, code: code);
  }

  Future<void> _onDetect(BarcodeCapture cap) async {
    if (_busy || _result != null) return;
    final raw = cap.barcodes.isEmpty ? null : cap.barcodes.first.rawValue;
    if (raw == null) return;
    setState(() => _busy = true);
    final p = _parse(raw);
    if (p == null) {
      setState(() {
        _busy = false;
        _result = (ok: false, title: 'رمز غير معروف', detail: 'هذا ليس رمز تذكرة من أبراج طيبة.', trip: null);
      });
      return;
    }
    try {
      final r = await widget.session.api.board(p.id, p.code);
      final t = r.trip;
      final owe = t.collect != null ? 'حصّل نقدًا ${money(t.collect!)}.' : 'الدفع مكتمل.';
      setState(() => _result = (
            ok: true,
            title: r.already ? 'سبق تأكيد صعوده' : 'تم تأكيد الصعود',
            detail: '${t.passenger} · ${t.pax} ركاب\n${t.fromLine} ← ${t.toLine}\n$owe',
            trip: t,
          ));
    } on ApiError catch (e) {
      if (e.unauthorized) {
        await widget.session.logout(remote: false);
        if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
        return;
      }
      setState(() => _result = (
            ok: false,
            title: e.network ? 'لا يوجد اتصال' : 'تعذّر التأكيد',
            detail: e.network ? 'يحتاج المسح اتصالًا بالخادم للتحقق من التذكرة. حاول عند توفر الإنترنت.' : e.message,
            trip: null,
          ));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return Scaffold(
      appBar: AppBar(title: const Text('مسح تذكرة'), actions: [
        IconButton(
          tooltip: 'الفلاش',
          icon: Icon(_torch ? Icons.flash_on_rounded : Icons.flash_off_rounded),
          onPressed: () async {
            await _ctl.toggleTorch();
            setState(() => _torch = !_torch);
          },
        ),
      ]),
      body: Stack(children: [
        MobileScanner(
          controller: _ctl,
          onDetect: _onDetect,
          errorBuilder: (ctx, err, child) => Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Text('تعذّر تشغيل الكاميرا. تأكد من منح التطبيق إذن الكاميرا من إعدادات الهاتف.', textAlign: TextAlign.center, style: TextStyle(color: ctx.ink)),
            ),
          ),
        ),
        if (r == null)
          Center(
            child: Container(
              width: 250,
              height: 250,
              decoration: BoxDecoration(border: Border.all(color: Brand.gold, width: 3), borderRadius: BorderRadius.circular(24)),
            ),
          ),
        if (r == null)
          Positioned(
            bottom: 36,
            left: 24,
            right: 24,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(14)),
              child: Text(_busy ? 'جارٍ التحقق…' : 'وجّه الكاميرا إلى رمز QR في تذكرة المسافر', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
            ),
          ),
        if (r != null)
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
              decoration: BoxDecoration(
                color: context.card,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                border: Border(top: BorderSide(color: r.ok ? Brand.ok : Brand.bad, width: 4)),
              ),
              child: SafeArea(
                top: false,
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Icon(r.ok ? Icons.check_circle_rounded : Icons.error_rounded, color: r.ok ? Brand.ok : Brand.bad, size: 34),
                    const SizedBox(width: 10),
                    Expanded(child: Text(r.title, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: r.ok ? Brand.ok : Brand.bad))),
                  ]),
                  const SizedBox(height: 10),
                  Text(r.detail, style: const TextStyle(fontSize: 16, height: 1.6)),
                  const SizedBox(height: 16),
                  FilledButton(onPressed: () => setState(() => _result = null), child: const Text('مسح تذكرة أخرى')),
                  const SizedBox(height: 8),
                  OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: const Text('إغلاق')),
                ]),
              ),
            ),
          ),
      ]),
    );
  }
}
