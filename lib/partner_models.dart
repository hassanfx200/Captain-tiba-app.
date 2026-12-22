/// نماذج واجهة الشريك الموحَّدة (/api/partner). الأرقام تصل أحيانًا نصوصًا، والخرائط الفارغة قد تصل [] من PHP، فكل قراءة دفاعية.
num _n(dynamic v) => v is num ? v : (num.tryParse('${v ?? 0}') ?? 0);
String _s(dynamic v) => v == null ? '' : '$v';
Map<String, dynamic> _m(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<dynamic> _l(dynamic v) => v is List ? v : const [];

class Bal {
  final double balance, credit, debit;
  const Bal(this.balance, this.credit, this.debit);
}

Map<String, Bal> parseBalances(dynamic j) {
  final out = <String, Bal>{};
  _m(j).forEach((k, v) {
    final m = _m(v);
    out[k] = Bal(_n(m['balance']).toDouble(), _n(m['credit']).toDouble(), _n(m['debit']).toDouble());
  });
  return out;
}

class PartnerPay {
  final int id, partyId;
  final double amount;
  final String currency, method, note, status, replyNote, at, party, partyType;
  final bool incoming;
  const PartnerPay({
    required this.id, required this.partyId, required this.amount, required this.currency, required this.method,
    required this.note, required this.status, required this.replyNote, required this.at, required this.party,
    required this.partyType, required this.incoming,
  });
  factory PartnerPay.fromJson(Map<String, dynamic> j) => PartnerPay(
        id: _n(j['id']).toInt(),
        partyId: _n(j['party_id']).toInt(),
        amount: _n(j['amount']).toDouble(),
        currency: _s(j['currency']),
        method: _s(j['method']),
        note: _s(j['note']),
        status: _s(j['status']),
        replyNote: _s(j['reply_note']),
        at: _s(j['at']),
        party: _s(j['party']),
        partyType: _s(j['party_type']),
        incoming: j['incoming'] == true,
      );
}

class SeriesPoint {
  final String date;
  final double value;
  const SeriesPoint(this.date, this.value);
}

class OwnerRow {
  final int id, vehicles, drivers;
  final String name, phone, lastLogin;
  final bool active;
  final Map<String, Bal> balances;
  const OwnerRow({
    required this.id, required this.vehicles, required this.drivers, required this.name, required this.phone,
    required this.lastLogin, required this.active, required this.balances,
  });
  factory OwnerRow.fromJson(Map<String, dynamic> j) => OwnerRow(
        id: _n(j['id']).toInt(),
        vehicles: _n(j['vehicles']).toInt(),
        drivers: _n(j['drivers']).toInt(),
        name: _s(j['name']),
        phone: _s(j['phone']),
        lastLogin: _s(j['last_login']),
        active: j['active'] == true,
        balances: parseBalances(j['balances']),
      );
}

class CaptainRow {
  final int id;
  final String name, phone;
  final bool active, self;
  final Map<String, Bal> balances;
  const CaptainRow({required this.id, required this.name, required this.phone, required this.active, required this.self, required this.balances});
  factory CaptainRow.fromJson(Map<String, dynamic> j) => CaptainRow(
        id: _n(j['id']).toInt(),
        name: _s(j['name']),
        phone: _s(j['phone']),
        active: j['active'] != false,
        self: j['self'] == true,
        balances: parseBalances(j['balances']),
      );
}

class Finance {
  final String role;
  final Map<String, Bal> balances;
  final List<PartnerPay> toConfirm, awaiting, payments;
  final List<OwnerRow> partners;
  final List<CaptainRow> captains;
  final double? companyDue;
  final Map<String, List<SeriesPoint>> series;
  const Finance({
    required this.role, required this.balances, required this.toConfirm, required this.awaiting, required this.payments,
    required this.partners, required this.captains, required this.companyDue, required this.series,
  });

  factory Finance.fromJson(Map<String, dynamic> j) {
    final p = _m(j['pending']);
    final ser = <String, List<SeriesPoint>>{};
    _m(j['series']).forEach((k, v) {
      ser[k] = _l(v).map((e) => SeriesPoint(_s(_m(e)['date']), _n(_m(e)['value']).toDouble())).toList();
    });
    final co = _m(j['company'])['due'];
    return Finance(
      role: _s(j['role']),
      balances: parseBalances(j['balances']),
      toConfirm: _l(p['to_confirm']).map((e) => PartnerPay.fromJson(_m(e))).toList(),
      awaiting: _l(p['awaiting']).map((e) => PartnerPay.fromJson(_m(e))).toList(),
      payments: _l(j['payments']).map((e) => PartnerPay.fromJson(_m(e))).toList(),
      partners: _l(j['partners']).map((e) => OwnerRow.fromJson(_m(e))).toList(),
      captains: _l(j['captains']).map((e) => CaptainRow.fromJson(_m(e))).toList(),
      companyDue: co == null ? null : _n(co).toDouble(),
      series: ser,
    );
  }
}

class StRow {
  final String date, kind, memo, party;
  final double inn, out, balance;
  const StRow(this.date, this.kind, this.memo, this.party, this.inn, this.out, this.balance);
}

class StCurrency {
  final String currency;
  final double opening, closing;
  final List<StRow> rows;
  const StCurrency(this.currency, this.opening, this.closing, this.rows);
}

class PartnerStatement {
  final String from, to;
  final List<StCurrency> currencies;
  const PartnerStatement(this.from, this.to, this.currencies);

  factory PartnerStatement.fromJson(Map<String, dynamic> j) {
    final s = _m(j['statement']);
    final cur = <StCurrency>[];
    _m(s['currencies']).forEach((k, v) {
      final m = _m(v);
      cur.add(StCurrency(
        k,
        _n(m['opening']).toDouble(),
        _n(m['closing']).toDouble(),
        _l(m['rows'])
            .map((e) => _m(e))
            .map((r) => StRow(_s(r['date']), _s(r['kind']), _s(r['memo']), _s(r['party']), _n(r['in']).toDouble(), _n(r['out']).toDouble(), _n(r['balance']).toDouble()))
            .toList(),
      ));
    });
    return PartnerStatement(_s(s['from']), _s(s['to']), cur);
  }
}

class Deal {
  final int id, departureId, seatsSold, seatsTotal, ownerId;
  final int? driverId;
  final String status, mode, currency, note, replyNote, from, to, tripStatus, ownerName, driverName;
  final double price, ownerAmount;
  final double? driverFee, companyAmount, margin;
  final DateTime? departAt, expiresAt;
  final bool accrued, canRespond, canCancel, canAssign;
  const Deal({
    required this.id, required this.departureId, required this.seatsSold, required this.seatsTotal, required this.ownerId,
    required this.driverId, required this.status, required this.mode, required this.currency, required this.note,
    required this.replyNote, required this.from, required this.to, required this.tripStatus, required this.ownerName,
    required this.driverName, required this.price, required this.ownerAmount, required this.driverFee,
    required this.companyAmount, required this.margin, required this.departAt, this.expiresAt, required this.accrued,
    required this.canRespond, required this.canCancel, required this.canAssign,
  });

  factory Deal.fromJson(Map<String, dynamic> j) {
    final co = j['company'];
    return Deal(
      id: _n(j['id']).toInt(),
      departureId: _n(j['departure_id']).toInt(),
      seatsSold: _n(j['seats_sold']).toInt(),
      seatsTotal: _n(j['seats_total']).toInt(),
      ownerId: _n(j['owner_id']).toInt(),
      driverId: j['driver_id'] == null ? null : _n(j['driver_id']).toInt(),
      status: _s(j['status']),
      mode: _s(j['mode']),
      currency: _s(j['currency']),
      note: _s(j['note']),
      replyNote: _s(j['reply_note']),
      from: _s(j['from']),
      to: _s(j['to']),
      tripStatus: _s(j['trip_status']),
      ownerName: _s(j['owner_name']),
      driverName: _s(j['driver_name']),
      price: _n(j['price']).toDouble(),
      ownerAmount: _n(j['owner_amount']).toDouble(),
      driverFee: j['driver_fee'] == null ? null : _n(j['driver_fee']).toDouble(),
      companyAmount: co is Map ? _n(co['amount']).toDouble() : null,
      margin: co is Map ? _n(co['margin']).toDouble() : null,
      departAt: DateTime.tryParse(_s(j['depart_at']))?.toLocal(),
      expiresAt: DateTime.tryParse(_s(j['expires_at']))?.toLocal(),
      accrued: j['accrued'] == true,
      canRespond: j['can_respond'] == true,
      canCancel: j['can_cancel'] == true,
      canAssign: j['can_assign'] == true,
    );
  }

  String get modeLabel => mode == 'per_seat' ? 'للمقعد' : 'للرحلة';
  String get statusLabel => switch (status) {
        'offered' => 'بانتظار الرد',
        'accepted' => accrued ? 'رُحّلت' : 'مقبول',
        'rejected' => 'مرفوض',
        'cancelled' => 'ملغى',
        'expired' => 'انتهت المهلة',
        _ => status,
      };
}

class OwnerDeals {
  final List<Deal> offers, active, past;
  const OwnerDeals(this.offers, this.active, this.past);
}

class OwnerVehicle {
  final int id, seats;
  final String plate, model, color, vehicleClass, licenseExpiry, insuranceExpiry, inspectionExpiry;
  final bool active;
  const OwnerVehicle({
    required this.id, required this.seats, required this.plate, required this.model, required this.color, required this.vehicleClass,
    required this.licenseExpiry, required this.insuranceExpiry, required this.inspectionExpiry, required this.active,
  });
  factory OwnerVehicle.fromJson(Map<String, dynamic> j) => OwnerVehicle(
        id: _n(j['id']).toInt(),
        seats: _n(j['seats']).toInt(),
        plate: _s(j['plate_no']),
        model: _s(j['model']),
        color: _s(j['color']),
        vehicleClass: _s(j['vehicle_class']),
        licenseExpiry: _s(j['license_expiry']),
        insuranceExpiry: _s(j['insurance_expiry']),
        inspectionExpiry: _s(j['inspection_expiry']),
        active: j['active'] != false,
      );
  String get label => [model, plate].where((e) => e.isNotEmpty).join(' — ');
}

class NotifItem {
  final int id;
  final int? refId;
  final String kind, title, body, refType, at;
  final bool read;
  const NotifItem({required this.id, required this.refId, required this.kind, required this.title, required this.body, required this.refType, required this.at, required this.read});
  factory NotifItem.fromJson(Map<String, dynamic> j) => NotifItem(
        id: _n(j['id']).toInt(),
        refId: j['ref_id'] == null ? null : _n(j['ref_id']).toInt(),
        kind: _s(j['kind']),
        title: _s(j['title']),
        body: _s(j['body']),
        refType: _s(j['ref_type']),
        at: _s(j['at']),
        read: j['read'] == true,
      );
}

class Notifs {
  final int unread;
  final List<NotifItem> items;
  const Notifs(this.unread, this.items);
}

class PartnerConfig {
  final String version, minVersion, maintenanceMessage, company, supportPhone, supportEmail, supportWhatsapp;
  final bool maintenance;
  final Map<String, String> urls;
  const PartnerConfig({
    required this.version, required this.minVersion, required this.maintenanceMessage, required this.company, required this.supportPhone,
    required this.supportEmail, required this.supportWhatsapp, required this.maintenance, required this.urls,
  });
  factory PartnerConfig.fromJson(Map<String, dynamic> j) => PartnerConfig(
        version: _s(j['version']),
        minVersion: _s(j['min_app_version']).isEmpty ? '1.0.0' : _s(j['min_app_version']),
        maintenanceMessage: _s(j['maintenance_message']),
        company: _s(j['company']),
        supportPhone: _s(j['support_phone']),
        supportEmail: _s(j['support_email']),
        supportWhatsapp: _s(j['support_whatsapp']),
        maintenance: j['maintenance'] == true,
        urls: {for (final e in _m(j['urls']).entries) e.key: _s(e.value)},
      );
}

/// مقارنة إصدارين بصيغة a.b.c. يعيد true إن كان [a] أقدم من [b].
bool versionLess(String a, String b) {
  List<int> p(String v) {
    final x = v.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    while (x.length < 3) {
      x.add(0);
    }
    return x;
  }

  final x = p(a), y = p(b);
  for (var i = 0; i < 3; i++) {
    if (x[i] != y[i]) return x[i] < y[i];
  }
  return false;
}


/// صف في تحليلات المزوّد (صاحب مركبة أو مسار).
class InsightRow {
  final String label, currency;
  final int trips;
  final double company, owner, margin;
  const InsightRow({required this.label, required this.currency, required this.trips, required this.company, required this.owner, required this.margin});
  factory InsightRow.fromJson(Map<String, dynamic> j) => InsightRow(
        label: _s(j['label']),
        currency: _s(j['currency']),
        trips: _n(j['trips']).toInt(),
        company: _n(j['company']).toDouble(),
        owner: _n(j['owner']).toDouble(),
        margin: _n(j['margin']).toDouble(),
      );
}

class Insights {
  final String from, to;
  final List<InsightRow> byOwner, byRoute;
  final Map<String, InsightRow> totals; // بالعملة
  final int lossTrips;
  const Insights({required this.from, required this.to, required this.byOwner, required this.byRoute, required this.totals, required this.lossTrips});
  factory Insights.fromJson(Map<String, dynamic> j) {
    final i = _m(j['insights']);
    List<InsightRow> rows(dynamic l) => _l(l).map((e) => InsightRow.fromJson(_m(e))).toList();
    final totals = <String, InsightRow>{};
    _m(i['totals']).forEach((cur, v) => totals[cur] = InsightRow.fromJson({..._m(v), 'label': 'الإجمالي', 'currency': cur}));
    return Insights(from: _s(i['from']), to: _s(i['to']), byOwner: rows(i['by_owner']), byRoute: rows(i['by_route']), totals: totals, lossTrips: _n(i['loss_trips']).toInt());
  }
}

/// لقطة شهرية ثابتة لرصيد طرف مع طرف مقابل.
class Closing {
  final String month, party, currency;
  final double opening, inn, out, closing;
  const Closing({required this.month, required this.party, required this.currency, required this.opening, required this.inn, required this.out, required this.closing});
  factory Closing.fromJson(Map<String, dynamic> j) => Closing(
        month: _s(j['month']),
        party: _s(j['party']),
        currency: _s(j['currency']),
        opening: _n(j['opening']).toDouble(),
        inn: _n(j['in']).toDouble(),
        out: _n(j['out']).toDouble(),
        closing: _n(j['closing']).toDouble(),
      );
}


/// كابتن يديره المزوّد/المالك مع نطاق عمله (بين المحافظات / درب المطار / الاثنان).
class ScopeDriver {
  final int id;
  final String name, phone, scope, scopeLabel;
  final String? owner;
  final bool active, scopeSet, airportReady;
  ScopeDriver({required this.id, required this.name, required this.phone, required this.scope, required this.scopeLabel, required this.owner,
      required this.active, required this.scopeSet, required this.airportReady});
  factory ScopeDriver.fromJson(Map<String, dynamic> j) => ScopeDriver(
        id: (j['id'] as num).toInt(), name: '${j['name']}', phone: '${j['phone']}', scope: '${j['scope']}', scopeLabel: '${j['scope_label'] ?? ''}',
        owner: j['owner'] == null ? null : '${j['owner']}', active: j['active'] == true, scopeSet: j['scope_set'] == true, airportReady: j['airport_ready'] == true);
}
