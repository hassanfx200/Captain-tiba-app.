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
  final bool airport; // تذاكر «درب المطار»: التحقق على مسار المطار
  const ScanScreen({super.key, required this.session, this.airport = false});
  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> with WidgetsBindingObserver {
  // لا يبدأ تلقائيًا: نبدؤه بأنفسنا ونعيده بعد منح الإذن أو العودة للتطبيق (يمنع بقاء المعاينة سوداء بعد نافذة الإذن)
  final _ctl = MobileScannerController(formats: const [BarcodeFormat.qrCode], detectionSpeed: DetectionSpeed.noDuplicates, autoStart: false);
  String? _camError;
  bool _starting = false;
  final _manual = TextEditingController();
  bool _busy = false;
  bool _torch = false;
  ({bool ok, String title, String detail, Trip? trip})? _result;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState st) {
    if (st == AppLifecycleState.resumed) {
      _start(); // بعد نافذة الإذن أو العودة من الإعدادات
    } else if (st == AppLifecycleState.paused) {
      _ctl.stop();
    }
  }

  Future<void> _start() async {
    if (_starting || !mounted) return;
    _starting = true;
    try {
      if (!_ctl.value.isRunning) await _ctl.start();
      if (mounted) setState(() => _camError = null);
    } on MobileScannerException catch (e) {
      if (mounted) setState(() => _camError = _explain(e));
    } catch (e) {
      if (mounted) setState(() => _camError = 'تعذّر تشغيل الكاميرا ($e).');
    } finally {
      _starting = false;
    }
  }

  String _explain(MobileScannerException e) => switch (e.errorCode) {
        MobileScannerErrorCode.permissionDenied => 'إذن الكاميرا غير ممنوح. افتح إعدادات الهاتف ← التطبيقات ← دَرْب ← الأذونات ← الكاميرا، ثم ارجع واضغط «إعادة المحاولة».',
        MobileScannerErrorCode.unsupported => 'هذا الجهاز لا يدعم قراءة الرموز بالكاميرا.',
        _ => 'تعذّر تشغيل الكاميرا${e.errorDetails?.message == null ? '' : ' (${e.errorDetails!.message})'}.',
      };

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _manual.dispose();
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

  Future<void> _onDetect(BarcodeCapture? cap, {String? raw}) async {
    if (_busy || _result != null) return;
    raw ??= (cap == null || cap.barcodes.isEmpty) ? null : cap.barcodes.first.rawValue;
    if (raw == null) return;
    setState(() => _busy = true);
    final p = widget.airport ? (id: 0, code: raw.trim()) : _parse(raw);
    if (p == null) {
      setState(() {
        _busy = false;
        _result = (ok: false, title: 'رمز غير معروف', detail: 'هذا ليس رمز تذكرة من درب.', trip: null);
      });
      return;
    }
    try {
      if (widget.airport) {
        final a = await widget.session.api.airportBoard(p.code);
        final owe = a.collect != null ? 'حصّل نقدًا ${money(a.collect!)}.' : 'الدفع مكتمل.';
        setState(() => _result = (ok: true, title: 'تم تأكيد الصعود', detail: '${a.passenger} · ${a.pax} ركاب\n${a.from} ← ${a.to}\n$owe', trip: null));
        return;
      }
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

  /// بديل عند تعذّر الكاميرا: إعادة المحاولة، أو لصق رابط التحقق من تذكرة المسافر (نفس التحقق على الخادم).
  Widget _cameraProblem(String msg) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Icon(Icons.no_photography_rounded, size: 46, color: context.muted),
            const SizedBox(height: 12),
            Text(msg, textAlign: TextAlign.center, style: const TextStyle(height: 1.7)),
            const SizedBox(height: 14),
            FilledButton.icon(onPressed: _start, icon: const Icon(Icons.refresh_rounded), label: const Text('إعادة المحاولة')),
            const SizedBox(height: 22),
            TextField(controller: _manual, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'أو الصق رابط التحقق من التذكرة')),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: () => _onDetect(null, raw: _manual.text), child: const Text('تحقق وأكّد الصعود')),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return Scaffold(
      appBar: AppBar(title: const Text('مسح تذكرة'), actions: [
        IconButton(
          tooltip: 'الفلاش',
          icon: Icon(_torch ? Icons.flash_on_rounded : Icons.flash_off_rounded),
          onPressed: () async {
            try {
              await _ctl.toggleTorch();
              if (mounted) setState(() => _torch = !_torch);
            } catch (_) {/* الفلاش غير متاح أو الكاميرا متوقفة */}
          },
        ),
      ]),
      body: Stack(children: [
        if (_camError != null) _cameraProblem(_camError!) else MobileScanner(
          controller: _ctl,
          useAppLifecycleState: false, // دورة الحياة نديرها بأنفسنا (_start/_stop أعلاه)
          onDetect: (c) => _onDetect(c),
          errorBuilder: (ctx, err) => _cameraProblem(_explain(err)),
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
