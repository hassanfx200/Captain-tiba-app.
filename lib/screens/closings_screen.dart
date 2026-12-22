import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../api.dart' show ApiError;
import '../config.dart';
import '../format.dart';
import '../partner_models.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// الإغلاق الشهري: لقطات ثابتة لرصيدك مع كل طرف في نهاية كل شهر، يسجّلها المدير. للمراجعة والمشاركة.
class ClosingsScreen extends StatefulWidget {
  final Session session;
  const ClosingsScreen({super.key, required this.session});
  @override
  State<ClosingsScreen> createState() => _ClosingsScreenState();
}

class _ClosingsScreenState extends State<ClosingsScreen> {
  List<Closing>? _list;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await widget.session.partner.closings();
      if (mounted) setState(() {
        _list = l;
        _error = null;
      });
    } on ApiError catch (e) {
      if (e.unauthorized) {
        await widget.session.logout(remote: false);
        if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
        return;
      }
      if (mounted) setState(() => _error = e.network ? 'لا يوجد اتصال بالإنترنت.' : e.message);
    }
  }

  String _text(String month, List<Closing> rows) {
    final b = StringBuffer('${AppConfig.appName} — إغلاق شهر $month\n');
    for (final c in rows) {
      b.writeln('\n${c.party} [${c.currency}]\nافتتاحي: ${moneyAmt(c.opening, c.currency)} | له: ${moneyAmt(c.inn, c.currency)} | عليه: ${moneyAmt(c.out, c.currency)}\nختامي: ${moneyAmt(c.closing, c.currency)}');
    }
    return b.toString();
  }

  @override
  Widget build(BuildContext context) {
    final l = _list;
    final months = <String, List<Closing>>{};
    for (final c in l ?? const <Closing>[]) {
      months.putIfAbsent(c.month, () => []).add(c);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('الإغلاق الشهري')),
      body: l == null && _error == null
          ? const SkeletonList()
          : _error != null && l == null
              ? ErrorRetry(message: _error!, onRetry: _load)
              : months.isEmpty
                  ? const EmptyState(icon: Icons.event_available_rounded, title: 'لا إغلاقات بعد', hint: 'يُغلق المدير الأشهر المنتهية، فتظهر هنا لقطة ثابتة لرصيدك مع كل طرف.')
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(padding: const EdgeInsets.all(14), children: [
                        for (final e in months.entries) ...[
                          Section('شهر ${e.key}', [
                            for (final c in e.value)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 6),
                                child: Row(children: [
                                  Expanded(
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Text(c.party, style: const TextStyle(fontWeight: FontWeight.w800)),
                                      Text('افتتاحي ${moneyAmt(c.opening, c.currency)} · له ${moneyAmt(c.inn, c.currency)} · عليه ${moneyAmt(c.out, c.currency)}', style: TextStyle(color: context.muted, fontSize: 12)),
                                    ]),
                                  ),
                                  Text(moneyAmt(c.closing, c.currency), style: const TextStyle(fontWeight: FontWeight.w900)),
                                ]),
                              ),
                            Row(children: [
                              TextButton.icon(
                                icon: const Icon(Icons.copy_rounded),
                                label: const Text('نسخ'),
                                onPressed: () async {
                                  await Clipboard.setData(ClipboardData(text: _text(e.key, e.value)));
                                  if (context.mounted) toast(context, 'نُسخ الإغلاق.');
                                },
                              ),
                              TextButton.icon(
                                icon: const Icon(Icons.share_rounded),
                                label: const Text('واتساب'),
                                onPressed: () => launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(_text(e.key, e.value))}'), mode: LaunchMode.externalApplication),
                              ),
                            ]),
                          ]),
                          const SizedBox(height: 12),
                        ],
                        const SizedBox(height: 30),
                      ]),
                    ),
    );
  }
}
