import 'package:flutter/material.dart';
import '../theme.dart';

void toast(BuildContext c, String msg, {bool bad = false}) {
  ScaffoldMessenger.of(c)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(msg, style: const TextStyle(fontSize: 15, color: Colors.white)),
      backgroundColor: bad ? Brand.bad : Brand.navy,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ));
}

Future<bool> confirm(BuildContext c, String title, String body, String yes) async {
  final r = await showDialog<bool>(
    context: c,
    builder: (_) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('تراجع')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(110, 44)),
          onPressed: () => Navigator.pop(c, true),
          child: Text(yes),
        ),
      ],
    ),
  );
  return r == true;
}

class StatusPill extends StatelessWidget {
  final String status, label;
  const StatusPill(this.status, this.label, {super.key});
  @override
  Widget build(BuildContext context) {
    final c = Brand.statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: c.withOpacity(.14), borderRadius: BorderRadius.circular(20)),
      child: Text(label, style: TextStyle(color: context.dark && status == 'completed' ? context.muted : c, fontWeight: FontWeight.w700, fontSize: 13)),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title, hint;
  const EmptyState({super.key, required this.icon, required this.title, required this.hint});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 56, color: context.line),
            const SizedBox(height: 12),
            Text(title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: context.ink)),
            const SizedBox(height: 6),
            Text(hint, textAlign: TextAlign.center, style: TextStyle(color: context.muted, height: 1.5)),
          ]),
        ),
      );
}

/// بطاقة بعنوان صغير: أساس شاشات التفاصيل والأرباح.
class Section extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const Section(this.title, this.children, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: context.card, borderRadius: BorderRadius.circular(18), border: Border.all(color: context.line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: TextStyle(fontWeight: FontWeight.w800, color: context.muted)),
          const SizedBox(height: 10),
          ...children,
        ]),
      );
}

/// شريط معلومات ملوّن (انقطاع، رسائل معلّقة، حالة الموقع...).
class Notice extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  final Widget? action;
  const Notice(this.icon, this.text, this.color, {super.key, this.action});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: color.withOpacity(.12), borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w700, height: 1.4))),
          if (action != null) action!,
        ]),
      );
}
