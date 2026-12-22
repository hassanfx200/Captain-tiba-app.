import 'dart:convert';
import 'dart:io';
import 'package:partner/api.dart' show ApiError;
import 'package:partner/models.dart' show AirportTrip, AirportStats, Driver;
import 'package:partner/partner_api.dart';
import 'package:partner/partner_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// ردود حقيقية التُقطت من خادم 1.37.0 المحلي (بيانات تجريبية): test/fixtures/partner_*.json
Map<String, dynamic> fx(String n) => jsonDecode(File('test/fixtures/$n.json').readAsStringSync()) as Map<String, dynamic>;
http.Response jsonRes(Object body, [int code = 200]) => http.Response.bytes(utf8.encode(jsonEncode(body)), code, headers: {'content-type': 'application/json; charset=utf-8'});

PartnerApi apiWith(Map<String, dynamic> body, {int code = 200, void Function(http.Request)? spy}) =>
    PartnerApi('https://x.test', 'tok', MockClient((r) async {
      spy?.call(r);
      return jsonRes(body, code);
    }));

void main() {
  airportTests();
  group('تحليل الردود الحقيقية', () {
    test('الإعدادات العامة', () {
      final c = PartnerConfig.fromJson(fx('partner_config'));
      expect(c.maintenance, false);
      expect(c.minVersion, '1.0.0');
      expect(c.urls['privacy'], endsWith('/privacy'));
      expect(c.urls['deletion'], isNotEmpty);
    });

    test('مقارنة الإصدارات', () {
      expect(versionLess('1.9.0', '2.0.0'), true);
      expect(versionLess('2.0.0', '2.0.0'), false);
      expect(versionLess('2.0.1', '2.0.0'), false);
      expect(versionLess('2', '2.0.1'), true);
    });

    test('مالية صاحب المركبة: رصيد وأجر كابتن وسلسلة يومية', () {
      final f = Finance.fromJson(fx('partner_finance_owner'));
      expect(f.role, 'owner');
      expect(f.balances['IQD']!.balance, 58000);
      expect(f.captains.single.balances['IQD']!.balance, -12000);
      expect(f.series['IQD'], isNotEmpty);
      expect(f.payments.single.incoming, true);
      expect(f.companyDue, isNull);
    });

    test('مالية المزوّد: سالب لأنه مدين لصاحب المركبة', () {
      final f = Finance.fromJson(fx('partner_finance_provider'));
      expect(f.balances['IQD']!.balance, -70000);
      expect(f.partners.single.name, contains('صاحب'));
      expect(f.payments.single.incoming, false);
    });

    test('مالية الكابتن لا تنهار على رد فارغ', () {
      final f = Finance.fromJson(fx('partner_finance_captain'));
      expect(f.role, 'driver');
    });

    test('رد فارغ من PHP ([] بدل {})', () {
      final f = Finance.fromJson({'ok': true, 'role': 'owner', 'balances': [], 'pending': [], 'payments': [], 'series': []});
      expect(f.balances, isEmpty);
      expect(f.series, isEmpty);
      expect(f.toConfirm, isEmpty);
    });

    test('كشف الحساب', () {
      final s = PartnerStatement.fromJson(fx('partner_statement_owner'));
      final c = s.currencies.single;
      expect(c.currency, 'IQD');
      expect(c.closing, 58000);
      expect(c.rows.length, 3);
      expect(c.rows.first.inn, 120000);
      expect(c.rows.last.out, 50000);
      expect(c.rows.last.balance, 58000);
    });

    test('اتفاقيات صاحب المركبة: لا سعر شركة', () {
      final r = fx('partner_deals_owner');
      final d = Deal.fromJson((r['past'] as List).first as Map<String, dynamic>);
      expect(d.mode, 'per_seat');
      expect(d.modeLabel, 'للمقعد');
      expect(d.ownerAmount, 120000);
      expect(d.driverFee, 12000);
      expect(d.accrued, true);
      expect(d.companyAmount, isNull);
      expect(d.margin, isNull);
      expect(d.canRespond, false);
    });

    test('اتفاقيات المزوّد: سعر الشركة والهامش', () {
      final d = Deal.fromJson((fx('partner_deals_provider')['past'] as List).first as Map<String, dynamic>);
      expect(d.companyAmount, 90000);
      expect(d.margin, -30000);
    });

    test('الإشعارات والمركبات والكباتن والملاك', () {
      expect(Notifs, isNotNull);
      final n = fx('partner_notifications_owner');
      final it = NotifItem.fromJson((n['items'] as List).first as Map<String, dynamic>);
      expect(it.kind, 'payment_pending');
      expect(it.read, false);
      final v = OwnerVehicle.fromJson((fx('partner_vehicles_owner')['vehicles'] as List).first as Map<String, dynamic>);
      expect(v.plate, startsWith('OW'));
      expect(v.licenseExpiry, '');
      expect(v.seats, 4);
      final c = CaptainRow.fromJson((fx('partner_captains_owner')['captains'] as List).last as Map<String, dynamic>);
      expect(c.self, false);
      final o = OwnerRow.fromJson((fx('partner_owners_provider')['owners'] as List).first as Map<String, dynamic>);
      expect(o.active, true);
    });
  });

  group('العميل', () {
    test('دخول مزوّد', () async {
      final r = await apiWith(fx('partner_login_provider')).login('0771', 'x', 'android');
      expect(r.role, 'provider');
      expect(r.provider!.carrierId, greaterThan(0));
      expect(r.driverToken, isNull);
    });

    test('دخول صاحب مركبة يحمل رمز الكابتن الذاتي', () async {
      final r = await apiWith(fx('partner_login_owner')).login('0773', 'x', 'android');
      expect(r.role, 'owner');
      expect(r.driverToken, isNotNull);
      expect(r.ownerId, greaterThan(0));
      expect(r.driver!.id, greaterThan(0));
    });

    test('الرمز يُرسل في الترويسة ومسار الدفع صحيح', () async {
      late http.Request seen;
      await apiWith({'ok': true, 'payment_id': 1}, spy: (r) => seen = r).pay(payeeType: 'owner', payeeId: 3, amount: 5000, currency: 'IQD', method: 'cash');
      expect(seen.headers['Authorization'], 'Bearer tok');
      expect(seen.url.path, '/api/partner/pay');
      final b = jsonDecode(seen.body) as Map<String, dynamic>;
      expect(b['payee_type'], 'owner');
      expect(b['amount'], 5000);
    });

    test('401 يصبح unauthorized', () async {
      expect(
        () => apiWith({'ok': false, 'error': 'انتهت'}, code: 401).finance(),
        throwsA(isA<ApiError>().having((e) => e.unauthorized, 'unauthorized', true)),
      );
    });

    test('خطأ تحقق يحمل رسالة الخادم', () async {
      expect(
        () => apiWith({'ok': false, 'error': 'اختر صاحب مركبة فعّالًا من شبكتك.'}, code: 422).offer(1, ownerId: 1, mode: 'per_seat', price: 1),
        throwsA(isA<ApiError>().having((e) => e.message, 'message', contains('صاحب مركبة'))),
      );
    });

    test('انقطاع الشبكة يُصنَّف network', () async {
      final api = PartnerApi('https://x.test', 't', MockClient((_) async => throw http.ClientException('down')));
      expect(() => api.config(), throwsA(isA<ApiError>().having((e) => e.network, 'network', true)));
    });
  });

  group('حزمة 1.38.0: مهلة العرض، التحليلات، الإغلاق الشهري', () {
    List<Deal> deals(String key) => (fx('partner_deals_owner_deadline')[key] as List).map((e) => Deal.fromJson(e as Map<String, dynamic>)).toList();

    test('عرض بمهلة يحمل expiresAt وعرض بلا مهلة بلا قيمة', () {
      final offers = deals('offers');
      final withDeadline = offers.firstWhere((x) => x.expiresAt != null);
      expect(withDeadline.canRespond, true);
      expect(deals('active').every((x) => x.expiresAt == null), true);
    });

    test('حالة expired تُعرض عربيًا', () {
      final j = Map<String, dynamic>.from((fx('partner_deals_owner_deadline')['offers'] as List).first as Map)..['status'] = 'expired';
      expect(Deal.fromJson(j).statusLabel, 'انتهت المهلة');
    });

    test('تحليلات المزوّد من رد حقيقي', () {
      final i = Insights.fromJson(fx('partner_insights_provider'));
      expect(i.byOwner.first.margin, 30000);
      expect(i.byRoute, isNotEmpty);
      expect(i.totals['IQD']!.trips, 1);
      expect(i.totals['IQD']!.margin, 30000);
      expect(i.lossTrips, 0);
    });

    test('الإغلاق الشهري من رد حقيقي', () {
      final l = (fx('partner_closings_owner')['closings'] as List).map((e) => Closing.fromJson(e as Map<String, dynamic>)).toList();
      expect(l.first.month, '2026-01');
      expect(l.first.closing, 100000);
      expect(l.first.inn, 100000);
    });

    test('العرض يرسل respond_hours فقط عند وجود مهلة', () async {
      final seen = <Map<String, dynamic>>[];
      final api = apiWith({'ok': true, 'deal': null}, spy: (r) => seen.add(jsonDecode(r.body) as Map<String, dynamic>));
      await api.offer(1, ownerId: 2, mode: 'fixed_trip', price: 1000);
      await api.offer(1, ownerId: 2, mode: 'fixed_trip', price: 1000, respondHours: 6);
      expect(seen[0].containsKey('respond_hours'), false);
      expect(seen[1]['respond_hours'], 6);
    });

    test('تسجيل جهاز الإشعارات', () async {
      late http.Request seen;
      await apiWith({'ok': true, 'push_enabled': false}, spy: (r) => seen = r).pushRegister('abc');
      expect(seen.url.path, '/api/partner/push/register');
      expect((jsonDecode(seen.body) as Map)['token'], 'abc');
    });
  });
}

void airportTests() {
  group('درب المطار (حساب الكابتن الموحّد)', () {
    test('رحلات المطار وإحصاءاتها', () {
      final j = fx('airport_trips');
      final t = AirportTrip.fromJson(Map<String, dynamic>.from((j['active'] as List).first as Map));
      expect(t.ref, startsWith('TX-'));
      expect(t.next, isNotEmpty);
      expect(t.pax, greaterThan(0));
      final st = AirportStats.fromJson(fx('airport_stats'));
      expect(st.monthTrips, greaterThanOrEqualTo(0));
    });
    test('تسجيل دخول كابتن مطار يحمل النطاق', () {
      final j = fx('partner_login_driver_airport');
      final d = Driver.fromJson(Map<String, dynamic>.from(j['driver'] as Map));
      expect(d.airport, true);
      expect(['airport', 'both'], contains(d.scope));
    });
    test('قائمة نطاق الكباتن لصاحب المركبة', () {
      final l = (fx('partner_drivers_owner')['drivers'] as List).map((e) => ScopeDriver.fromJson(Map<String, dynamic>.from(e as Map))).toList();
      expect(l, isNotEmpty);
      expect(l.first.scopeLabel, isNotEmpty);
    });
  });
}
