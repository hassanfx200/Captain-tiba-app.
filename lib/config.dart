/// إعدادات ثابتة. العنوان الافتراضي يمكن تغييره من شاشة الدخول (ضغطة مطوّلة على الشعار).
class AppConfig {
  static const String appName = 'دَرْب';
  static const String tagline = 'شريك الطريق';
  static const String version = '2.4.0'; // يطابق pubspec.yaml؛ يقارنه التطبيق بأدنى إصدار مسموح من الخادم
  static const String defaultServer = 'https://api.darb-go.com';
  /// العنوان القديم: أي جهاز حافظ له يُنقل تلقائيًا إلى الجديد (النطاق القديم يبقى يعمل للنسخ السابقة)
  static const String legacyServer = 'https://abrajtiba.travora-me.com';
  static const Duration pollEvery = Duration(seconds: 30);
  static const Duration positionEvery = Duration(seconds: 20);
  /// نطاقات لا تخدم واجهة التطبيق (حجز عام/قديمة/تجريبية): أي جهاز حافظ لأحدها يعود إلى العنوان الافتراضي
  static const List<String> retiredHosts = [
    'admin365.darb-go.com',
    'book.darb-go.com', 'darb-go.com', 'www.darb-go.com', 'book.travora-me.com', 'dawlitaxi.travora-me.com',
    'abrajtiba.travora-me.com', 'abrajtest.travora-me.com', 'book-test.travora-me.com',
  ];
  static const Duration timeout = Duration(seconds: 20);
}
