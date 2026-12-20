import 'dart:async';
import 'package:geolocator/geolocator.dart';
import 'api.dart';
import 'config.dart';

enum LocState { off, starting, sharing, denied, serviceOff }

/// مشاركة الموقع أثناء الرحلة. على أندرويد يعمل بإشعار دائم (خدمة أمامية)
/// فيستمر مع قفل الشاشة أو الانتقال لتطبيق آخر. لا يعمل بعد إغلاق التطبيق نهائيًا.
class LocationService {
  final Api api;
  LocationService(this.api);

  StreamSubscription<Position>? _sub;
  Timer? _tick;
  Position? _last;
  int? tripId;
  DateTime _lastSent = DateTime.fromMillisecondsSinceEpoch(0);
  void Function(LocState)? onState;
  LocState state = LocState.off;

  void _set(LocState s) {
    state = s;
    onState?.call(s);
  }

  Future<void> start(int id) async {
    if (tripId == id && _sub != null) return;
    await stop();
    tripId = id;
    _set(LocState.starting);
    if (!await Geolocator.isLocationServiceEnabled()) {
      _set(LocState.serviceOff);
      return;
    }
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
    if (p == LocationPermission.denied || p == LocationPermission.deniedForever) {
      _set(LocState.denied);
      return;
    }
    final settings = AndroidSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 15,
      intervalDuration: const Duration(seconds: 10),
      foregroundNotificationConfig: const ForegroundNotificationConfig(
        notificationTitle: 'أبراج طيبة — رحلة جارية',
        notificationText: 'يُشارك موقعك مع المسافر حتى تُنهي الرحلة.',
        enableWakeLock: true,
      ),
    );
    _sub = Geolocator.getPositionStream(locationSettings: settings).listen(
      (pos) {
        _last = pos;
        _send();
      },
      onError: (_) => _set(LocState.serviceOff),
    );
    // نبضة دورية حتى لو لم يتحرك السائق، ليبقى الموقع طازجًا عند المسافر.
    _tick = Timer.periodic(AppConfig.positionEvery, (_) => _send(force: true));
    _set(LocState.sharing);
  }

  Future<void> _send({bool force = false}) async {
    final id = tripId, pos = _last;
    if (id == null || pos == null) return;
    final now = DateTime.now();
    if (!force && now.difference(_lastSent) < const Duration(seconds: 10)) return;
    _lastSent = now;
    try {
      await api.pos(id, pos.latitude, pos.longitude, pos.accuracy);
    } on ApiError catch (e) {
      if (e.unauthorized) await stop();
      // أخطاء الشبكة العابرة تُتجاهل؛ المحاولة التالية بعد ثوانٍ.
    }
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    _tick?.cancel();
    _tick = null;
    _last = null;
    tripId = null;
    _set(LocState.off);
  }
}
