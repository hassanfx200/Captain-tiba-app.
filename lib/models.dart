class Driver {
  final int id;
  final String name;
  final String phone;
  final String scope; // intercity | airport | both
  final bool airport; // مفعّل لخدمة «درب المطار»
  Driver({required this.id, required this.name, required this.phone, this.scope = 'intercity', this.airport = false});
  factory Driver.fromJson(Map<String, dynamic> j) => Driver(
      id: (j['id'] as num).toInt(), name: '${j['name']}', phone: '${j['phone']}', scope: '${j['scope'] ?? 'intercity'}', airport: j['airport'] == true);
  bool get intercity => scope != 'airport';
}

class Collect {
  final double amount;
  final String currency;
  Collect(this.amount, this.currency);
}

class CashNote {
  final double amount;
  final bool settled;
  CashNote(this.amount, this.settled);
}

class Trip {
  final Map<String, dynamic> raw; // نسخة JSON الأصلية: للتخزين المحلي والتعديل المتفائل دون اتصال
  final int id;
  final String ref, status, statusLabel;
  final String from, to, fromArea, toArea, fromAddress, toAddress;
  final DateTime pickupAt;
  final String passenger, phone, notes, vehicle;
  final int pax, bags;
  final Collect? collect;
  final CashNote? cash;
  final bool shared, canStart, canComplete, canCash, sharingLocation;
  final bool acked, boarded, ontheway, arrived;
  final int? departureId; // رحلة مجدولة مشتركة: يجمع ركابها معًا

  Trip._(this.raw, {
    required this.id, required this.ref, required this.status, required this.statusLabel,
    required this.from, required this.to, required this.fromArea, required this.toArea,
    required this.fromAddress, required this.toAddress, required this.pickupAt,
    required this.passenger, required this.phone, required this.notes, required this.vehicle,
    required this.pax, required this.bags, required this.collect, required this.cash,
    required this.shared, required this.canStart, required this.canComplete, required this.canCash,
    required this.sharingLocation, required this.acked, required this.boarded, required this.ontheway, required this.arrived, required this.departureId,
  });

  static String _s(dynamic v) => v == null ? '' : '$v';

  factory Trip.fromJson(Map<String, dynamic> j) {
    final c = j['collect'];
    final k = j['cash'];
    return Trip._(
      j,
      id: (j['id'] as num).toInt(),
      ref: _s(j['ref']), status: _s(j['status']), statusLabel: _s(j['status_label']),
      from: _s(j['from']), to: _s(j['to']), fromArea: _s(j['from_area']), toArea: _s(j['to_area']),
      fromAddress: _s(j['from_address']), toAddress: _s(j['to_address']),
      pickupAt: DateTime.tryParse(_s(j['pickup_at']))?.toLocal() ?? DateTime.now(),
      passenger: _s(j['passenger']), phone: _s(j['phone']), notes: _s(j['notes']), vehicle: _s(j['vehicle']),
      pax: (j['pax'] as num?)?.toInt() ?? 1, bags: (j['bags'] as num?)?.toInt() ?? 0,
      collect: c is Map ? Collect((c['amount'] as num).toDouble(), _s(c['currency'])) : null,
      cash: k is Map ? CashNote((k['amount'] as num).toDouble(), k['settled'] == true) : null,
      shared: j['shared'] == true, canStart: j['can_start'] == true, canComplete: j['can_complete'] == true,
      canCash: j['can_cash'] == true, sharingLocation: j['sharing_location'] == true,
      acked: j['acked'] == true, boarded: j['boarded'] == true, ontheway: j['ontheway'] == true, arrived: j['arrived'] == true,
      departureId: j['departure_id'] == null ? null : (j['departure_id'] as num).toInt(),
    );
  }

  /// تعديل محلي متفائل (دون اتصال). يُستبدل بالنسخة الحقيقية عند أول مزامنة.
  Trip patched(Map<String, dynamic> patch) => Trip.fromJson({...raw, ...patch});

  String get fromLine => [from, if (fromArea.isNotEmpty) fromArea].join(' — ');
  String get toLine => [to, if (toArea.isNotEmpty) toArea].join(' — ');
}

class TripsResult {
  final List<Trip> active;
  final List<Trip> done;
  final bool cached;
  TripsResult(this.active, this.done, {this.cached = false});
}

class Amount {
  final String currency;
  final double total;
  final double? earn;
  Amount(this.currency, this.total, this.earn);
}

class PeriodStat {
  final int trips;
  final List<Amount> amounts;
  PeriodStat(this.trips, this.amounts);
}

class RatingNote {
  final int stars;
  final String comment;
  RatingNote(this.stars, this.comment);
}

class Stats {
  final double payPct;
  final Map<String, PeriodStat> periods;
  final List<Amount> cashPending;
  final int ratingCount;
  final double? ratingAvg;
  final List<RatingNote> recent;
  Stats(this.payPct, this.periods, this.cashPending, this.ratingCount, this.ratingAvg, this.recent);

  factory Stats.fromJson(Map<String, dynamic> j) {
    List<Amount> amounts(dynamic l) => (l as List)
        .map((e) => Amount('${e['currency']}', (e['total'] as num? ?? e['amount'] as num).toDouble(), (e['earn'] as num?)?.toDouble()))
        .toList();
    final per = <String, PeriodStat>{};
    (j['periods'] as Map<String, dynamic>).forEach((k, v) {
      per[k] = PeriodStat((v['trips'] as num).toInt(), amounts(v['amounts']));
    });
    final r = j['rating'] as Map<String, dynamic>;
    return Stats(
      (j['pay_pct'] as num).toDouble(),
      per,
      amounts(j['cash_pending']),
      (r['count'] as num).toInt(),
      (r['avg'] as num?)?.toDouble(),
      (r['recent'] as List).map((e) => RatingNote((e['stars'] as num).toInt(), '${e['comment']}')).toList(),
    );
  }
}

class BoardResult {
  final bool already;
  final Trip trip;
  BoardResult(this.already, this.trip);
}


/// رحلة «درب المطار» كما يراها الكابتن.
class AirportTrip {
  final int id;
  final String ref, status, statusLabel, direction, directionLabel, airport, airportCode, from, to, meetingPoint, placeDetails, passenger, phone, notes, flightNo;
  final DateTime pickupAt;
  final int pax, bags, freeWaitMin;
  final Collect? collect, payout;
  final bool boarded, canBoardScan;
  final List<String> next;
  final String navPickup, navAirport;
  AirportTrip({
    required this.id, required this.ref, required this.status, required this.statusLabel, required this.direction, required this.directionLabel,
    required this.airport, required this.airportCode, required this.from, required this.to, required this.meetingPoint, required this.placeDetails,
    required this.passenger, required this.phone, required this.notes, required this.flightNo, required this.pickupAt, required this.pax, required this.bags,
    required this.freeWaitMin, required this.collect, required this.payout, required this.boarded, required this.canBoardScan, required this.next,
    required this.navPickup, required this.navAirport,
  });
  static Collect? _c(dynamic v) => v is Map ? Collect(((v['amount'] ?? 0) as num).toDouble(), '${v['currency'] ?? 'IQD'}') : null;
  factory AirportTrip.fromJson(Map<String, dynamic> j) {
    final nav = j['nav'] is Map ? Map<String, dynamic>.from(j['nav'] as Map) : <String, dynamic>{};
    String s(String k) => '${j[k] ?? ''}';
    int n(String k) => j[k] is num ? (j[k] as num).toInt() : 0;
    return AirportTrip(
      id: n('id'), ref: s('ref'), status: s('status'), statusLabel: s('status_label'), direction: s('direction'), directionLabel: s('direction_label'),
      airport: s('airport'), airportCode: s('airport_code'), from: s('from'), to: s('to'), meetingPoint: s('meeting_point'), placeDetails: s('place_details'),
      passenger: s('passenger'), phone: s('phone'), notes: s('notes'), flightNo: s('flight_no'),
      pickupAt: DateTime.tryParse(s('pickup_at'))?.toLocal() ?? DateTime.now(), pax: n('pax'), bags: n('bags'), freeWaitMin: n('free_wait_min'),
      collect: _c(j['collect']), payout: _c(j['payout']), boarded: j['boarded'] == true, canBoardScan: j['can_board_scan'] == true,
      next: j['next'] is List ? (j['next'] as List).map((e) => '$e').toList() : const [], navPickup: '${nav['pickup'] ?? ''}', navAirport: '${nav['airport'] ?? ''}',
    );
  }
}

class AirportTrips {
  final List<AirportTrip> active, done;
  final bool onDuty;
  AirportTrips(this.active, this.done, this.onDuty);
}

class AirportStats {
  final int monthTrips;
  final Map<String, double> earned, balance;
  final bool onDuty, collectsCash;
  final String vehicle;
  AirportStats(this.monthTrips, this.earned, this.balance, this.onDuty, this.collectsCash, this.vehicle);
  static Map<String, double> _m(dynamic v) => v is Map ? {for (final e in v.entries) '${e.key}': (e.value as num).toDouble()} : <String, double>{};
  factory AirportStats.fromJson(Map<String, dynamic> j) => AirportStats(
      (j['month_trips'] as num? ?? 0).toInt(), _m(j['month_earned']), _m(j['balance']), j['on_duty'] == true, j['collects_cash'] == true, '${j['vehicle'] ?? ''}');
}
