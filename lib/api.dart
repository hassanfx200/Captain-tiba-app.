import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'config.dart';
import 'models.dart';

class ApiError implements Exception {
  final String message;
  final bool unauthorized;
  final bool network; // لا اتصال بالخادم (وليس رفضًا منه)
  ApiError(this.message, {this.unauthorized = false, this.network = false});
  @override
  String toString() => message;
}

/// عميل واجهة الكابتن. لا يخزّن شيئًا بنفسه؛ الجلسة تُحقن من الخارج.
class Api {
  String baseUrl;
  String? token;
  Api(this.baseUrl, [this.token]);

  Uri _u(String p) => Uri.parse('${baseUrl.replaceAll(RegExp(r'/+$'), '')}/api/driver$p');

  Future<Map<String, dynamic>> _call(String method, String path, [Map<String, dynamic>? body]) async {
    final headers = {
      'Accept': 'application/json',
      'Content-Type': 'application/json; charset=utf-8',
      if (token != null) 'Authorization': 'Bearer $token',
    };
    http.Response r;
    try {
      final u = _u(path);
      final f = method == 'GET'
          ? http.get(u, headers: headers)
          : http.post(u, headers: headers, body: jsonEncode(body ?? {}));
      r = await f.timeout(AppConfig.timeout);
    } on TimeoutException {
      throw ApiError('انتهت مهلة الاتصال. تحقق من الإنترنت وحاول مرة أخرى.', network: true);
    } on http.ClientException {
      throw ApiError('تعذّر الاتصال بالخادم. تحقق من الإنترنت ومن عنوان الخادم.', network: true);
    } catch (_) {
      throw ApiError('تعذّر الاتصال بالخادم.', network: true);
    }
    Map<String, dynamic> j;
    try {
      j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      // صفحة خطأ من الاستضافة (502 مثلًا) تُعامل كانقطاع مؤقت لا كرفض.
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

  Trip _trip(Map<String, dynamic> j) => Trip.fromJson(j['trip'] as Map<String, dynamic>);

  Future<({String token, Driver driver})> login(String phone, String password, String device) async {
    final j = await _call('POST', '/login', {'phone': phone, 'password': password, 'device': device});
    return (token: '${j['token']}', driver: Driver.fromJson(j['driver'] as Map<String, dynamic>));
  }

  Future<void> logout([String? fcm]) async {
    try {
      await _call('POST', '/logout', {if (fcm != null) 'fcm': fcm});
    } catch (_) {/* الخروج المحلي يكفي إن تعذّر الخادم */}
  }

  Future<void> registerDevice(String fcm) => _call('POST', '/device', {'fcm': fcm, 'platform': 'android'});

  /// يعيد الرحلات مع JSON الخام ليحفظه التطبيق للعرض دون اتصال.
  Future<({TripsResult result, Map<String, dynamic> raw})> trips() async {
    final j = await _call('GET', '/trips');
    List<Trip> map(dynamic l) => (l as List).map((e) => Trip.fromJson(e as Map<String, dynamic>)).toList();
    return (result: TripsResult(map(j['active']), map(j['done'])), raw: {'active': j['active'], 'done': j['done']});
  }

  Future<Trip> trip(int id) async => _trip(await _call('GET', '/trips/$id'));
  Future<Trip> start(int id) async => _trip(await _call('POST', '/trips/$id/start'));
  Future<Trip> complete(int id) async => _trip(await _call('POST', '/trips/$id/complete'));
  Future<Trip> ack(int id) async => _trip(await _call('POST', '/trips/$id/ack'));
  Future<Trip> notify(int id, String kind) async => _trip(await _call('POST', '/trips/$id/notify', {'kind': kind}));
  Future<Trip> cash(int id, double amount) async => _trip(await _call('POST', '/trips/$id/cash', {'amount': amount}));

  Future<BoardResult> board(int id, String code) async {
    final j = await _call('POST', '/trips/$id/board', {'code': code});
    return BoardResult(j['already'] == true, _trip(j));
  }

  /// صعود يدوي بديل عن مسح التذكرة (يُسجَّل لدى الخادم بعبارة «يدويًا»)
  Future<BoardResult> boardManual(int id) async {
    final j = await _call('POST', '/trips/$id/board-manual', {});
    return BoardResult(j['already'] == true, _trip(j));
  }

  // ---- درب المطار (نفس حساب الكابتن)
  AirportTrip _at(Map<String, dynamic> j) => AirportTrip.fromJson(j['trip'] as Map<String, dynamic>);

  Future<({AirportTrips result, Map<String, dynamic> raw})> airportTrips() async {
    final j = await _call('GET', '/airport/trips');
    List<AirportTrip> map(dynamic l) => (l as List).map((e) => AirportTrip.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    return (result: AirportTrips(map(j['active']), map(j['done']), j['on_duty'] == true), raw: {'active': j['active'], 'done': j['done'], 'on_duty': j['on_duty']});
  }

  Future<AirportTrip> airportTrip(int id) async => _at(await _call('GET', '/airport/trips/$id'));
  Future<AirportTrip> airportStatus(int id, String to, {String note = ''}) async => _at(await _call('POST', '/airport/trips/$id/status', {'to': to, if (note.isNotEmpty) 'note': note}));
  Future<AirportTrip> airportBoard(String code) async => _at(await _call('POST', '/airport/board', {'code': code}));
  Future<bool> airportDuty(bool on) async => (await _call('POST', '/airport/duty', {'on': on}))['on_duty'] == true;
  Future<AirportStats> airportStats() async => AirportStats.fromJson(await _call('GET', '/airport/stats'));

  Future<Stats> stats() async => Stats.fromJson(await _call('GET', '/stats'));

  /// استغاثة: تصل الإدارة فورًا مع الموقع إن توفّر. تعيد true إن كانت مكررة خلال 10 دقائق.
  Future<bool> sos(int id, {double? lat, double? lng}) async {
    final j = await _call('POST', '/trips/$id/sos', {if (lat != null) 'lat': lat, if (lng != null) 'lng': lng});
    return j['repeat'] == true;
  }

  Future<void> pos(int id, double lat, double lng, double? acc) async {
    await _call('POST', '/trips/$id/pos', {'lat': lat, 'lng': lng, if (acc != null) 'acc': acc});
  }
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
