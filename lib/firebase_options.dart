// إعدادات Firebase العامة لتطبيق الكابتن (مشروع darb-22fd7، تطبيق أندرويد iq.darb.partner).
// هذه القيم عامة ومضمّنة في أي تطبيق منشور، وليست أسرارًا. مفتاح حساب الخدمة يبقى على الخادم فقط.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform => const FirebaseOptions(
        apiKey: 'AIzaSyCnQbryM-hUh70r4ll-uPu-OC1XbplUEx4',
        appId: '1:15143392162:android:b2850a8123b82f780f58fb',
        messagingSenderId: '15143392162',
        projectId: 'darb-22fd7',
      );
}
