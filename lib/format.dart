import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'models.dart';

String money(Collect c) {
  final n = NumberFormat('#,##0.##', 'en').format(c.amount);
  final cur = c.currency == 'IQD' ? 'د.ع' : c.currency;
  return '$n $cur';
}

String whenLabel(DateTime d) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = day.difference(today).inDays;
  final t = DateFormat('h:mm a', 'ar').format(d);
  if (diff == 0) return 'اليوم $t';
  if (diff == 1) return 'غدًا $t';
  if (diff == -1) return 'أمس $t';
  return '${DateFormat('EEEE d MMMM', 'ar').format(d)} — $t';
}

String _digits(String p) => p.replaceAll(RegExp(r'[^0-9+]'), '');

String intlPhone(String p) {
  var d = _digits(p).replaceAll('+', '');
  if (d.startsWith('964')) return d;
  if (d.startsWith('0')) d = d.substring(1);
  return '964$d';
}

Future<bool> callPhone(String p) => launchUrl(Uri.parse('tel:${_digits(p)}'));
Future<bool> whatsapp(String p, [String? text]) => launchUrl(
    Uri.parse('https://wa.me/${intlPhone(p)}${text == null ? '' : '?text=${Uri.encodeComponent(text)}'}'),
    mode: LaunchMode.externalApplication);
Future<bool> openMaps(String query) => launchUrl(
    Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(query)}'),
    mode: LaunchMode.externalApplication);

/// مبلغ بعملته: د.ع للدينار و$ للدولار، مع فواصل آلاف.
String moneyAmt(num v, String cur) {
  final n = NumberFormat('#,##0.##', 'en').format(v);
  return '$n ${cur == 'IQD' || cur.isEmpty ? 'د.ع' : (cur == 'USD' ? r'$' : cur)}';
}

/// «2026-12-22» ← «22 ديسمبر». إن تعذّر القراءة يعيد النص كما هو.
String dayLabel(String iso) {
  final d = DateTime.tryParse(iso);
  return d == null ? iso : DateFormat('d MMMM', 'ar').format(d);
}

String dayKey(DateTime d) => DateFormat('yyyy-MM-dd', 'en').format(d);
