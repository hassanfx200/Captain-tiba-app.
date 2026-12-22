import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';

class QueuedAction {
  final String type; // start | complete | ack | ontheway | arrived | cash
  final int tripId;
  final double? amount;
  final int at;
  QueuedAction(this.type, this.tripId, {this.amount, int? at}) : at = at ?? DateTime.now().millisecondsSinceEpoch;

  Map<String, dynamic> toJson() => {'t': type, 'id': tripId, 'a': amount, 'at': at};
  factory QueuedAction.fromJson(Map<String, dynamic> j) =>
      QueuedAction('${j['t']}', (j['id'] as num).toInt(), amount: (j['a'] as num?)?.toDouble(), at: (j['at'] as num?)?.toInt());

  String get label => switch (type) {
        'start' => 'بدء الرحلة',
        'complete' => 'إنهاء الرحلة',
        'ack' => 'قبول الرحلة',
        'ontheway' => 'إبلاغ «في الطريق»',
        'arrived' => 'إبلاغ «وصلت»',
        'cash' => 'تسجيل النقد',
        _ => type,
      };
}

/// طابور الإجراءات عند انقطاع الإنترنت. الخادم يتعامل مع التكرار بأمان (start/complete/ack/notify مُتماثلة)،
/// فإعادة الإرسال بعد انقطاع وسط الطلب لا تُنتج ازدواجًا. تُرسل بالترتيب، وتتوقف عند أول انقطاع.
class OfflineQueue extends ChangeNotifier {
  static const _key = 'offline_queue_v1';
  final List<QueuedAction> _items = [];
  bool _flushing = false;
  final List<String> failures = []; // رفضها الخادم نهائيًا (مثلًا ألغيت الرحلة)

  int get length => _items.length;
  /// وصف موجز لما ينتظر الإرسال (للعرض في الشاشة الرئيسية)
  List<String> get labels => _items.map((e) => e.label).toList();
  bool hasFor(int tripId) => _items.any((e) => e.tripId == tripId);
  List<QueuedAction> forTrip(int id) => _items.where((e) => e.tripId == id).toList();

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    try {
      final l = jsonDecode(p.getString(_key) ?? '[]') as List;
      _items
        ..clear()
        ..addAll(l.map((e) => QueuedAction.fromJson(e as Map<String, dynamic>)));
    } catch (_) {
      _items.clear();
    }
    notifyListeners();
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode(_items.map((e) => e.toJson()).toList()));
  }

  Future<void> add(QueuedAction a) async {
    // لا نكرر نفس الإجراء لنفس الرحلة (ضغطتان متتاليتان)
    if (_items.any((e) => e.type == a.type && e.tripId == a.tripId && a.type != 'cash')) return;
    if (a.type == 'cash') _items.removeWhere((e) => e.type == 'cash' && e.tripId == a.tripId);
    _items.add(a);
    await _save();
    notifyListeners();
  }

  Future<void> clear() async {
    _items.clear();
    failures.clear();
    await _save();
    notifyListeners();
  }

  /// يُرسل ما في الطابور. يعيد true إن وُجد ما أُرسل فعلًا (ليُحدَّث العرض).
  Future<bool> flush(Api api) async {
    if (_flushing || _items.isEmpty) return false;
    _flushing = true;
    var any = false;
    try {
      while (_items.isNotEmpty) {
        final a = _items.first;
        try {
          switch (a.type) {
            case 'start':
              await api.start(a.tripId);
            case 'complete':
              await api.complete(a.tripId);
            case 'ack':
              await api.ack(a.tripId);
            case 'ontheway':
              await api.notify(a.tripId, 'ontheway');
            case 'arrived':
              await api.notify(a.tripId, 'arrived');
            case 'cash':
              await api.cash(a.tripId, a.amount ?? 0);
          }
          any = true;
        } on ApiError catch (e) {
          if (e.network) break; // ما زال الإنترنت منقطعًا: نحاول لاحقًا
          if (e.unauthorized) break;
          failures.add('${a.label}: ${e.message}');
        }
        _items.removeAt(0);
        await _save();
        notifyListeners();
      }
    } finally {
      _flushing = false;
    }
    return any;
  }
}
