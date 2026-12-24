import 'package:flutter/material.dart';
import '../api.dart' show ApiError;
import '../partner_models.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// مركز الإشعارات داخل التطبيق: عروض الرحلات وردودها وتعيين الكباتن والدفعات.
class NotificationsScreen extends StatefulWidget {
  final Session session;
  final VoidCallback? onChanged; // يُستدعى بعد «قراءة الكل» ليتحدّث عدّاد التبويب
  const NotificationsScreen({super.key, required this.session, this.onChanged});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  Notifs? _n;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final n = await widget.session.partner.notifications();
      if (mounted) setState(() {
        _n = n;
        _error = null;
      });
    } on ApiError catch (e) {
      if (e.unauthorized) {
        await widget.session.logout(remote: false);
        if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
        return;
      }
      if (mounted) setState(() => _error = e.network ? 'لا يوجد اتصال بالإنترنت.' : e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _readAll() async {
    try {
      await widget.session.partner.markRead();
      await _load();
      widget.onChanged?.call();
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message, bad: true);
    }
  }

  IconData _icon(String k) {
    if (k.contains('pay')) return Icons.payments_rounded;
    if (k.contains('assign')) return Icons.assignment_ind_rounded;
    if (k.contains('offer')) return Icons.local_offer_rounded;
    if (k.contains('doc')) return Icons.badge_rounded;
    if (k.contains('expired')) return Icons.timer_off_rounded;
    return Icons.notifications_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final n = _n;
    return Scaffold(
      appBar: AppBar(title: const Text('الإشعارات'), actions: [
        if (n != null && n.unread > 0) TextButton(onPressed: _readAll, child: const Text('قراءة الكل')),
      ]),
      body: _loading
          ? const SkeletonList()
          : (_error != null && n == null)
              ? ErrorRetry(message: _error!, onRetry: _load)
              : (n == null || n.items.isEmpty)
                  ? const EmptyState(icon: Icons.notifications_none_rounded, title: 'لا إشعارات', hint: 'ستظهر هنا عروض الرحلات والدفعات وتعيينات الكباتن.')
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(14),
                        itemCount: n.items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final x = n.items[i];
                          return Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(color: context.card, borderRadius: BorderRadius.circular(18), border: Border.all(color: x.read ? context.line : Brand.gold, width: x.read ? 1 : 1.6)),
                            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Icon(_icon(x.kind), color: context.accent),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(x.title, style: TextStyle(fontWeight: x.read ? FontWeight.w600 : FontWeight.w900)),
                                  if (x.body.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(x.body, style: TextStyle(color: context.muted, fontSize: 13.5))),
                                  Padding(padding: const EdgeInsets.only(top: 4), child: Text(x.at, textDirection: TextDirection.ltr, style: TextStyle(color: context.muted, fontSize: 12))),
                                ]),
                              ),
                            ]),
                          );
                        },
                      ),
                    ),
    );
  }
}
