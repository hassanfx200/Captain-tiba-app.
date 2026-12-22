/// إعدادات ثابتة. العنوان الافتراضي يمكن تغييره من شاشة الدخول (ضغطة مطوّلة على الشعار).
class AppConfig {
  static const String appName = 'دَرْب';
  static const String tagline = 'شريك الطريق';
  static const String version = '2.1.1'; // يطابق pubspec.yaml؛ يقارنه التطبيق بأدنى إصدار مسموح من الخادم
  static const String defaultServer = 'https://abrajtiba.travora-me.com';
  static const Duration pollEvery = Duration(seconds: 30);
  static const Duration positionEvery = Duration(seconds: 20);
  static const Duration timeout = Duration(seconds: 20);
}
