import 'package:flutter/material.dart';
import '../api.dart' show ApiError;
import '../format.dart';
import '../partner_models.dart';
import '../provider/provider_fleet_tab.dart';
import '../provider/provider_state.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// الشبكة: للمزوّد = أصحاب المركبات (إنشاء، إيقاف، كلمة مرور) وأسطول الشركة؛
/// لصاحب المركبة = مركباته وكباتنه. كل إجراء يمرّ بالخادم وتُراجَع نتيجته قبل الإظهار.
class NetworkTab extends StatefulWidget {
  final Session session;
  final ProviderState? providerState;
  const NetworkTab({super.key, required this.session, this.providerState});
  @override
  State<NetworkTab> createState() => _NetworkTabState();
}

class _NetworkTabState extends State<NetworkTab> {
  List<OwnerRow> _owners = const [];
  List<OwnerVehicle> _vehicles = const [];
  List<CaptainRow> _captains = const [];
  bool _loading = true;
  String? _error;
  Session get s => widget.session;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      if (s.isProvider) {
        _owners = await s.partner.owners();
      } else {
        final r = await Future.wait([s.partner.vehicles(), s.partner.captains()]);
        _vehicles = r[0] as List<OwnerVehicle>;
        _captains = r[1] as List<CaptainRow>;
      }
      if (mounted) setState(() => _error = null);
    } on ApiError catch (e) {
      if (e.unauthorized) {
        await s.logout(remote: false);
        return;
      }
      if (mounted) setState(() => _error = e.network ? 'لا يوجد اتصال بالإنترنت.' : e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _run(Future<void> Function() f, String done) async {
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
    }
  }

  // ---- نموذج حساب (صاحب مركبة أو كابتن)
  Future<void> _newAccount(String what, Future<void> Function(String, String, String) create) async {
    final r = await showModalBottomSheet<List<String>>(context: context, isScrollControlled: true, builder: (_) => _AccountSheet(title: 'إضافة $what'));
    if (r == null) return;
    await _run(() => create(r[0], r[1], r[2]), 'أُضيف $what. سلّمه رقم هاتفه وكلمة المرور ليدخل بهما.');
  }

  Future<void> _resetPass(String name, Future<void> Function(String) f) async {
    final p = await askText(context, 'كلمة مرور جديدة لـ $name', 'كلمة المرور (6 أحرف فأكثر)', obscure: true, minLen: 6, yes: 'تغيير');
    if (p == null) return;
    await _run(() => f(p), 'تغيّرت كلمة المرور. أبلغ بها صاحبها بشكل مباشر.');
  }

  Future<void> _toggle(String name, bool on, Future<void> Function() f) async {
    if (!on && !await confirm(context, 'إيقاف $name', 'لن يستطيع الدخول ولن يستلم رحلات جديدة. حسابه المالي يبقى كما هو.', 'إيقاف')) return;
    await _run(f, on ? 'فُعّل $name.' : 'أُوقف $name.');
  }

  Future<void> _vehicleForm([OwnerVehicle? v]) async {
    final r = await showModalBottomSheet<Map<String, String>>(context: context, isScrollControlled: true, builder: (_) => _VehicleSheet(v: v));
    if (r == null) return;
    final seats = int.tryParse(r['seats']!) ?? 4;
    await _run(
      () => v == null
          ? s.partner.vehicleAdd(plate: r['plate']!, model: r['model']!, color: r['color']!, vehicleClass: r['class']!, seats: seats, license: r['license']!, insurance: r['insurance']!, inspection: r['inspection']!)
          : s.partner.vehicleUpdate(v.id, plate: r['plate']!, model: r['model']!, color: r['color']!, vehicleClass: r['class']!, seats: seats, license: r['license']!, insurance: r['insurance']!, inspection: r['inspection']!),
      v == null ? 'أُضيفت المركبة.' : 'حُفظت المركبة.',
    );
  }

  /// أيام حتى انتهاء وثيقة؛ null إن لم يُدخل التاريخ.
  int? _days(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return null;
    final t = DateTime.now();
    return DateTime(d.year, d.month, d.day).difference(DateTime(t.year, t.month, t.day)).inDays;
  }

  Widget _expiry(String label, String iso) {
    final n = _days(iso);
    if (n == null) return const SizedBox.shrink();
    final col = n < 0 ? Brand.bad : (n <= 30 ? Brand.warn : context.muted);
    final txt = n < 0 ? 'منتهية منذ ${-n} يومًا' : (n == 0 ? 'تنتهي اليوم' : (n <= 30 ? 'تنتهي بعد $n يومًا' : iso));
    return Padding(padding: const EdgeInsets.only(top: 2), child: Text('$label: $txt', style: TextStyle(color: col, fontSize: 12.5, fontWeight: n <= 30 ? FontWeight.w800 : FontWeight.w500)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الشبكة')),
      floatingActionButton: _loading
          ? null
          : (s.isProvider
              ? FloatingActionButton.extended(onPressed: () => _newAccount('صاحب مركبة', s.partner.ownerCreate), icon: const Icon(Icons.person_add_alt_1_rounded), label: const Text('صاحب مركبة'))
              : null),
      body: _body(),
    );
  }

  Widget _body() {
    if (_loading) return const SkeletonList();
    if (_error != null) return ErrorRetry(message: _error!, onRetry: _load);
    return RefreshIndicator(onRefresh: () => _load(silent: true), child: s.isProvider ? _provider() : _owner());
  }

  Widget _provider() => ListView(padding: const EdgeInsets.fromLTRB(14, 14, 14, 100), children: [
        Section('أصحاب المركبات (${_owners.length})', [
          if (_owners.isEmpty) Text('لم تضف أحدًا بعد. أضف صاحب مركبة ثم اعرض عليه رحلة بسعر خاص من تفاصيل الرحلة.', style: TextStyle(color: context.muted)),
          for (final o in _owners) _ownerRow(o),
        ]),
        const SizedBox(height: 12),
        if (widget.providerState != null)
          OutlinedButton.icon(
            icon: const Icon(Icons.directions_bus_rounded),
            label: const Text('أسطول الشركة وسائقوها'),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => Scaffold(appBar: AppBar(title: const Text('أسطول الشركة')), body: ListenableBuilder(listenable: widget.providerState!, builder: (_, __) => ProviderFleetTab(st: widget.providerState!))),
            )),
          ),
      ]);

  Widget _ownerRow(OwnerRow o) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${o.name}${o.active ? '' : ' (موقوف)'}', style: const TextStyle(fontWeight: FontWeight.w800)),
              Text(o.phone, textDirection: TextDirection.ltr, style: TextStyle(color: context.muted, fontSize: 13)),
              Text('${o.vehicles} مركبات · ${o.drivers} كباتن', style: TextStyle(color: context.muted, fontSize: 12.5)),
            ]),
          ),
          if (o.phone.isNotEmpty) IconButton(tooltip: 'اتصال', onPressed: () => callPhone(o.phone), icon: const Icon(Icons.call_rounded)),
          PopupMenuButton<String>(
            onSelected: (v) => v == 'pass' ? _resetPass(o.name, (p) => s.partner.ownerPassword(o.id, p)) : _toggle(o.name, !o.active, () => s.partner.ownerActive(o.id, !o.active)),
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'pass', child: Text('تغيير كلمة المرور')),
              PopupMenuItem(value: 'active', child: Text(o.active ? 'إيقاف الحساب' : 'تفعيل الحساب')),
            ],
          ),
        ]),
      );

  Widget _owner() => ListView(padding: const EdgeInsets.fromLTRB(14, 14, 14, 30), children: [
        Section('مركباتي (${_vehicles.length})', [
          if (_vehicles.isEmpty) Text('أضف مركبتك لتتمكن من تعيينها على الرحلات.', style: TextStyle(color: context.muted)),
          for (final v in _vehicles)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                Expanded(
                  child: InkWell(
                    onTap: () => _vehicleForm(v),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${v.label.isEmpty ? 'مركبة' : v.label}${v.active ? '' : ' (موقوفة)'}', style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text('${v.seats} مقاعد${v.color.isEmpty ? '' : ' · ${v.color}'}', style: TextStyle(color: context.muted, fontSize: 13)),
                      _expiry('الاستمارة', v.licenseExpiry),
                      _expiry('التأمين', v.insuranceExpiry),
                      _expiry('الفحص', v.inspectionExpiry),
                    ]),
                  ),
                ),
                Switch(value: v.active, onChanged: (on) => _toggle(v.label.isEmpty ? 'المركبة' : v.label, on, () => s.partner.vehicleActive(v.id, on))),
              ]),
            ),
          const SizedBox(height: 6),
          FilledButton.icon(onPressed: _vehicleForm, icon: const Icon(Icons.add_rounded), label: const Text('إضافة مركبة')),
        ]),
        const SizedBox(height: 12),
        Section('كباتني (${_captains.length})', [
          if (_captains.length <= 1) Text('أنت مسجّل كابتن بنفسك. أضف كباتن آخرين لتوزّع عليهم الرحلات وتحدد أجرهم.', style: TextStyle(color: context.muted)),
          for (final c in _captains)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${c.name}${c.self ? ' (أنا)' : ''}${c.active ? '' : ' (موقوف)'}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    Text(c.phone, textDirection: TextDirection.ltr, style: TextStyle(color: context.muted, fontSize: 13)),
                  ]),
                ),
                if (!c.self) ...[
                  if (c.phone.isNotEmpty) IconButton(tooltip: 'اتصال', onPressed: () => callPhone(c.phone), icon: const Icon(Icons.call_rounded)),
                  PopupMenuButton<String>(
                    onSelected: (v) => v == 'pass' ? _resetPass(c.name, (p) => s.partner.captainPassword(c.id, p)) : _toggle(c.name, !c.active, () => s.partner.captainActive(c.id, !c.active)),
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: 'pass', child: Text('تغيير كلمة المرور')),
                      PopupMenuItem(value: 'active', child: Text(c.active ? 'إيقاف الحساب' : 'تفعيل الحساب')),
                    ],
                  ),
                ],
              ]),
            ),
          const SizedBox(height: 6),
          FilledButton.icon(onPressed: () => _newAccount('كابتن', s.partner.captainCreate), icon: const Icon(Icons.person_add_alt_1_rounded), label: const Text('إضافة كابتن')),
        ]),
      ]);
}

class _AccountSheet extends StatefulWidget {
  final String title;
  const _AccountSheet({required this.title});
  @override
  State<_AccountSheet> createState() => _AccountSheetState();
}

class _AccountSheetState extends State<_AccountSheet> {
  final _name = TextEditingController(), _phone = TextEditingController(), _pass = TextEditingController();
  String? _err;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _pass.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 18, 18, 18 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(height: 14),
          TextField(controller: _name, decoration: const InputDecoration(labelText: 'الاسم')),
          const SizedBox(height: 12),
          TextField(controller: _phone, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'رقم الهاتف (للدخول)')),
          const SizedBox(height: 12),
          TextField(controller: _pass, textDirection: TextDirection.ltr, decoration: InputDecoration(labelText: 'كلمة المرور (6 أحرف فأكثر)', errorText: _err)),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () {
              if (_name.text.trim().length < 2 || _phone.text.trim().length < 8 || _pass.text.length < 6) {
                setState(() => _err = 'أكمل الاسم والهاتف وكلمة مرور من 6 أحرف.');
                return;
              }
              Navigator.pop(context, [_name.text.trim(), _phone.text.trim(), _pass.text]);
            },
            child: const Text('إضافة'),
          ),
        ]),
      ),
    );
  }
}

class _VehicleSheet extends StatefulWidget {
  final OwnerVehicle? v;
  const _VehicleSheet({this.v});
  @override
  State<_VehicleSheet> createState() => _VehicleSheetState();
}

class _VehicleSheetState extends State<_VehicleSheet> {
  late final _plate = TextEditingController(text: widget.v?.plate ?? '');
  late final _model = TextEditingController(text: widget.v?.model ?? '');
  late final _color = TextEditingController(text: widget.v?.color ?? '');
  late final _class = TextEditingController(text: widget.v?.vehicleClass ?? '');
  late final _seats = TextEditingController(text: '${widget.v?.seats ?? 4}');
  late final _lic = TextEditingController(text: widget.v?.licenseExpiry ?? '');
  late final _ins = TextEditingController(text: widget.v?.insuranceExpiry ?? '');
  late final _chk = TextEditingController(text: widget.v?.inspectionExpiry ?? '');
  String? _err;

  Future<void> _date(TextEditingController c) async {
    final d = await showDatePicker(context: context, initialDate: DateTime.tryParse(c.text) ?? DateTime.now(), firstDate: DateTime(2020), lastDate: DateTime(2040), locale: const Locale('ar'));
    if (d != null) setState(() => c.text = dayKey(d));
  }

  Widget _dateField(String label, TextEditingController c) => TextField(
        controller: c,
        readOnly: true,
        textDirection: TextDirection.ltr,
        onTap: () => _date(c),
        decoration: InputDecoration(labelText: label, suffixIcon: c.text.isEmpty ? const Icon(Icons.event_rounded) : IconButton(icon: const Icon(Icons.clear_rounded), onPressed: () => setState(() => c.clear()))),
      );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 18, 18, 18 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.v == null ? 'إضافة مركبة' : 'تعديل المركبة', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(height: 14),
          TextField(controller: _plate, decoration: InputDecoration(labelText: 'رقم اللوحة', errorText: _err)),
          const SizedBox(height: 12),
          TextField(controller: _model, decoration: const InputDecoration(labelText: 'الموديل (مثال: كيا كارنفال 2022)')),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: TextField(controller: _color, decoration: const InputDecoration(labelText: 'اللون'))),
            const SizedBox(width: 10),
            Expanded(child: TextField(controller: _seats, keyboardType: TextInputType.number, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'المقاعد'))),
          ]),
          const SizedBox(height: 12),
          TextField(controller: _class, decoration: const InputDecoration(labelText: 'الفئة (اختياري)')),
          const SizedBox(height: 12),
          _dateField('انتهاء الاستمارة', _lic),
          const SizedBox(height: 12),
          _dateField('انتهاء التأمين', _ins),
          const SizedBox(height: 12),
          _dateField('انتهاء الفحص', _chk),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () {
              final n = int.tryParse(_seats.text.trim());
              if (_plate.text.trim().isEmpty || n == null || n < 1 || n > 60) {
                setState(() => _err = 'اكتب رقم اللوحة وعدد مقاعد صحيحًا.');
                return;
              }
              Navigator.pop(context, {'plate': _plate.text.trim(), 'model': _model.text.trim(), 'color': _color.text.trim(), 'class': _class.text.trim(), 'seats': '$n', 'license': _lic.text, 'insurance': _ins.text, 'inspection': _chk.text});
            },
            child: const Text('حفظ'),
          ),
        ]),
      ),
    );
  }
}
