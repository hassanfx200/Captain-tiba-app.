import 'package:flutter/material.dart';
import '../api.dart';
import '../config.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// دخول موحَّد: الخادم يعرف دور الحساب (مزوّد، صاحب مركبة، كابتن) من رقم الهاتف وكلمة المرور.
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
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    _pass.dispose();
    super.dispose();
  }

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
      await widget.session.login(_phone.text.trim(), _pass.text);
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.network ? 'تعذّر الاتصال بالخادم. تحقّق من الإنترنت وأعد المحاولة.' : e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editServer() async {
    final v = await askText(context, 'عنوان الخادم', 'العنوان', hint: widget.session.server, yes: 'حفظ');
    if (v != null && v.trim().isNotEmpty) {
      await widget.session.setServer(v);
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Brand.navyDeep, Brand.navy])),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(children: [
                  GestureDetector(onLongPress: _editServer, child: const DarbMark(size: 96)),
                  const SizedBox(height: 18),
                  const Text(AppConfig.appName, style: TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 4),
                  const Text(AppConfig.tagline, style: TextStyle(color: Brand.gold2, fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 26),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(color: context.card, borderRadius: BorderRadius.circular(24)),
                    child: AutofillGroup(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        const Text('تسجيل الدخول', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 4),
                        Text('للمزوّد وصاحب المركبة والكابتن: بنفس الشاشة.', style: TextStyle(color: context.muted, fontSize: 13)),
                        const SizedBox(height: 16),
                        TextField(
                          controller: _phone,
                          keyboardType: TextInputType.phone,
                          textDirection: TextDirection.ltr,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.username],
                          decoration: const InputDecoration(labelText: 'رقم الهاتف', prefixIcon: Icon(Icons.phone_rounded)),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _pass,
                          obscureText: _hide,
                          textDirection: TextDirection.ltr,
                          autofillHints: const [AutofillHints.password],
                          onSubmitted: (_) => _go(),
                          decoration: InputDecoration(
                            labelText: 'كلمة المرور',
                            prefixIcon: const Icon(Icons.lock_rounded),
                            suffixIcon: IconButton(tooltip: _hide ? 'إظهار' : 'إخفاء', icon: Icon(_hide ? Icons.visibility_rounded : Icons.visibility_off_rounded), onPressed: () => setState(() => _hide = !_hide)),
                          ),
                        ),
                        if (_error != null) ...[const SizedBox(height: 12), Text(_error!, style: const TextStyle(color: Brand.bad, fontWeight: FontWeight.w700))],
                        const SizedBox(height: 18),
                        FilledButton(
                          onPressed: _busy ? null : _go,
                          child: _busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)) : const Text('دخول'),
                        ),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text('لا يوجد تسجيل ذاتي. تحصل على حسابك من الشركة أو من المزوّد.', textAlign: TextAlign.center, style: TextStyle(color: Color(0x99FFFFFF), fontSize: 13)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
