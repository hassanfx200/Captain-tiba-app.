import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'firebase_options.dart';
import 'session.dart';

/// الإشعارات الفورية. اختيارية: إن لم يُعدّ Firebase يتجاهلها التطبيق بصمت ويكمل عمله.
class PushService {
  static bool _started = false;

  /// يضبطه الإطار الرئيسي: يُستدعى حين يضغط المستخدم على إشعار (فيُفتح تبويب الإشعارات).
  static void Function()? onOpened;

  static Future<void> start(Session session, void Function(String title, String body) onForeground) async {
    if (_started || !session.loggedIn) return;
    try {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
      final m = FirebaseMessaging.instance;
      await m.requestPermission();
      _started = true;
      final t = await m.getToken();
      if (t != null) await session.registerPush(t);
      m.onTokenRefresh.listen(session.registerPush);
      FirebaseMessaging.onMessageOpenedApp.listen((_) => onOpened?.call());
      final first = await m.getInitialMessage(); // التطبيق كان مغلقًا وفُتح بالضغط على إشعار
      if (first != null) WidgetsBinding.instance.addPostFrameCallback((_) => onOpened?.call());
      FirebaseMessaging.onMessage.listen((msg) {
        final n = msg.notification;
        if (n != null) onForeground(n.title ?? '', n.body ?? '');
      });
    } catch (_) {
      // Firebase غير مُعدّ أو الإذن مرفوض: لا إشعارات، ويستمر الجلب الدوري كل 30 ثانية.
    }
  }
}
