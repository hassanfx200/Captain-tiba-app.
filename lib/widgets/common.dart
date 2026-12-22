import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../partner_models.dart' show SeriesPoint;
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


/// علامة «دَرْب»: طريق ذهبي منحنٍ بخط وسطي متقطع على مربع كحلي. مرسومة بالشيفرة فلا تحتاج ملف صورة.
class DarbMark extends StatelessWidget {
  final double size;
  const DarbMark({super.key, this.size = 72});
  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size, child: CustomPaint(painter: _MarkPainter()));
}

class _MarkPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final r = RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(s.width * .26));
    c.drawRRect(r, Paint()..shader = Brand.heroGradient.createShader(Offset.zero & s));
    final road = Path()
      ..moveTo(s.width * .24, s.height * .84)
      ..cubicTo(s.width * .24, s.height * .52, s.width * .76, s.height * .62, s.width * .76, s.height * .22);
    c.drawPath(
      road,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = s.width * .17
        ..shader = Brand.ctaGradient.createShader(Offset.zero & s),
    );
    final dash = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = s.width * .03
      ..color = Brand.navyDeep;
    for (final m in road.computeMetrics()) {
      var d = m.length * .12;
      while (d < m.length * .9) {
        final a = m.getTangentForOffset(d);
        final b = m.getTangentForOffset(math.min(d + m.length * .05, m.length));
        if (a != null && b != null) c.drawLine(a.position, b.position, dash);
        d += m.length * .12;
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// مستطيل رمادي نابض أثناء التحميل (بديل الدائرة الدوّارة).
class Skeleton extends StatefulWidget {
  final double height;
  final double? width;
  const Skeleton({super.key, this.height = 16, this.width});
  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, __) => Container(
          height: widget.height,
          width: widget.width,
          decoration: BoxDecoration(
            color: Color.lerp(context.line, context.line.withOpacity(.35), _c.value),
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
}

class SkeletonList extends StatelessWidget {
  final int count;
  const SkeletonList({super.key, this.count = 4});
  @override
  Widget build(BuildContext context) => ListView.separated(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(14),
        itemCount: count,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, __) => Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: context.card, borderRadius: BorderRadius.circular(22), border: Border.all(color: context.line)),
          child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Skeleton(height: 18, width: 160),
            SizedBox(height: 12),
            Skeleton(height: 14),
            SizedBox(height: 8),
            Skeleton(height: 14, width: 220),
          ]),
        ),
      );
}

/// حالة الخطأ: سبب واضح وزر إعادة المحاولة.
class ErrorRetry extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const ErrorRetry({super.key, required this.message, required this.onRetry});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.cloud_off_rounded, size: 52, color: context.muted),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(height: 1.5)),
            const SizedBox(height: 16),
            FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(170, 52)), onPressed: onRetry, child: const Text('إعادة المحاولة')),
          ]),
        ),
      );
}

/// بلاط رقم + عنوان (الأرباح، الرصيد...). اللون يميّز الاتجاه: أخضر له، أحمر عليه.
class StatTile extends StatelessWidget {
  final String label, value;
  final Color? color;
  final IconData? icon;
  const StatTile(this.label, this.value, {super.key, this.color, this.icon});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: context.card, borderRadius: BorderRadius.circular(20), border: Border.all(color: context.line), boxShadow: context.shadow),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (icon != null) ...[Icon(icon, size: 18, color: context.muted), const SizedBox(width: 6)],
            Expanded(child: Text(label, style: TextStyle(color: context.muted, fontWeight: FontWeight.w700, fontSize: 13))),
          ]),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: color ?? context.ink)),
          ),
        ]),
      );
}

/// أعمدة بسيطة لسلسلة يومية (أرباح آخر 14 يومًا). بلا مكتبة رسوم: عدد قليل من المستطيلات.
class Bars extends StatelessWidget {
  final List<SeriesPoint> points;
  final Color color;
  const Bars(this.points, {super.key, this.color = Brand.gold});
  @override
  Widget build(BuildContext context) {
    final maxV = points.fold<double>(0, (a, p) => math.max(a, p.value.abs()));
    return SizedBox(
      height: 96,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (final p in points)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Tooltip(
                message: '${p.date}: ${p.value.toStringAsFixed(0)}',
                child: Container(
                  height: maxV == 0 ? 3 : math.max(3.0, 92 * (p.value.abs() / maxV)),
                  decoration: BoxDecoration(color: p.value == 0 ? context.line : (p.value < 0 ? Brand.bad : color), borderRadius: BorderRadius.circular(4)),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

/// حوار نص بسيط يعيد ما كُتب أو null عند التراجع.
Future<String?> askText(BuildContext c, String title, String label, {String hint = '', bool obscure = false, int maxLength = 200, String yes = 'حفظ', int minLen = 0}) async {
  final ctl = TextEditingController();
  final r = await showDialog<String>(
    context: c,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(controller: ctl, autofocus: true, obscureText: obscure, maxLength: maxLength, decoration: InputDecoration(labelText: label, hintText: hint)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('تراجع')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(110, 44)),
          onPressed: () {
            if (ctl.text.trim().length < minLen) return;
            Navigator.pop(ctx, ctl.text.trim());
          },
          child: Text(yes),
        ),
      ],
    ),
  );
  return r;
}


/// إفصاح بارز قبل أول استخدام للموقع في الخلفية (متطلب Google Play): لماذا وكيف ومتى.
Future<bool> locationDisclosure(BuildContext c) async {
  final p = await SharedPreferences.getInstance();
  if (p.getBool('loc_disclosed') == true) return true;
  if (!c.mounted) return false;
  final ok = await showDialog<bool>(
    context: c,
    barrierDismissible: false,
    builder: (_) => AlertDialog(
      icon: const Icon(Icons.location_on_rounded, size: 36),
      title: const Text('مشاركة موقعك أثناء الرحلة'),
      content: const Text(
        'يجمع التطبيق موقع جهازك أثناء رحلة قيد التنفيذ فقط، حتى عند إغلاق الشاشة أو تصغير التطبيق، '
        'ليرى المسافرون والشركة مكان المركبة ويصلهم الإشعار عند اقترابك. '
        'يتوقف الجمع تلقائيًا عند إنهاء الرحلة. لا يُستخدم موقعك للإعلانات ولا يُباع.',
        style: TextStyle(height: 1.6),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('ليس الآن')),
        FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(110, 44)), onPressed: () => Navigator.pop(c, true), child: const Text('موافق')),
      ],
    ),
  );
  if (ok == true) await p.setBool('loc_disclosed', true);
  return ok == true;
}
