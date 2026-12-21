import 'package:flutter/foundation.dart';
import '../api.dart' show ApiError;
import '../session.dart';
import 'provider_api.dart';

/// حالة شاشات المزوّد: تحمّل الرئيسية والرحلات والأسطول وكشف الحساب، وتحتفظ بآخر رحلات للعرض دون اتصال.
class ProviderState extends ChangeNotifier {
  final Session session;
  ProviderState(this.session);

  PHome? home;
  PTrips? trips;
  PFleet? fleet;
  PStatement? statement;
  String? error; // آخر خطأ تحميل (يُعرض شريطًا لا يحجب البيانات)
  bool loading = true;
  bool _disposed = false;

  ProviderApi get api => session.papi;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  /// يعالج الأخطاء بشكل موحّد. إن انتهت الجلسة يُخرج المستخدم محليًا.
  Future<T?> guard<T>(Future<T> Function() f, {bool surface = true}) async {
    try {
      final r = await f();
      if (surface) error = null;
      return r;
    } on ApiError catch (e) {
      if (e.unauthorized) {
        await session.logout(remote: false);
        return null;
      }
      if (surface) error = e.network ? 'لا يوجد اتصال. تُعرض آخر بيانات محفوظة.' : e.message;
      return null;
    }
  }

  Future<void> loadAll({bool silent = false}) async {
    if (!silent) {
      loading = true;
      notifyListeners();
    }
    if (trips == null) trips = await session.cachedProviderTrips();
    await Future.wait([refreshHome(), refreshTrips(), refreshFleet()]);
    loading = false;
    notifyListeners();
  }

  Future<void> refreshHome() async {
    final r = await guard(() => api.home());
    if (r != null) home = r;
    notifyListeners();
  }

  Future<void> refreshTrips() async {
    final r = await guard(() => api.trips());
    if (r != null) {
      trips = r.result;
      await session.cacheProviderTrips(r.raw);
    }
    notifyListeners();
  }

  Future<void> refreshFleet() async {
    final r = await guard(() => api.fleet());
    if (r != null) fleet = r;
    notifyListeners();
  }

  Future<void> refreshStatement({String? from, String? to}) async {
    final r = await guard(() => api.statement(from: from, to: to));
    if (r != null) statement = r;
    notifyListeners();
  }

  /// بعد أي إجراء على رحلة: نحدّث القوائم والأعداد من الخادم (المصدر الوحيد للحقيقة).
  Future<void> afterAction() async {
    await Future.wait([refreshHome(), refreshTrips()]);
  }
}
