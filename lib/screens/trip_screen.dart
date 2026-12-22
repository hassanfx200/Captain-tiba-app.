import 'dart:async';
import 'package:geolocator/geolocator.dart';
import 'package:flutter/material.dart';
import '../api.dart';
import '../config.dart';
import '../format.dart';
import '../location_service.dart';
import '../models.dart';
import '../offline_queue.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/trip_stepper.dart';
import 'scan_screen.dart';

class TripScreen extends StatefulWidget {
  final Session session;
  final int tripId;
  final Trip initial;
  const TripScreen({super.key, required this.session, required this.tripId, required this.initial});
  @override
  State<TripScreen> createState() => _TripScreenState();
}

class _TripScreenState extends State<TripScreen> {
  late Trip t = widget.initial;
  Session get s => widget.session;
  LocationService get _loc => s.loc;
  LocState _locState = LocState.off;
  bool _busy = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _loc.onState = (st) {
      if (mounted) setState(() => _locState = st);
    };
    _locState = _loc.state;
    s.queue.addListener(_onQueue);
    _syncLocation();
    _timer = Timer.periodic(AppConfig.pollEvery, (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    s.queue.removeListener(_onQueue);
    _loc.onState = null;
    // المشاركة تستمر فقط أثناء الرحلة: الخروج من الشاشة لا يوقفها إن كانت الرحلة جارية.
    if (t.status != 'in_progress') _loc.stop();
    super.dispose();
  }

  void _onQueue() {
    if (mounted) setState(() {});
  }

  Future<void> _refresh() async {
    if (s.queue.hasFor(t.id)) {
      // لا نستبدل الحالة المتفائلة بنسخة الخادم قبل وصول إجراءاتنا إليه
      await s.queue.flush(s.api);
      if (s.queue.hasFor(t.id)) return;
    }
    try {
      final n = await s.api.trip(widget.tripId);
      if (!mounted) return;
      setState(() => t = n);
      _syncLocation();
    } on ApiError catch (e) {
      if (e.unauthorized) {
        await s.logout(remote: false);
        if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
      }
    }
  }

  Future<void> _syncLocation() async {
    if (t.status == 'in_progress') {
      if (!await locationDisclosure(context)) return;
      _loc.start(t.id);
    } else {
      _loc.stop();
    }
  }

  /// ينفّذ الإجراء. عند انقطاع الإنترنت يُحفظ في الطابور ويظهر أثره فورًا (متفائلًا) ثم يُرسل لاحقًا.
  Future<void> _act({
    required Future<Trip> Function() online,
    required QueuedAction offline,
    required Map<String, dynamic> optimistic,
    required String done,
  }) async {
    setState(() => _busy = true);
    try {
      final n = await online();
      if (!mounted) return;
      setState(() => t = n);
      _syncLocation();
      toast(context, done);
    } on ApiError catch (e) {
      if (!mounted) return;
      if (e.network) {
        await s.queue.add(offline);
        setState(() => t = t.patched(optimistic));
        _syncLocation();
        toast(context, 'لا يوجد اتصال. حُفظ الإجراء وسيُرسل تلقائيًا عند عودة الإنترنت.');
      } else if (e.unauthorized) {
        await s.logout(remote: false);
        if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
      } else {
        toast(context, e.message, bad: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _ack() => _act(
        online: () => s.api.ack(t.id),
        offline: QueuedAction('ack', t.id),
        optimistic: {'acked': true},
        done: 'سُجّل قبولك للرحلة.',
      );

  Future<void> _notify(String kind) => _act(
        online: () => s.api.notify(t.id, kind),
        offline: QueuedAction(kind, t.id),
        optimistic: {kind: true},
        done: kind == 'ontheway' ? 'أُبلغ المسافر أنك في الطريق.' : 'أُبلغ المسافر بوصولك.',
      );

  Future<void> _start() async {
    if (!await confirm(context, 'بدء الرحلة', 'سيرى المسافر موقعك أثناء الطريق. هل وصلت لنقطة الانطلاق وبدأت؟', 'ابدأ')) return;
    await _act(
      online: () => s.api.start(t.id),
      offline: QueuedAction('start', t.id),
      optimistic: {'status': 'in_progress', 'status_label': 'قيد التنفيذ', 'can_start': false, 'can_complete': true, 'can_cash': t.collect != null},
      done: 'بدأت الرحلة. الموقع يُشارك الآن.',
    );
  }

  Future<void> _complete() async {
    final extra = t.collect != null && t.cash == null ? '\nلم تسجّل التحصيل النقدي (${money(t.collect!)}) بعد. يمكنك تسجيله بعد الإنهاء.' : '';
    if (!await confirm(context, 'إنهاء الرحلة', 'هل وصل المسافر إلى وجهته؟$extra', 'أنهِ الرحلة')) return;
    await _act(
      online: () => s.api.complete(t.id),
      offline: QueuedAction('complete', t.id),
      optimistic: {'status': 'completed', 'status_label': 'منتهية', 'can_complete': false, 'can_start': false},
      done: 'أُنهيت الرحلة. شكرًا لك.',
    );
  }

  Future<void> _cash() async {
    final c = TextEditingController(text: (t.cash?.amount ?? t.collect?.amount)?.toStringAsFixed(0) ?? '');
    final cur = t.collect?.currency ?? '';
    final v = await showDialog<double>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('تسجيل المبلغ المحصَّل'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          if (t.collect != null) Text('المطلوب: ${money(t.collect!)}', style: TextStyle(color: context.muted)),
          const SizedBox(height: 10),
          TextField(
            controller: c,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(labelText: 'ما استلمته نقدًا', suffixText: cur == 'IQD' ? 'د.ع' : cur),
          ),
          const SizedBox(height: 8),
          Text('تعتمده الإدارة عند تسليمك المبلغ لها.', style: TextStyle(color: context.muted, fontSize: 12)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('تراجع')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(100, 44)),
            onPressed: () {
              final n = double.tryParse(c.text.trim().replaceAll(',', '').replaceAll('٫', '.'));
              if (n == null || n <= 0) return;
              Navigator.pop(context, n);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (v == null) return;
    await _act(
      online: () => s.api.cash(t.id, v),
      offline: QueuedAction('cash', t.id, amount: v),
      optimistic: {'cash': {'amount': v, 'settled': false}},
      done: 'سُجّل المبلغ المحصَّل.',
    );
  }

  /// استغاثة للإدارة. تحتاج اتصالًا بالإنترنت، ولا تُؤجَّل في الطابور لأن تأخيرها يُفقدها معناها.
  Future<void> _sos() async {
    if (!await confirm(context, 'استغاثة', 'سيُرسَل تنبيه عاجل إلى الإدارة مع موقعك الحالي. إن كنت في خطر فاتصل بالطوارئ أولًا.', 'أرسل الاستغاثة')) return;
    double? lat, lng;
    try {
      final p = await Geolocator.getCurrentPosition(timeLimit: const Duration(seconds: 6));
      lat = p.latitude;
      lng = p.longitude;
    } catch (_) {}
    try {
      final repeat = await s.api.sos(t.id, lat: lat, lng: lng);
      if (mounted) toast(context, repeat ? 'استغاثتك السابقة ما زالت مفتوحة لدى الإدارة.' : 'وصلت استغاثتك إلى الإدارة.');
    } on ApiError catch (e) {
      if (mounted) toast(context, e.network ? 'لا اتصال بالإنترنت. اتصل بالإدارة أو بالطوارئ مباشرة.' : e.message, bad: true);
    }
  }

  /// صعود يدوي حين يتعذّر المسح. يحتاج اتصالًا ولا يُؤجَّل في الطابور، ويسجّله الخادم «يدويًا».
  Future<void> _boardManual() async {
    if (!await confirm(context, 'تأكيد الصعود يدويًا', 'هل صعد ${t.passenger} فعلًا؟ يُسجَّل التأكيد اليدوي في سجل الرحلة.', 'نعم، صعد')) return;
    setState(() => _busy = true);
    try {
      final r = await s.api.boardManual(t.id);
      if (!mounted) return;
      setState(() => t = r.trip);
      toast(context, r.already ? 'كان مسجَّلًا صاعدًا من قبل.' : 'سُجّل صعود المسافر.');
    } on ApiError catch (e) {
      if (mounted) toast(context, e.network ? 'لا يوجد اتصال. أعد المحاولة عند عودة الإنترنت.' : e.message, bad: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _scan() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ScanScreen(session: s)));
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final pending = s.queue.forTrip(t.id);
    return Scaffold(
      appBar: AppBar(
        title: Text(t.ref.isEmpty ? 'تفاصيل الرحلة' : t.ref, textDirection: TextDirection.ltr),
        actions: [
          if (t.status == 'assigned' || t.status == 'in_progress') IconButton(tooltip: 'استغاثة', icon: const Icon(Icons.sos_rounded, color: Brand.bad, size: 30), onPressed: _sos),
        ],
      ),
      bottomNavigationBar: _bar(),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(padding: const EdgeInsets.all(14), children: [
          if (pending.isNotEmpty) ...[
            Notice(Icons.cloud_upload_rounded, 'بانتظار الإرسال: ${pending.map((e) => e.label).join('، ')}', Brand.warn),
            const SizedBox(height: 12),
          ],
          _header(),
          const SizedBox(height: 12),
          TripStepper(t),
          const SizedBox(height: 12),
          if (t.status == 'assigned') ...[_ackRow(), const SizedBox(height: 12)],
          _route(),
          const SizedBox(height: 12),
          _passenger(),
          if (t.collect != null || t.cash != null) ...[const SizedBox(height: 12), _collect()],
          if (t.notes.trim().isNotEmpty) ...[const SizedBox(height: 12), Section('ملاحظات', [Text(t.notes, style: const TextStyle(height: 1.6))])],
          if (t.status == 'in_progress') ...[const SizedBox(height: 12), _locBanner()],
          const SizedBox(height: 90),
        ]),
      ),
    );
  }

  Widget _header() => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(gradient: Brand.heroGradient, borderRadius: BorderRadius.circular(22)),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('موعد الانطلاق', style: TextStyle(color: Color(0xAAFFFFFF))),
              const SizedBox(height: 4),
              Text(whenLabel(t.pickupAt), style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
              if (t.vehicle.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(t.vehicle, style: const TextStyle(color: Brand.gold, fontWeight: FontWeight.w600)),
              ],
            ]),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
            child: Text(t.statusLabel, style: TextStyle(color: Brand.statusColor(t.status), fontWeight: FontWeight.w800)),
          ),
        ]),
      );

  /// قبول الرحلة، ثم «في الطريق» و«وصلت» (رسالة للمسافر).
  Widget _ackRow() {
    if (!t.acked) {
      return FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: Brand.gold, foregroundColor: Brand.navyDeep),
        onPressed: _busy ? null : _ack,
        icon: const Icon(Icons.thumb_up_alt_rounded),
        label: const Text('قبلت الرحلة'),
      );
    }
    return Section('إبلاغ المسافر', [
      Row(children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _busy || t.ontheway ? null : () => _notify('ontheway'),
            icon: Icon(t.ontheway ? Icons.check_rounded : Icons.directions_car_rounded),
            label: Text(t.ontheway ? 'أُبلغ: في الطريق' : 'في الطريق'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _busy || t.arrived ? null : () => _notify('arrived'),
            icon: Icon(t.arrived ? Icons.check_rounded : Icons.pin_drop_rounded),
            label: Text(t.arrived ? 'أُبلغ: وصلت' : 'وصلت'),
          ),
        ),
      ]),
      const SizedBox(height: 6),
      Text('تصل الرسالة للمسافر عبر واتساب إن فعّلته الإدارة. يُسمح بها قبل الموعد بثلاث ساعات.', style: TextStyle(color: context.muted, fontSize: 12)),
    ]);
  }

  Widget _route() {
    Widget leg(IconData i, Color c, String title, String addr, String mapQuery) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(i, color: c),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              if (addr.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(addr, style: TextStyle(color: context.muted, height: 1.4))),
            ]),
          ),
          IconButton.filledTonal(tooltip: 'فتح في الخرائط', icon: const Icon(Icons.navigation_rounded), onPressed: () => openMaps(mapQuery)),
        ]);
    return Section('المسار', [
      leg(Icons.trip_origin_rounded, Brand.ok, t.fromLine, t.fromAddress, [t.fromAddress, t.fromArea, t.from].where((e) => e.isNotEmpty).join('، ')),
      Divider(height: 24, color: context.line),
      leg(Icons.place_rounded, Brand.bad, t.toLine, t.toAddress, [t.toAddress, t.toArea, t.to].where((e) => e.isNotEmpty).join('، ')),
    ]);
  }

  Widget _passenger() => Section('المسافر', [
        Row(children: [
          Expanded(child: Text(t.passenger, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
          if (t.boarded) const Chip(avatar: Icon(Icons.check_circle_rounded, color: Brand.ok), label: Text('صعد')),
        ]),
        const SizedBox(height: 4),
        Text('${t.pax} ركاب · ${t.bags} حقائب${t.shared ? ' · مقعد مشترك' : ''}', style: TextStyle(color: context.muted)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.call_rounded), label: const Text('اتصال'), onPressed: () => callPhone(t.phone))),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.chat_rounded),
              label: const Text('واتساب'),
              onPressed: () => whatsapp(t.phone, 'السلام عليكم، أنا كابتن رحلتك ${t.ref}.'),
            ),
          ),
        ]),
        if (!t.boarded && (t.status == 'assigned' || t.status == 'in_progress')) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(icon: const Icon(Icons.qr_code_scanner_rounded), label: const Text('مسح تذكرة المسافر'), onPressed: _scan),
          const SizedBox(height: 8),
          TextButton.icon(icon: const Icon(Icons.how_to_reg_rounded), label: const Text('تأكيد الصعود يدويًا (إن تعذّر المسح)'), onPressed: _busy ? null : _boardManual),
        ],
        if (t.status == 'assigned' || t.status == 'in_progress') ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: Colors.red.shade700, side: BorderSide(color: Colors.red.shade700)),
            icon: const Icon(Icons.sos_rounded),
            label: const Text('استغاثة'),
            onPressed: _sos,
          ),
        ],
      ]);

  Widget _collect() {
    final owed = t.collect;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: context.warnBox, borderRadius: BorderRadius.circular(18), border: Border.all(color: Brand.gold)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.payments_rounded, color: Brand.warn, size: 30),
          const SizedBox(width: 12),
          const Expanded(child: Text('حصّل من المسافر نقدًا', style: TextStyle(fontWeight: FontWeight.w700))),
          if (owed != null) Text(money(owed), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Brand.warn)),
        ]),
        if (t.cash != null) ...[
          const SizedBox(height: 8),
          Text('سجّلت: ${owed == null ? t.cash!.amount.toStringAsFixed(0) : money(Collect(t.cash!.amount, owed.currency))}${t.cash!.settled ? ' · اعتمدتها الإدارة ✔' : ' · بانتظار تسليمها للإدارة'}',
              style: TextStyle(color: context.ink, fontWeight: FontWeight.w600)),
        ],
        if (t.canCash) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(icon: const Icon(Icons.edit_note_rounded), label: Text(t.cash == null ? 'سجّل المبلغ المحصَّل' : 'عدّل المبلغ'), onPressed: _busy ? null : _cash),
        ],
      ]),
    );
  }

  Widget _locBanner() {
    final (txt, col) = switch (_locState) {
      LocState.sharing => ('موقعك يُشارك مع المسافر الآن.', Brand.ok),
      LocState.starting => ('جارٍ تشغيل مشاركة الموقع…', Brand.warn),
      LocState.denied => ('صلاحية الموقع مرفوضة. فعّلها من إعدادات التطبيق ليرى المسافر وصولك.', Brand.bad),
      LocState.serviceOff => ('خدمة الموقع (GPS) مطفأة في الهاتف. شغّلها لمشاركة الموقع.', Brand.bad),
      LocState.off => ('مشاركة الموقع متوقفة.', Brand.muted),
    };
    return Notice(Icons.my_location_rounded, txt, col,
        action: (_locState == LocState.denied || _locState == LocState.serviceOff) ? TextButton(onPressed: () => _loc.start(t.id), child: const Text('إعادة')) : null);
  }

  Widget? _bar() {
    if (!t.canStart && !t.canComplete && t.status != 'assigned') return null;
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        decoration: BoxDecoration(color: context.card, border: Border(top: BorderSide(color: context.line))),
        child: t.canComplete
            ? FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Brand.ok, foregroundColor: Colors.white),
                onPressed: _busy ? null : _complete,
                icon: const Icon(Icons.flag_rounded),
                label: const Text('إنهاء الرحلة'),
              )
            : t.canStart
                ? FilledButton.icon(onPressed: _busy ? null : _start, icon: const Icon(Icons.play_arrow_rounded), label: const Text('بدء الرحلة'))
                : Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text('يمكنك بدء الرحلة قبل موعدها بثلاث ساعات.', textAlign: TextAlign.center, style: TextStyle(color: context.muted)),
                  ),
      ),
    );
  }
}
