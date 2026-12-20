import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'config.dart';
import 'location_service.dart';
import 'models.dart';
import 'offline_queue.dart';

/// الجلسة: الرمز في التخزين الآمن، وعنوان الخادم في التفضيلات، وآخر رحلات محفوظة للعرض دون اتصال.
class Session extends ChangeNotifier {
  static const _store = FlutterSecureStorage();
  late Api api;
  late LocationService loc; // واحدة للتطبيق كله: لا تتكرر مشاركة الموقع عند الدخول والخروج من شاشة الرحلة
  final OfflineQueue queue = OfflineQueue();
  Driver? driver;
  bool ready = false;
  String? fcm;

  bool get loggedIn => driver != null && api.token != null;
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
    notifyListeners();
  }

  Future<void> login(String phone, String password) async {
    final r = await api.login(phone, password, 'android');
    api.token = r.token;
    driver = r.driver;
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

  Future<void> logout({bool remote = true}) async {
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
