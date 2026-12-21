import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'config.dart';
import 'location_service.dart';
import 'models.dart';
import 'offline_queue.dart';
import 'provider/provider_api.dart';

/// الجلسة: الرمز في التخزين الآمن، وعنوان الخادم في التفضيلات، وآخر رحلات محفوظة للعرض دون اتصال.
class Session extends ChangeNotifier {
  static const _store = FlutterSecureStorage();
  late Api api;
  late LocationService loc; // واحدة للتطبيق كله: لا تتكرر مشاركة الموقع عند الدخول والخروج من شاشة الرحلة
  final OfflineQueue queue = OfflineQueue();
  late ProviderApi papi; // واجهة المزوّد/صاحب المركبة (حساب آخر على الخادم نفسه)
  Driver? driver;
  ProviderInfo? provider;
  /// 'driver' أو 'provider'. يُحفظ على الجهاز فيعود التطبيق للشاشة الصحيحة عند الفتح.
  String role = 'driver';
  bool ready = false;
  String? fcm;

  bool get isProvider => role == 'provider';
  bool get loggedIn => isProvider ? (provider != null && papi.token != null) : (driver != null && api.token != null);
  String get server => api.baseUrl;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final server = prefs.getString('server') ?? AppConfig.defaultServer;
    String? tok;
    try {
      tok = await _store.read(key: 'token');
    } catch (_) {
      tok = null; // تلف في التخزين الآمن: نطلب دخولًا جديدًا
    }
    api = Api(server, tok);
    loc = LocationService(api);
    String? ptok;
    try {
      ptok = await _store.read(key: 'ptoken');
    } catch (_) {
      ptok = null;
    }
    papi = ProviderApi(server, ptok);
    role = prefs.getString('role') == 'provider' ? 'provider' : 'driver';
    final pid = prefs.getInt('provider_id');
    final pcid = prefs.getInt('provider_carrier_id');
    final pname = prefs.getString('provider_name');
    final pphone = prefs.getString('provider_phone');
    final pcarrier = prefs.getString('provider_carrier');
    if (role == 'provider' && ptok != null && pid != null && pcid != null && pname != null && pphone != null) {
      provider = ProviderInfo(id: pid, carrierId: pcid, name: pname, phone: pphone, carrier: pcarrier ?? '');
    } else if (role == 'provider') {
      role = 'driver'; // بيانات المزوّد ناقصة: نطلب دخولًا جديدًا
    }
    final name = prefs.getString('driver_name');
    final phone = prefs.getString('driver_phone');
    final id = prefs.getInt('driver_id');
    if (tok != null && name != null && phone != null && id != null) {
      driver = Driver(id: id, name: name, phone: phone);
    }
    await queue.load();
    ready = true;
    notifyListeners();
  }

  Future<void> setServer(String url) async {
    var u = url.trim();
    if (u.isEmpty) return;
    if (!u.startsWith('http')) u = 'https://$u';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('server', u);
    api.baseUrl = u;
    papi.baseUrl = u;
    notifyListeners();
  }

  Future<void> loginProvider(String phone, String password) async {
    final r = await papi.login(phone, password, 'android');
    papi.token = r.token;
    provider = r.provider;
    role = 'provider';
    await _store.write(key: 'ptoken', value: r.token);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('role', 'provider');
    await prefs.setInt('provider_id', r.provider.id);
    await prefs.setInt('provider_carrier_id', r.provider.carrierId);
    await prefs.setString('provider_name', r.provider.name);
    await prefs.setString('provider_phone', r.provider.phone);
    await prefs.setString('provider_carrier', r.provider.carrier);
    notifyListeners();
  }

  Future<void> login(String phone, String password) async {
    final r = await api.login(phone, password, 'android');
    api.token = r.token;
    driver = r.driver;
    role = 'driver';
    await (await SharedPreferences.getInstance()).setString('role', 'driver');
    await _store.write(key: 'token', value: r.token);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('driver_name', r.driver.name);
    await prefs.setString('driver_phone', r.driver.phone);
    await prefs.setInt('driver_id', r.driver.id);
    notifyListeners();
  }

  Future<void> registerPush(String token) async {
    fcm = token;
    if (!loggedIn) return;
    try {
      await api.registerDevice(token);
    } catch (_) {}
  }

  // ---- نسخة محلية من آخر رحلات: للعرض عند انقطاع الإنترنت
  Future<void> cacheTrips(Map<String, dynamic> raw) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('trips_cache', jsonEncode(raw));
  }

  Future<TripsResult?> cachedTrips() async {
    final p = await SharedPreferences.getInstance();
    final s = p.getString('trips_cache');
    if (s == null) return null;
    try {
      final j = jsonDecode(s) as Map<String, dynamic>;
      List<Trip> m(dynamic l) => (l as List).map((e) => Trip.fromJson(e as Map<String, dynamic>)).toList();
      return TripsResult(m(j['active']), m(j['done']), cached: true);
    } catch (_) {
      return null;
    }
  }

  // ---- نسخة محلية من آخر رحلات المزوّد: للعرض عند انقطاع الإنترنت
  Future<void> cacheProviderTrips(Map<String, dynamic> raw) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('ptrips_cache', jsonEncode(raw));
  }

  Future<PTrips?> cachedProviderTrips() async {
    final p = await SharedPreferences.getInstance();
    final s = p.getString('ptrips_cache');
    if (s == null) return null;
    try {
      return ProviderApi.parseTrips(jsonDecode(s) as Map<String, dynamic>, cached: true);
    } catch (_) {
      return null;
    }
  }

  Future<void> logoutProvider({bool remote = true}) async {
    if (remote) await papi.logout();
    papi.token = null;
    provider = null;
    role = 'driver';
    final p = await SharedPreferences.getInstance();
    for (final k in ['role', 'provider_id', 'provider_carrier_id', 'provider_name', 'provider_phone', 'provider_carrier', 'ptrips_cache']) {
      await p.remove(k);
    }
    try {
      await _store.delete(key: 'ptoken');
    } catch (_) {}
    notifyListeners();
  }

  Future<void> logout({bool remote = true}) async {
    if (isProvider) return logoutProvider(remote: remote);
    await loc.stop();
    if (remote) await api.logout(fcm);
    api.token = null;
    driver = null;
    await queue.clear();
    final p = await SharedPreferences.getInstance();
    await p.remove('trips_cache');
    try {
      await _store.delete(key: 'token');
    } catch (_) {}
    notifyListeners();
  }
}
