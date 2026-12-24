import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'config.dart';
import 'errors.dart';
import 'location_service.dart';
import 'models.dart';
import 'offline_queue.dart';
import 'partner_api.dart';
import 'partner_models.dart';
import 'provider/provider_api.dart';

/// الجلسة الموحَّدة للدور: مزوّد، صاحب مركبة، أو كابتن. الرموز في التخزين الآمن، وعنوان الخادم والبيانات الظاهرة في التفضيلات.
class Session extends ChangeNotifier {
  static const _store = FlutterSecureStorage();
  late Api api; // مسارات الكابتن /api/driver (للكابتن، ولصاحب المركبة برمز سجله الذاتي)
  late PartnerApi partner; // واجهة الشريك الموحَّدة (المال والإشعارات والاتفاقيات والشبكة)
  late ProviderApi papi; // واجهة المزوّد (/api/provider): الرحلات والأسطول وحساب الشركة
  late LocationService loc;
  final OfflineQueue queue = OfflineQueue();
  Driver? driver; // للكابتن، ولصاحب المركبة (سجله الذاتي)
  ProviderInfo? provider;
  int? ownerId;
  String name = '';
  String phone = '';
  String role = ''; // provider | owner | driver
  bool ready = false;
  String? fcm;
  PartnerConfig? config;

  bool get isProvider => role == 'provider';
  bool get isOwner => role == 'owner';
  bool get isDriver => role == 'driver';
  bool get hasAirport => (isDriver || isOwner) && (driver?.airport ?? false); // مفعّل لـ«درب المطار»
  bool get hasTrips => isDriver || isOwner; // يملك رحلات على مسارات الكابتن
  bool get loggedIn => role.isNotEmpty && partner.token != null;
  String get server => api.baseUrl;
  String get roleLabel => switch (role) { 'provider' => 'مزوّد', 'owner' => 'صاحب مركبة', 'driver' => 'كابتن', _ => '' };

  Future<String?> _read(String k) async {
    try {
      return await _store.read(key: k);
    } catch (_) {
      return null; // تلف في التخزين الآمن: نطلب دخولًا جديدًا
    }
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    var server = prefs.getString('server') ?? AppConfig.defaultServer;
    if (server.replaceAll(RegExp(r'/+$'), '') == AppConfig.legacyServer) server = AppConfig.defaultServer;
    final host = Uri.tryParse(server)?.host.toLowerCase() ?? '';
    if (host.isEmpty || AppConfig.retiredHosts.contains(host)) {
      server = AppConfig.defaultServer;
      await prefs.remove('server');
    }
    final tok = await _read('token');
    final dtok = await _read('dtoken');
    final r = prefs.getString('role') ?? '';
    api = Api(server, dtok);
    partner = PartnerApi(server, tok);
    papi = ProviderApi(server, tok);
    loc = LocationService(api);
    name = prefs.getString('user_name') ?? '';
    phone = prefs.getString('user_phone') ?? '';
    if (tok != null && ['provider', 'owner', 'driver'].contains(r) && name.isNotEmpty) {
      role = r;
      if (r == 'provider') {
        final pid = prefs.getInt('provider_id');
        final pcid = prefs.getInt('provider_carrier_id');
        if (pid != null && pcid != null) {
          provider = ProviderInfo(id: pid, carrierId: pcid, name: name, phone: phone, carrier: prefs.getString('provider_carrier') ?? '');
        } else {
          role = '';
        }
      } else {
        final id = prefs.getInt('driver_id');
        if (dtok != null && id != null) {
          driver = Driver(id: id, name: name, phone: phone, scope: prefs.getString('driver_scope') ?? 'intercity', airport: prefs.getBool('driver_airport') ?? false);
          if (r == 'owner') ownerId = prefs.getInt('owner_id');
        } else {
          role = '';
        }
      }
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
    partner.baseUrl = u;
    papi.baseUrl = u;
    ErrorReporter.server = u;
    notifyListeners();
  }

  /// الدخول الموحَّد: الخادم يحدد الدور (مزوّد/صاحب مركبة/كابتن) من الحساب.
  Future<void> login(String phoneNo, String password) async {
    final r = await partner.login(phoneNo, password, 'android');
    final prefs = await SharedPreferences.getInstance();
    await _store.write(key: 'token', value: r.token);
    partner.token = r.token;
    papi.token = r.token;
    if (r.driverToken != null) {
      await _store.write(key: 'dtoken', value: r.driverToken);
      api.token = r.driverToken;
    } else {
      await _store.delete(key: 'dtoken');
      api.token = null;
    }
    role = r.role;
    name = r.name;
    phone = r.phone;
    provider = r.provider;
    driver = r.driver;
    ownerId = r.ownerId;
    await prefs.setString('role', r.role);
    await prefs.setString('user_name', r.name);
    await prefs.setString('user_phone', r.phone);
    if (r.provider != null) {
      await prefs.setInt('provider_id', r.provider!.id);
      await prefs.setInt('provider_carrier_id', r.provider!.carrierId);
      await prefs.setString('provider_carrier', r.provider!.carrier);
    }
    if (r.driver != null) {
      await prefs.setInt('driver_id', r.driver!.id);
      await prefs.setString('driver_scope', r.driver!.scope);
      await prefs.setBool('driver_airport', r.driver!.airport);
    }
    if (r.ownerId != null) await prefs.setInt('owner_id', r.ownerId!);
    notifyListeners();
  }

  Future<void> registerPush(String token) async {
    fcm = token;
    if (!loggedIn) return;
    // إشعارات الشريك (مزوّد/مالك/كابتن): عروض، دفعات، وثائق تنتهي
    try {
      await partner.pushRegister(token);
    } catch (_) {}
    if (!hasTrips) return;
    try {
      await api.registerDevice(token);
    } catch (_) {}
  }

  Future<void> loadConfig() async {
    try {
      config = await partner.config();
    } catch (_) {}
  }

  // ---- نسخة محلية من آخر رحلات الكابتن: للعرض عند انقطاع الإنترنت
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

  // ---- نسخة محلية من آخر رحلات المزوّد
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

  Future<void> logout({bool remote = true}) async {
    if (hasTrips) await loc.stop();
    if (remote && fcm != null && partner.token != null) {
      try {
        await partner.pushUnregister(fcm!);
      } catch (_) {}
    }
    if (remote && hasTrips && api.token != null) await api.logout(fcm); // يفصل الجهاز عن الإشعارات ويُنهي رمز الكابتن
    if (remote && partner.token != null && partner.token != api.token) await partner.logout();
    partner.token = null;
    papi.token = null;
    api.token = null;
    role = '';
    driver = null;
    provider = null;
    ownerId = null;
    name = '';
    phone = '';
    await queue.clear();
    final p = await SharedPreferences.getInstance();
    for (final k in ['role', 'user_name', 'user_phone', 'provider_id', 'provider_carrier_id', 'provider_carrier', 'driver_id', 'driver_scope', 'driver_airport', 'owner_id', 'trips_cache', 'ptrips_cache']) {
      await p.remove(k);
    }
    try {
      await _store.delete(key: 'token');
      await _store.delete(key: 'dtoken');
    } catch (_) {}
    notifyListeners();
  }
}
