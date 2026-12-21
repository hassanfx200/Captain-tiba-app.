import 'dart:convert';
import 'dart:io';
import 'package:abraj_driver/api.dart' show ApiError;
import 'package:abraj_driver/provider/provider_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// ردود حقيقية التُقطت من خادم 1.25.0 المحلي (بيانات تجريبية): test/fixtures/*.json
Map<String, dynamic> fx(String n) => jsonDecode(File('test/fixtures/$n.json').readAsStringSync()) as Map<String, dynamic>;

http.Response jsonRes(Object body, [int code = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), code, headers: {'content-type': 'application/json; charset=utf-8'});

void main() {
  group('تحليل الردود الحقيقية', () {
    test('الدخول', () {
      final j = fx('login');
      final p = ProviderInfo.fromJson(j['provider'] as Map<String, dynamic>);
      expect(p.carrierId, 43);
      expect(p.name, contains('الفرات'));
      expect(p.phone, isNotEmpty);
    });

    test('الرئيسية: الأعداد والمستحق بكل عملة', () {
      final h = PHome.fromJson(fx('home'));
      expect(h.pending, 1);
      expect(h.upcoming, 35);
      expect(h.unassigned, 0);
      expect(h.due['IQD'], 2876250.0);
      expect(h.due['USD'], 0.0);
    });

    test('الرحلات: الطلبات والقادمة والسابقة', () {
      final t = ProviderApi.parseTrips(fx('trips'));
      expect(t.requests.length, 1);
      expect(t.upcoming.length, 35);
      expect(t.past.length, 51);
      final r = t.requests.first;
      expect(r.canRespond, isTrue);
      expect(r.canAssign, isFalse);
      expect(r.providerStatus, 'pending');
      expect(r.from, isNotEmpty);
      expect(r.departAt.year, 2026);
      // الرحلة المقبولة المسنَدة تحمل سائقًا ومركبة
      final assigned = t.upcoming.firstWhere((x) => x.driver != null);
      expect(assigned.driver!.name, isNotEmpty);
      expect(assigned.vehicle, isNotNull);
      expect(assigned.canAssign, isTrue);
    });

    test('تفاصيل الرحلة: الركاب والتكلفة التقديرية', () {
      final t = PTrip.fromJson(fx('trip')['trip'] as Map<String, dynamic>);
      expect(t.detailed, isTrue);
      expect(t.passengers.length, 3);
      expect(t.passengers.fold<int>(0, (a, p) => a + p.pax), greaterThan(0));
      expect(t.costAmount, 120000.0);
      expect(t.costCurrency, 'IQD');
      expect(t.driver!.id, 81);
      expect(t.vehicle!.plate, isNotEmpty);
    });

    test('قائمة الرحلات لا تحمل الركاب (detailed=false)', () {
      final t = ProviderApi.parseTrips(fx('trips'));
      expect(t.upcoming.first.detailed, isFalse);
      expect(t.upcoming.first.costAmount, isNull);
    });

    test('الأسطول', () {
      final j = fx('fleet');
      final v = (j['vehicles'] as List).map((e) => PVehicle.fromJson(e as Map<String, dynamic>)).toList();
      final d = (j['drivers'] as List).map((e) => PDriver.fromJson(e as Map<String, dynamic>)).toList();
      expect(v, isNotEmpty);
      expect(d, isNotEmpty);
      expect(v.first.seats, greaterThan(0));
      expect(v.first.label, isNotEmpty);
    });

    test('كشف الحساب بحركات', () {
      final s = ProviderApi.parseStatement(fx('statement'));
      expect(s.currencies.length, 1);
      final iqd = s.currencies.first;
      expect(iqd.currency, 'IQD');
      expect(iqd.due, 2876250.0);
      expect(iqd.rows, isNotEmpty);
      expect(iqd.rows.every((r) => r.owed >= 0 && r.paid >= 0), isTrue);
    });

    test('كشف الحساب الفارغ: currencies قائمة [] لا كائن', () {
      final s = ProviderApi.parseStatement({'ok': true, 'from': '2026-01-01', 'to': '2026-12-31', 'currencies': [], 'payments': []});
      expect(s.currencies, isEmpty);
      expect(s.payments, isEmpty);
    });
  });

  group('طلبات HTTP (MockClient)', () {
    test('الدخول يرسل JSON صحيحًا إلى /api/provider/login بلا Authorization', () async {
      late http.Request seen;
      final api = ProviderApi('https://example.test/', null, MockClient((req) async {
        seen = req;
        return jsonRes(fx('login'));
      }));
      final r = await api.login('0775', 'pw', 'android');
      expect(seen.method, 'POST');
      expect(seen.url.toString(), 'https://example.test/api/provider/login');
      expect(seen.headers.containsKey('Authorization'), isFalse);
      expect(jsonDecode(seen.body), {'phone': '0775', 'password': 'pw', 'device': 'android'});
      expect(r.provider.carrierId, 43);
    });

    test('الرمز يُرسل Bearer، والرحلات تُحلَّل', () async {
      late http.Request seen;
      final api = ProviderApi('https://example.test', 'tok123', MockClient((req) async {
        seen = req;
        return jsonRes(fx('trips'));
      }));
      final r = await api.trips();
      expect(seen.url.path, '/api/provider/trips');
      expect(seen.headers['Authorization'], 'Bearer tok123');
      expect(r.result.upcoming.length, 35);
      expect(r.raw.keys, containsAll(['requests', 'upcoming', 'past']));
    });

    test('الرفض: الجسم accept=false مع السبب، والرد rejected يعطي null', () async {
      late http.Request seen;
      final api = ProviderApi('https://example.test', 't', MockClient((req) async {
        seen = req;
        return jsonRes({'ok': true, 'rejected': true});
      }));
      final r = await api.respond(77, false, 'لا تتوفر مركبة');
      expect(seen.url.path, '/api/provider/trips/77/respond');
      expect(jsonDecode(seen.body), {'accept': false, 'note': 'لا تتوفر مركبة'});
      expect(r, isNull);
    });

    test('القبول يعيد الرحلة', () async {
      final api = ProviderApi('https://example.test', 't', MockClient((req) async => jsonRes(fx('trip'))));
      final r = await api.respond(524, true);
      expect(r, isNotNull);
      expect(r!.id, 524);
    });

    test('التعيين يرسل driver_id و vehicle_id، ويحذف vehicle_id إن كانت null', () async {
      final bodies = <Map<String, dynamic>>[];
      final api = ProviderApi('https://example.test', 't', MockClient((req) async {
        bodies.add(jsonDecode(req.body) as Map<String, dynamic>);
        expect(req.url.path, '/api/provider/trips/524/assign');
        return jsonRes(fx('trip'));
      }));
      await api.assign(524, 81, 19);
      await api.assign(524, 81, null);
      expect(bodies[0], {'driver_id': 81, 'vehicle_id': 19});
      expect(bodies[1], {'driver_id': 81});
    });

    test('الكشف يمرّر from و to في الاستعلام', () async {
      late http.Request seen;
      final api = ProviderApi('https://example.test', 't', MockClient((req) async {
        seen = req;
        return jsonRes(fx('statement'));
      }));
      await api.statement(from: '2026-01-01', to: '2026-12-31');
      expect(seen.url.queryParameters, {'from': '2026-01-01', 'to': '2026-12-31'});
    });

    test('401 يصير unauthorized ليخرج التطبيق محليًا', () async {
      final api = ProviderApi('https://example.test', 'bad', MockClient((req) async => jsonRes({'ok': false, 'error': 'انتهت الجلسة'}, 401)));
      await expectLater(api.home(), throwsA(isA<ApiError>().having((e) => e.unauthorized, 'unauthorized', isTrue)));
    });

    test('422 برسالة الخادم لا unauthorized', () async {
      final api = ProviderApi('https://example.test', 't', MockClient((req) async => jsonRes({'ok': false, 'error': 'اكتب سبب الرفض.'}, 422)));
      await expectLater(
          api.respond(1, false, ''),
          throwsA(isA<ApiError>().having((e) => e.message, 'message', 'اكتب سبب الرفض.').having((e) => e.unauthorized, 'unauthorized', isFalse)));
    });

    test('انقطاع الشبكة يُعامل كـ network لا رفضًا', () async {
      final api = ProviderApi('https://example.test', 't', MockClient((req) async => throw http.ClientException('down')));
      await expectLater(api.trips(), throwsA(isA<ApiError>().having((e) => e.network, 'network', isTrue)));
    });
  });
}
