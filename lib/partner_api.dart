import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'api.dart' show ApiError;
import 'config.dart';
import 'partner_models.dart';
import 'provider/provider_api.dart' show ProviderInfo;
import 'models.dart' show Driver;

/// نتيجة الدخول الموحَّد: الدور يحدده الخادم من الحساب لا العميل.
class LoginResult {
  final String role; // provider | owner | driver
  final String token;
  final String? driverToken; // لصاحب المركبة: رمز سجله الذاتي على /api/driver
  final ProviderInfo? provider;
  final Driver? driver;
  final int? ownerId, ownerDriverId;
  final String name, phone;
  const LoginResult({
    required this.role, required this.token, required this.driverToken, required this.provider, required this.driver,
    required this.ownerId, required this.ownerDriverId, required this.name, required this.phone,
  });
}

/// عميل واجهة الشريك (/api/partner). لا يخزّن شيئًا؛ الجلسة تُحقن من الخارج.
class PartnerApi {
  String baseUrl;
  String? token;
  final http.Client _http;
  PartnerApi(this.baseUrl, [this.token, http.Client? client]) : _http = client ?? http.Client();

  Uri _u(String p, [Map<String, String>? q]) =>
      Uri.parse('${baseUrl.replaceAll(RegExp(r'/+$'), '')}/api/partner$p').replace(queryParameters: q);

  Future<Map<String, dynamic>> call(String method, String path, {Map<String, dynamic>? body, Map<String, String>? query}) async {
    final headers = {
      'Accept': 'application/json',
      'Content-Type': 'application/json; charset=utf-8',
      if (token != null) 'Authorization': 'Bearer $token',
    };
    http.Response r;
    try {
      final u = _u(path, query);
      final f = method == 'GET' ? _http.get(u, headers: headers) : _http.post(u, headers: headers, body: jsonEncode(body ?? {}));
      r = await f.timeout(AppConfig.timeout);
    } on TimeoutException {
      throw ApiError('انتهت مهلة الاتصال. تحقق من الإنترنت وحاول مرة أخرى.', network: true);
    } on http.ClientException {
      throw ApiError('تعذّر الاتصال بالخادم. تحقق من الإنترنت.', network: true);
    } catch (_) {
      throw ApiError('تعذّر الاتصال بالخادم.', network: true);
    }
    Map<String, dynamic> j;
    try {
      j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      throw ApiError('ردّ غير متوقع من الخادم (${r.statusCode}) [${r.request?.url.host}${r.request?.url.path} ${_snip(r.bodyBytes)}].', network: r.statusCode >= 500);
    }
    if (r.statusCode == 401) {
      throw ApiError('${j['error'] ?? 'انتهت الجلسة. سجّل الدخول من جديد.'}', unauthorized: true);
    }
    if (j['ok'] != true) {
      throw ApiError('${j['error'] ?? 'حدث خطأ غير متوقع. [تشخيص ${r.statusCode} ${r.request?.url.host}${r.request?.url.path} ${_snip(r.bodyBytes)}]'}');
    }
    return j;
  }

  // ---- عام
  Future<PartnerConfig> config() async => PartnerConfig.fromJson(await call('GET', '/config'));

  Future<LoginResult> login(String phone, String password, String device) async {
    final j = await call('POST', '/login', body: {'phone': phone, 'password': password, 'device': device});
    final role = '${j['role']}';
    final token = '${j['token']}';
    if (role == 'provider') {
      final p = ProviderInfo.fromJson(j['provider'] as Map<String, dynamic>);
      return LoginResult(role: role, token: token, driverToken: null, provider: p, driver: null, ownerId: null, ownerDriverId: null, name: p.name, phone: p.phone);
    }
    if (role == 'owner') {
      final o = j['owner'] as Map<String, dynamic>;
      return LoginResult(
        role: role,
        token: token,
        driverToken: j['driver_token'] == null ? null : '${j['driver_token']}',
        provider: null,
        driver: Driver(id: (o['driver_id'] as num?)?.toInt() ?? 0, name: '${o['name']}', phone: '${o['phone']}', scope: '${o['scope'] ?? 'intercity'}', airport: o['airport'] == true),
        ownerId: (o['id'] as num).toInt(),
        ownerDriverId: (o['driver_id'] as num?)?.toInt(),
        name: '${o['name']}',
        phone: '${o['phone']}',
      );
    }
    final d = Driver.fromJson(j['driver'] as Map<String, dynamic>);
    return LoginResult(role: 'driver', token: token, driverToken: token, provider: null, driver: d, ownerId: null, ownerDriverId: null, name: d.name, phone: d.phone);
  }

  Future<void> logout() async {
    try {
      await call('POST', '/logout');
    } catch (_) {/* الخروج المحلي يكفي */}
  }

  // ---- الإشعارات
  Future<Notifs> notifications() async {
    final j = await call('GET', '/notifications');
    final items = (j['items'] as List? ?? const []).map((e) => NotifItem.fromJson(e as Map<String, dynamic>)).toList();
    return Notifs((j['unread'] as num?)?.toInt() ?? 0, items);
  }

  Future<void> markRead([int? id]) => call('POST', '/notifications/read', body: {if (id != null) 'id': id});

  Future<int> unread() async => ((await call('GET', '/me'))['unread'] as num?)?.toInt() ?? 0;

  // ---- المال
  Future<Finance> finance({int days = 14}) async => Finance.fromJson(await call('GET', '/finance', query: {'days': '$days'}));

  Future<PartnerStatement> statement({String? from, String? to, String? partyType, int? partyId}) async => PartnerStatement.fromJson(await call('GET', '/statement', query: {
        if (from != null) 'from': from,
        if (to != null) 'to': to,
        if (partyType != null && partyId != null) ...{'party_type': partyType, 'party_id': '$partyId'},
      }));

  Future<void> pay({required String payeeType, required int payeeId, required double amount, required String currency, required String method, String note = ''}) =>
      call('POST', '/pay', body: {'payee_type': payeeType, 'payee_id': payeeId, 'amount': amount, 'currency': currency, 'method': method, 'note': note});

  Future<void> decide(int paymentId, bool confirm, [String note = '']) => call('POST', '/payments/$paymentId/decide', body: {'confirm': confirm, 'note': note});
  Future<void> cancelPayment(int paymentId) => call('POST', '/payments/$paymentId/cancel');

  // ---- المزوّد: أصحاب المركبات والاتفاقيات
  Future<List<OwnerRow>> owners() async => ((await call('GET', '/owners'))['owners'] as List? ?? const []).map((e) => OwnerRow.fromJson(e as Map<String, dynamic>)).toList();
  Future<void> ownerCreate(String name, String phone, String password) => call('POST', '/owners', body: {'name': name, 'phone': phone, 'password': password});
  Future<void> ownerActive(int id, bool on) => call('POST', '/owners/$id/active', body: {'active': on});
  Future<void> ownerPassword(int id, String password) => call('POST', '/owners/$id/password', body: {'password': password});

  Future<Deal?> tripDeal(int departureId) async {
    final j = await call('GET', '/trips/$departureId');
    final d = j['deal'];
    return d is Map ? Deal.fromJson(Map<String, dynamic>.from(d)) : null;
  }

  Future<Deal?> offer(int departureId, {required int ownerId, required String mode, required double price, String note = '', int respondHours = 0}) async {
    final j = await call('POST', '/trips/$departureId/offer', body: {'owner_id': ownerId, 'mode': mode, 'price': price, 'note': note, if (respondHours > 0) 'respond_hours': respondHours});
    final d = j['deal'];
    return d is Map ? Deal.fromJson(Map<String, dynamic>.from(d)) : null;
  }

  Future<void> dealCancel(int id) => call('POST', '/deals/$id/cancel');

  Future<({List<Deal> active, List<Deal> past})> providerDeals() async {
    final j = await call('GET', '/deals');
    List<Deal> m(dynamic l) => (l as List? ?? const []).map((e) => Deal.fromJson(e as Map<String, dynamic>)).toList();
    return (active: m(j['active']), past: m(j['past']));
  }

  // ---- صاحب المركبة
  Future<OwnerDeals> ownerDeals() async {
    final j = await call('GET', '/deals');
    List<Deal> m(dynamic l) => (l as List? ?? const []).map((e) => Deal.fromJson(e as Map<String, dynamic>)).toList();
    return OwnerDeals(m(j['offers']), m(j['active']), m(j['past']));
  }

  Future<void> dealRespond(int id, bool accept, [String note = '']) => call('POST', '/deals/$id/respond', body: {'accept': accept, 'note': note});

  Future<void> dealAssign(int id, {int? driverId, int? vehicleId, double? driverFee}) =>
      call('POST', '/deals/$id/assign', body: {if (driverId != null) 'driver_id': driverId, if (vehicleId != null) 'vehicle_id': vehicleId, if (driverFee != null) 'driver_fee': driverFee});

  Future<List<OwnerVehicle>> vehicles() async => ((await call('GET', '/vehicles'))['vehicles'] as List? ?? const []).map((e) => OwnerVehicle.fromJson(e as Map<String, dynamic>)).toList();

  Future<void> vehicleAdd({required String plate, required String model, required String color, required String vehicleClass, required int seats, String license = '', String insurance = '', String inspection = ''}) =>
      call('POST', '/vehicles', body: {
        'plate_no': plate, 'model': model, 'color': color, 'vehicle_class': vehicleClass, 'seats': seats,
        'license_expiry': license, 'insurance_expiry': insurance, 'inspection_expiry': inspection,
      });

  Future<void> vehicleUpdate(int id, {required String plate, required String model, required String color, required String vehicleClass, required int seats, String license = '', String insurance = '', String inspection = ''}) =>
      call('POST', '/vehicles/$id', body: {
        'plate_no': plate, 'model': model, 'color': color, 'vehicle_class': vehicleClass, 'seats': seats,
        'license_expiry': license, 'insurance_expiry': insurance, 'inspection_expiry': inspection,
      });

  Future<void> vehicleActive(int id, bool on) => call('POST', '/vehicles/$id/active', body: {'active': on});

  Future<List<CaptainRow>> captains() async => ((await call('GET', '/captains'))['captains'] as List? ?? const []).map((e) => CaptainRow.fromJson(e as Map<String, dynamic>)).toList();
  Future<void> captainCreate(String name, String phone, String password) => call('POST', '/captains', body: {'name': name, 'phone': phone, 'password': password});
  Future<void> captainActive(int id, bool on) => call('POST', '/captains/$id/active', body: {'active': on});
  Future<void> captainPassword(int id, String password) => call('POST', '/captains/$id/password', body: {'password': password});

  // ---- إشعارات الجهاز والتحليلات والإغلاق الشهري
  Future<void> pushRegister(String token) => call('POST', '/push/register', body: {'token': token, 'platform': 'android'});
  Future<void> pushUnregister(String token) => call('POST', '/push/unregister', body: {'token': token});

  Future<Insights> insights({required String from, required String to}) async => Insights.fromJson(await call('GET', '/insights', query: {'from': from, 'to': to}));

  Future<List<Closing>> closings() async => ((await call('GET', '/closings'))['closings'] as List? ?? const []).map((e) => Closing.fromJson(Map<String, dynamic>.from(e as Map))).toList();

  Future<List<ScopeDriver>> scopeDrivers() async {
    final j = await call('GET', '/drivers');
    return (j['drivers'] as List).map((e) => ScopeDriver.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  Future<ScopeDriver> setScope(int id, String scope) async =>
      ScopeDriver.fromJson(Map<String, dynamic>.from((await call('POST', '/drivers/$id/scope', body: {'scope': scope}))['driver'] as Map));
}


/// أول جزء من نص الردّ للتشخيص (يُعرض فقط عند خطأ غير مفهوم)
String _snip(List<int> b) {
  try {
    final t = utf8.decode(b, allowMalformed: true).replaceAll(RegExp(r'\s+'), ' ');
    return t.length > 110 ? t.substring(0, 110) : t;
  } catch (_) {
    return '';
  }
}
