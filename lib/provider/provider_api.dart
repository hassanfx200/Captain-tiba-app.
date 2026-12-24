import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../api.dart' show ApiError;
import '../config.dart';

num _n(dynamic v) => v is num ? v : (num.tryParse('${v ?? 0}') ?? 0);
String _s(dynamic v) => v == null ? '' : '$v';

class ProviderInfo {
  final int id, carrierId;
  final String name, phone, carrier;
  ProviderInfo({required this.id, required this.carrierId, required this.name, required this.phone, required this.carrier});
  factory ProviderInfo.fromJson(Map<String, dynamic> j) => ProviderInfo(
        id: _n(j['id']).toInt(),
        carrierId: _n(j['carrier_id']).toInt(),
        name: _s(j['name']),
        phone: _s(j['phone']),
        carrier: _s(j['carrier']),
      );
}

class PDriver {
  final int id;
  final String name, phone, plate, model;
  final int? vehicleId;
  PDriver({required this.id, required this.name, required this.phone, this.vehicleId, this.plate = '', this.model = ''});
  factory PDriver.fromJson(Map<String, dynamic> j) => PDriver(
        id: _n(j['id']).toInt(),
        name: _s(j['name']),
        phone: _s(j['phone']),
        vehicleId: j['vehicle_id'] == null ? null : _n(j['vehicle_id']).toInt(),
        plate: _s(j['plate']),
        model: _s(j['model']),
      );
}

class PVehicle {
  final int id, seats;
  final String plate, model, color, vehicleClass;
  final bool active;
  final String licenseExpiry, insuranceExpiry, inspectionExpiry;
  PVehicle({
    required this.id, required this.seats, required this.plate, required this.model, required this.color,
    required this.vehicleClass, required this.active, required this.licenseExpiry, required this.insuranceExpiry,
    required this.inspectionExpiry,
  });
  factory PVehicle.fromJson(Map<String, dynamic> j) => PVehicle(
        id: _n(j['id']).toInt(),
        seats: _n(j['seats']).toInt(),
        plate: _s(j['plate']),
        model: _s(j['model']),
        color: _s(j['color']),
        vehicleClass: _s(j['class']),
        active: j['active'] == true,
        licenseExpiry: _s(j['license_expiry']),
        insuranceExpiry: _s(j['insurance_expiry']),
        inspectionExpiry: _s(j['inspection_expiry']),
      );
  String get label => [model, plate].where((e) => e.isNotEmpty).join(' — ');
}

class PPassenger {
  final String name, phone, status;
  final int pax, bags;
  PPassenger({required this.name, required this.phone, required this.status, required this.pax, required this.bags});
  factory PPassenger.fromJson(Map<String, dynamic> j) => PPassenger(
        name: _s(j['name']),
        phone: _s(j['phone']),
        status: _s(j['status']),
        pax: _n(j['pax']).toInt(),
        bags: _n(j['bags']).toInt(),
      );
}

class PTrip {
  final int id, seatsTotal, seatsSold;
  final String from, to, status, providerStatus, note;
  final DateTime departAt;
  final PDriver? driver;
  final ({int id, String plate, String model, String color})? vehicle;
  final bool canRespond, canAssign;
  final List<PPassenger> passengers;
  final double? costAmount;
  final String costCurrency;
  final bool detailed; // جاءت من شاشة التفاصيل (فيها الركاب والتكلفة)

  PTrip({
    required this.id, required this.seatsTotal, required this.seatsSold, required this.from, required this.to,
    required this.status, required this.providerStatus, required this.note, required this.departAt, required this.driver,
    required this.vehicle, required this.canRespond, required this.canAssign, required this.passengers,
    required this.costAmount, required this.costCurrency, required this.detailed,
  });

  factory PTrip.fromJson(Map<String, dynamic> j) {
    final d = j['driver'];
    final v = j['vehicle'];
    final c = j['cost'];
    final pax = j['passengers'];
    return PTrip(
      id: _n(j['id']).toInt(),
      seatsTotal: _n(j['seats_total']).toInt(),
      seatsSold: _n(j['seats_sold']).toInt(),
      from: _s(j['from']),
      to: _s(j['to']),
      status: _s(j['status']),
      providerStatus: _s(j['provider_status']),
      note: _s(j['note']),
      departAt: DateTime.tryParse(_s(j['depart_at']))?.toLocal() ?? DateTime.now(),
      driver: d is Map<String, dynamic> ? PDriver.fromJson(d) : null,
      vehicle: v is Map<String, dynamic>
          ? (id: _n(v['id']).toInt(), plate: _s(v['plate']), model: _s(v['model']), color: _s(v['color']))
          : null,
      canRespond: j['can_respond'] == true,
      canAssign: j['can_assign'] == true,
      passengers: pax is List ? pax.map((e) => PPassenger.fromJson(e as Map<String, dynamic>)).toList() : const [],
      costAmount: c is Map ? _n(c['amount']).toDouble() : null,
      costCurrency: c is Map ? _s(c['currency']) : '',
      detailed: pax is List,
    );
  }
}

class PTrips {
  final List<PTrip> requests, upcoming, past;
  final bool cached;
  PTrips(this.requests, this.upcoming, this.past, {this.cached = false});
  bool get isEmpty => requests.isEmpty && upcoming.isEmpty && past.isEmpty;
}

class PHome {
  final int pending, upcoming, unassigned;
  final Map<String, double> due;
  PHome(this.pending, this.upcoming, this.unassigned, this.due);
  factory PHome.fromJson(Map<String, dynamic> j) {
    final d = j['due'];
    return PHome(
      _n(j['pending']).toInt(),
      _n(j['upcoming']).toInt(),
      _n(j['unassigned']).toInt(),
      d is Map ? {for (final e in d.entries) '${e.key}': _n(e.value).toDouble()} : <String, double>{},
    );
  }
}

class PFleet {
  final List<PVehicle> vehicles;
  final List<PDriver> drivers;
  PFleet(this.vehicles, this.drivers);
}

class PStatementRow {
  final String date, memo;
  final double owed, paid, balance;
  PStatementRow(this.date, this.memo, this.owed, this.paid, this.balance);
}

class PCurrencyStatement {
  final String currency;
  final double due, opening, closing, totalDue, totalPaid;
  final List<PStatementRow> rows;
  PCurrencyStatement(this.currency, this.due, this.opening, this.closing, this.totalDue, this.totalPaid, this.rows);
}

class PPayment {
  final String voucher, currency, at;
  final double amount;
  PPayment(this.voucher, this.amount, this.currency, this.at);
}

class PStatement {
  final String from, to;
  final List<PCurrencyStatement> currencies;
  final List<PPayment> payments;
  PStatement(this.from, this.to, this.currencies, this.payments);
}

/// عميل واجهة المزوّد (/api/provider). نفس أسلوب عميل الكابتن: لا يخزّن شيئًا، والجلسة تُحقن من الخارج.
class ProviderApi {
  String baseUrl;
  String? token;
  final http.Client _http;
  /// [client] للاختبار فقط (MockClient)؛ في التطبيق يُستعمل العميل الافتراضي.
  ProviderApi(this.baseUrl, [this.token, http.Client? client]) : _http = client ?? http.Client();

  Uri _u(String p, [Map<String, String>? q]) =>
      Uri.parse('${baseUrl.replaceAll(RegExp(r'/+$'), '')}/api/provider$p').replace(queryParameters: q);

  Future<Map<String, dynamic>> _call(String method, String path, {Map<String, dynamic>? body, Map<String, String>? query}) async {
    final headers = {
      'Accept': 'application/json',
      'Content-Type': 'application/json; charset=utf-8',
      if (token != null) 'Authorization': 'Bearer $token',
    };
    http.Response r;
    try {
      final u = _u(path, query);
      final f = method == 'GET'
          ? _http.get(u, headers: headers)
          : _http.post(u, headers: headers, body: jsonEncode(body ?? {}));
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

  Future<({String token, ProviderInfo provider})> login(String phone, String password, String device) async {
    final j = await _call('POST', '/login', body: {'phone': phone, 'password': password, 'device': device});
    return (token: '${j['token']}', provider: ProviderInfo.fromJson(j['provider'] as Map<String, dynamic>));
  }

  Future<void> logout() async {
    try {
      await _call('POST', '/logout');
    } catch (_) {/* الخروج المحلي يكفي إن تعذّر الخادم */}
  }

  Future<PHome> home() async => PHome.fromJson(await _call('GET', '/home'));

  /// يعيد الرحلات مع JSON الخام ليحفظه التطبيق للعرض دون اتصال.
  Future<({PTrips result, Map<String, dynamic> raw})> trips() async {
    final j = await _call('GET', '/trips');
    return (result: parseTrips(j), raw: {'requests': j['requests'], 'upcoming': j['upcoming'], 'past': j['past']});
  }

  static PTrips parseTrips(Map<String, dynamic> j, {bool cached = false}) {
    List<PTrip> m(dynamic l) => l is List ? l.map((e) => PTrip.fromJson(e as Map<String, dynamic>)).toList() : <PTrip>[];
    return PTrips(m(j['requests']), m(j['upcoming']), m(j['past']), cached: cached);
  }

  Future<PTrip> trip(int id) async => PTrip.fromJson((await _call('GET', '/trips/$id'))['trip'] as Map<String, dynamic>);

  /// بعد القبول تعود الرحلة. بعد الرفض تعود null (الرحلة رجعت للإدارة ولم تعد لك).
  Future<PTrip?> respond(int id, bool accept, [String note = '']) async {
    final j = await _call('POST', '/trips/$id/respond', body: {'accept': accept, 'note': note});
    if (j['rejected'] == true) return null;
    return PTrip.fromJson(j['trip'] as Map<String, dynamic>);
  }

  Future<PTrip> assign(int id, int driverId, int? vehicleId) async {
    final j = await _call('POST', '/trips/$id/assign', body: {'driver_id': driverId, if (vehicleId != null) 'vehicle_id': vehicleId});
    return PTrip.fromJson(j['trip'] as Map<String, dynamic>);
  }

  Future<PFleet> fleet() async {
    final j = await _call('GET', '/fleet');
    final v = (j['vehicles'] as List? ?? const []).map((e) => PVehicle.fromJson(e as Map<String, dynamic>)).toList();
    final d = (j['drivers'] as List? ?? const []).map((e) => PDriver.fromJson(e as Map<String, dynamic>)).toList();
    return PFleet(v, d);
  }

  Future<PStatement> statement({String? from, String? to}) async =>
      parseStatement(await _call('GET', '/statement', query: {if (from != null) 'from': from, if (to != null) 'to': to}));

  /// currencies كائن مفاتيحه العملات، أو قائمة فارغة [] عند عدم وجود حركات (هكذا يشفّرها PHP).
  static PStatement parseStatement(Map<String, dynamic> j) {
    final cur = <PCurrencyStatement>[];
    final c = j['currencies'];
    if (c is Map) {
      for (final e in c.entries) {
        final m = e.value as Map<String, dynamic>;
        final rows = (m['rows'] as List? ?? const [])
            .map((r) => r as Map<String, dynamic>)
            .map((r) => PStatementRow(_s(r['date']), _s(r['memo']), _n(r['owed']).toDouble(), _n(r['paid']).toDouble(), _n(r['balance']).toDouble()))
            .toList();
        cur.add(PCurrencyStatement('${e.key}', _n(m['due']).toDouble(), _n(m['opening']).toDouble(), _n(m['closing']).toDouble(),
            _n(m['total_due']).toDouble(), _n(m['total_paid']).toDouble(), rows));
      }
    }
    final pay = (j['payments'] as List? ?? const [])
        .map((p) => p as Map<String, dynamic>)
        .map((p) => PPayment(_s(p['voucher']), _n(p['amount']).toDouble(), _s(p['currency']), _s(p['at'])))
        .toList();
    return PStatement(_s(j['from']), _s(j['to']), cur, pay);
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
