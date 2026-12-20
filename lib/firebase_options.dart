// ملف مؤقت. شغّل الأمر التالي مرة واحدة ليحلّ محله ملف حقيقي لمشروع Firebase الخاص بك:
//   dart pub global activate flutterfire_cli && flutterfire configure --platforms=android
// وإلى ذلك يعمل التطبيق كاملًا عدا الإشعارات الفورية.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform =>
      throw UnsupportedError('Firebase غير مُعدّ بعد (شغّل flutterfire configure).');
}
