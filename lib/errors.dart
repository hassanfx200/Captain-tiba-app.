import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'config.dart';

/// إبلاغ صامت عن الأعطال غير المتوقعة إلى الخادم ليراها فريق الدعم في «مركز التنبيهات».
/// لا نرسل اسمًا ولا هاتفًا، والخادم يحجب أي أرقام أو رموز في النص.
class ErrorReporter {
  static String server = AppConfig.defaultServer;
  static int _sent = 0;

  static Future<void> report(Object error, StackTrace? stack) async {
    if (_sent >= 5) return; // لا نُغرق الخادم من حلقة أعطال
    _sent++;
    try {
      await http
          .post(
            Uri.parse('${server.replaceAll(RegExp(r'/+$'), '')}/api/app/error'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'app': 'partner',
              'version': AppConfig.version,
              'platform': kIsWeb ? 'web' : Platform.operatingSystem,
              'message': '$error',
              'stack': stack?.toString() ?? '',
            }),
          )
          .timeout(const Duration(seconds: 8));
    } catch (_) {/* الإبلاغ نفسه لا يجوز أن يسبب عطلًا */}
  }
}
