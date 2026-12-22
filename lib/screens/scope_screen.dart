import 'package:flutter/material.dart';
import '../api.dart';
import '../partner_models.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// نطاق عمل الكباتن: بين المحافظات، أو «درب المطار»، أو الاثنان. الخادم يرفض ما لا يصح (كابتن بلا حساب مطار، أو عنده رحلات جارية).
class ScopeScreen extends StatefulWidget {
  final Session session;
  const ScopeScreen({super.key, required this.session});
  @override
  State<ScopeScreen> createState() => _ScopeScreenState();
}

class _ScopeScreenState extends State<ScopeScreen> {
  List<ScopeDriver>? _list;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await widget.session.partner.scopeDrivers();
      if (mounted) setState(() {
        _list = l;
        _error = null;
      });
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _pick(ScopeDriver d) async {
    final v = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(padding: const EdgeInsets.all(16), child: Text('نطاق عمل ${d.name}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
          for (final e in const {'intercity': 'بين المحافظات فقط', 'airport': 'درب المطار فقط', 'both': 'الاثنان'}.entries)
            ListTile(
              leading: Icon(d.scope == e.key ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: Brand.gold),
              title: Text(e.value),
              subtitle: e.key != 'intercity' && !d.airportReady ? const Text('يحتاج تفعيلًا من الإدارة لخدمة «درب المطار»') : null,
              onTap: () => Navigator.pop(c, e.key),
            ),
        ]),
      ),
    );
    if (v == null || v == d.scope || !mounted) return;
    try {
      await widget.session.partner.setScope(d.id, v);
      if (mounted) toast(context, 'تم تحديث نطاق العمل.');
      _load();
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message, bad: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = _list;
    return Scaffold(
      appBar: AppBar(title: const Text('نطاق عمل الكباتن')),
      body: _error != null
          ? ErrorRetry(message: _error!, onRetry: _load)
          : l == null
              ? const Center(child: CircularProgressIndicator())
              : l.isEmpty
                  ? const EmptyState(icon: Icons.groups_rounded, title: 'لا كباتن بعد', hint: 'أضف كباتنك أولًا ثم حدد ما يعملون عليه.')
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(padding: const EdgeInsets.all(14), children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Text('اختر لكل كابتن: الرحلات بين المحافظات، أو «درب المطار»، أو الاثنين. الكابتن يعمل بحساب واحد وتطبيق واحد.', style: TextStyle(color: context.muted, height: 1.6)),
                        ),
                        for (final d in l)
                          Card(
                            child: ListTile(
                              leading: Icon(d.airportReady ? Icons.local_taxi_rounded : Icons.person_rounded, color: Brand.gold),
                              title: Text(d.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                              subtitle: Text('${d.scopeLabel}${d.scopeSet ? '' : ' (تلقائي)'}${d.owner == null ? '' : ' · ${d.owner}'}${d.active ? '' : ' · موقوف'}'),
                              trailing: const Icon(Icons.chevron_left_rounded),
                              onTap: () => _pick(d),
                            ),
                          ),
                      ]),
                    ),
    );
  }
}
