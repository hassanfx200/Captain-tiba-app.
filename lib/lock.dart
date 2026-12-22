import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'theme.dart';
import 'widgets/common.dart';

/// قفل التطبيق برمز PIN اختياري (4 أرقام). يُخزَّن ملحًا + بصمة SHA-256 في التخزين الآمن، ولا يُخزَّن الرمز نفسه.
class PinLock {
  static const _s = FlutterSecureStorage();
  static Future<bool> get enabled async {
    try {
      return (await _s.read(key: 'pin_hash')) != null;
    } catch (_) {
      return false;
    }
  }

  static String _hash(String salt, String pin) => sha256.convert(utf8.encode('$salt:$pin')).toString();

  static Future<void> set(String pin) async {
    final salt = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    await _s.write(key: 'pin_salt', value: salt);
    await _s.write(key: 'pin_hash', value: _hash(salt, pin));
  }

  static Future<void> clear() async {
    await _s.delete(key: 'pin_salt');
    await _s.delete(key: 'pin_hash');
  }

  static Future<bool> verify(String pin) async {
    try {
      final salt = await _s.read(key: 'pin_salt') ?? '';
      final h = await _s.read(key: 'pin_hash');
      return h != null && h == _hash(salt, pin);
    } catch (_) {
      return false;
    }
  }
}

/// شاشة إدخال PIN: للفتح، أو (confirmNew) لإنشاء رمز جديد بإدخالين متطابقين.
class PinScreen extends StatefulWidget {
  final bool confirmNew;
  final VoidCallback? onUnlocked;
  final VoidCallback? onForgot; // خروج من الحساب عند نسيان الرمز
  const PinScreen({super.key, this.confirmNew = false, this.onUnlocked, this.onForgot});
  @override
  State<PinScreen> createState() => _PinScreenState();
}

class _PinScreenState extends State<PinScreen> {
  String _pin = '', _first = '';
  String? _err;
  int _fails = 0;

  String get _title => widget.confirmNew ? (_first.isEmpty ? 'اختر رمزًا من 4 أرقام' : 'أعد إدخال الرمز') : 'أدخل رمز القفل';

  Future<void> _done() async {
    if (widget.confirmNew) {
      if (_first.isEmpty) {
        setState(() {
          _first = _pin;
          _pin = '';
        });
      } else if (_first == _pin) {
        await PinLock.set(_pin);
        if (mounted) Navigator.of(context).pop(true);
      } else {
        setState(() {
          _err = 'الرمزان غير متطابقين. حاول من جديد.';
          _pin = '';
          _first = '';
        });
      }
      return;
    }
    if (await PinLock.verify(_pin)) {
      widget.onUnlocked?.call();
    } else {
      HapticFeedback.heavyImpact();
      setState(() {
        _fails++;
        _err = _fails >= 5 ? 'أخطأت عدة مرات. يمكنك الخروج من الحساب وتسجيل الدخول من جديد.' : 'الرمز غير صحيح.';
        _pin = '';
      });
    }
  }

  void _tap(String d) {
    if (_pin.length >= 4) return;
    setState(() {
      _pin += d;
      _err = null;
    });
    if (_pin.length == 4) _done();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: widget.confirmNew ? AppBar(title: const Text('قفل التطبيق')) : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (!widget.confirmNew) ...[const DarbMark(size: 64), const SizedBox(height: 16)],
              Text(_title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              const SizedBox(height: 18),
              Row(mainAxisSize: MainAxisSize.min, children: [
                for (var i = 0; i < 4; i++)
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: i < _pin.length ? Brand.gold : Colors.transparent, border: Border.all(color: Brand.gold, width: 2)),
                  ),
              ]),
              SizedBox(height: 28, child: _err == null ? null : Padding(padding: const EdgeInsets.only(top: 8), child: Text(_err!, textAlign: TextAlign.center, style: const TextStyle(color: Brand.bad, fontWeight: FontWeight.w700)))),
              const SizedBox(height: 18),
              SizedBox(
                width: 300,
                child: Wrap(alignment: WrapAlignment.center, spacing: 14, runSpacing: 14, children: [
                  for (final d in ['1', '2', '3', '4', '5', '6', '7', '8', '9']) _key(d, () => _tap(d)),
                  const SizedBox(width: 72, height: 72),
                  _key('0', () => _tap('0')),
                  _key('⌫', () => setState(() => _pin = _pin.isEmpty ? '' : _pin.substring(0, _pin.length - 1)), semantics: 'حذف'),
                ]),
              ),
              if (!widget.confirmNew && widget.onForgot != null) TextButton(onPressed: widget.onForgot, child: const Text('نسيت الرمز؟ الخروج من الحساب')),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _key(String t, VoidCallback f, {String? semantics}) => Semantics(
        button: true,
        label: semantics ?? t,
        child: InkResponse(
          onTap: f,
          radius: 40,
          child: Container(
            width: 72,
            height: 72,
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, color: context.card, border: Border.all(color: context.line)),
            child: Text(t, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
          ),
        ),
      );
}
