import 'package:flutter/material.dart';
import '../api.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/common.dart';

class LoginScreen extends StatefulWidget {
  final Session session;
  const LoginScreen({super.key, required this.session});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _phone = TextEditingController();
  final _pass = TextEditingController();
  bool _busy = false, _hide = true;
  bool _provider = false; // false: سائق، true: مزوّد/صاحب مركبة
  String? _error;

  Future<void> _go() async {
    if (_phone.text.trim().isEmpty || _pass.text.isEmpty) {
      setState(() => _error = 'اكتب رقم الهاتف وكلمة المرور.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_provider) {
        await widget.session.loginProvider(_phone.text.trim(), _pass.text);
      } else {
        await widget.session.login(_phone.text.trim(), _pass.text);
      }
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editServer() async {
    final c = TextEditingController(text: widget.session.server);
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('عنوان الخادم'),
        content: TextField(controller: c, textDirection: TextDirection.ltr, keyboardType: TextInputType.url),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(100, 44)),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('حفظ')),
        ],
      ),
    );
    if (ok == true) {
      await widget.session.setServer(c.text);
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Brand.navyDeep, Brand.navy]),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(children: [
                  GestureDetector(
                    onLongPress: _editServer,
                    child: Container(
                      width: 92,
                      height: 92,
                      decoration: BoxDecoration(
                        color: Brand.gold,
                        borderRadius: BorderRadius.circular(26),
                      ),
                      child: const Icon(Icons.local_taxi_rounded, size: 52, color: Brand.navyDeep),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text('كابتن أبراج طيبة',
                      style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  Text(_provider ? 'سجّل الدخول لإدارة رحلات مركباتك' : 'سجّل الدخول لترى رحلاتك',
                      style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 15)),
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<bool>(
                      showSelectedIcon: false,
                      style: SegmentedButton.styleFrom(
                        foregroundColor: Colors.white,
                        selectedForegroundColor: Brand.navyDeep,
                        selectedBackgroundColor: Brand.gold,
                        side: const BorderSide(color: Color(0x66FFFFFF)),
                      ),
                      segments: const [
                        ButtonSegment(value: false, label: Text('سائق'), icon: Icon(Icons.local_taxi_rounded)),
                        ButtonSegment(value: true, label: Text('مزوّد / صاحب مركبة'), icon: Icon(Icons.business_center_rounded)),
                      ],
                      selected: {_provider},
                      onSelectionChanged: _busy
                          ? null
                          : (v) => setState(() {
                                _provider = v.first;
                                _error = null;
                              }),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(color: context.card, borderRadius: BorderRadius.circular(22)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      TextField(
                        controller: _phone,
                        keyboardType: TextInputType.phone,
                        textDirection: TextDirection.ltr,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(labelText: 'رقم الهاتف', prefixIcon: Icon(Icons.phone_rounded)),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _pass,
                        obscureText: _hide,
                        textDirection: TextDirection.ltr,
                        onSubmitted: (_) => _go(),
                        decoration: InputDecoration(
                          labelText: 'كلمة المرور',
                          prefixIcon: const Icon(Icons.lock_rounded),
                          suffixIcon: IconButton(
                            icon: Icon(_hide ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                            onPressed: () => setState(() => _hide = !_hide),
                          ),
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Text(_error!, style: const TextStyle(color: Brand.bad, fontWeight: FontWeight.w600)),
                      ],
                      const SizedBox(height: 18),
                      FilledButton(
                        onPressed: _busy ? null : _go,
                        child: _busy
                            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                            : const Text('دخول'),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 18),
                  const Text('لا يوجد تسجيل ذاتي. تحصل على حسابك من الإدارة.',
                      textAlign: TextAlign.center, style: TextStyle(color: Color(0x99FFFFFF), fontSize: 13)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
