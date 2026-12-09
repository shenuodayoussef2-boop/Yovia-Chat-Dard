import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../core/api.dart';
import '../core/notify.dart';
import 'theme.dart';
import 'widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _identifier = TextEditingController();
  final _password = TextEditingController();
  final _phone = TextEditingController();
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _regPassword = TextEditingController();
  final _regPassword2 = TextEditingController();

  bool _registering = false;
  bool _busy = false;
  bool _showPassword = true;
  String? _error;

  @override
  void dispose() {
    _identifier.dispose();
    _password.dispose();
    _phone.dispose();
    _name.dispose();
    _username.dispose();
    _regPassword.dispose();
    _regPassword2.dispose();
    super.dispose();
  }

  String _normalizePhone(String raw) {
    var digits = raw.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.startsWith('00')) digits = digits.substring(2);
    if (digits.startsWith('+')) return digits;
    if (digits.startsWith('0')) return '+20${digits.substring(1)}';
    if (digits.length == 10) return '+20$digits';
    return '+$digits';
  }

  Future<void> _submitLogin() async {
    final state = AppScope.read(context);
    final identifier = _identifier.text.trim();
    final password = _password.text;
    if (identifier.isEmpty) {
      setState(() => _error = 'اكتب رقمك أو اسم المستخدم');
      return;
    }
    if (password.isEmpty) {
      setState(() => _error = 'اكتب الباسورد');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await state.login(identifier: identifier, password: password);
      await Notify.askPermission();
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = switch (e.code) {
            'no_account' => 'مفيش حساب بالبيانات دي، جرّب تعمل حساب جديد',
            'bad_login' => 'الباسورد غلط',
            'no_password' => 'الحساب ده محتاج كود استرجاع',
            'account_deleted' => 'الحساب ده محذوف، تقدر ترجعه خلال 30 يوم من الويب',
            _ => e.message,
          };
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submitRegister() async {
    final state = AppScope.read(context);
    final phone = _normalizePhone(_phone.text);
    final name = _name.text.trim();
    final password = _regPassword.text;

    if (phone.replaceAll(RegExp(r'[^0-9]'), '').length < 8) {
      setState(() => _error = 'اكتب رقم موبايل صح');
      return;
    }
    if (name.isEmpty) {
      setState(() => _error = 'اكتب اسمك');
      return;
    }
    if (password.length < 8) {
      setState(() => _error = 'الباسورد لازم 8 حروف على الأقل');
      return;
    }
    if (password != _regPassword2.text) {
      setState(() => _error = 'الباسوردين مش زي بعض');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final codes = await state.register(
        phone: phone,
        password: password,
        displayName: name,
        username: _username.text.trim().isEmpty ? null : _username.text.trim(),
      );
      await Notify.askPermission();
      if (mounted && codes.isNotEmpty) {
        await _showRecoveryCodes(codes);
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = switch (e.code) {
            'phone_taken' => 'الرقم ده متسجل قبل كده، سجّل دخول',
            'username_taken' => 'اسم المستخدم ده محجوز، جرّب غيره',
            'weak_password' => 'الباسورد لازم 8 حروف على الأقل',
            _ => e.message,
          };
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showRecoveryCodes(List<String> codes) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('أكواد الاسترجاع'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'احفظ الأكواد دي في مكان آمن. هي الطريقة الوحيدة لرجوع حسابك لو نسيت الباسورد، ومش هتظهر تاني.',
              style: TextStyle(fontSize: 14, height: 1.5, color: YoviaColors.muted),
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: YoviaColors.surface2,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: YoviaColors.hair),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final code in codes)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: SelectableText(
                        code,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 15,
                          letterSpacing: 1.5,
                          color: YoviaColors.goldSoft,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: codes.join('\n')));
              Navigator.of(context).pop();
            },
            child: const Text('انسخهم وكمّل'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.85),
            radius: 1.1,
            colors: [Color(0xFF181B24), YoviaColors.bg],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 430),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(child: YoviaMark(size: 74, radius: 22)),
                    const SizedBox(height: 18),
                    const Text(
                      'يوفيا شات',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 27,
                        fontWeight: FontWeight.w700,
                        color: YoviaColors.text,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _registering ? 'حساب جديد على نفس رقم يوفيا' : 'ادخل بحسابك اللي على يوفيا',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 14, color: YoviaColors.muted),
                    ),
                    const SizedBox(height: 30),
                    if (_registering) ..._registerFields() else ..._loginFields(),
                    if (_error != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                        decoration: BoxDecoration(
                          color: const Color(0x22E5484D),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0x55E5484D)),
                        ),
                        child: Text(
                          _error!,
                          style: const TextStyle(color: Color(0xFFFF9EA1), fontSize: 13.5),
                        ),
                      ),
                    ],
                    const SizedBox(height: 22),
                    FilledButton(
                      onPressed: _busy ? null : (_registering ? _submitRegister : _submitLogin),
                      child: _busy
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF1A1508)),
                            )
                          : Text(_registering ? 'إنشاء الحساب' : 'تسجيل الدخول'),
                    ),
                    const SizedBox(height: 10),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                                _registering = !_registering;
                                _error = null;
                              }),
                      child: Text(_registering ? 'عندي حساب بالفعل' : 'مفيش حساب؟ اعمل حساب جديد'),
                    ),
                    const SizedBox(height: 26),
                    const Text(
                      'يوفيا شات · نسخة الأندرويد',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: YoviaColors.slate),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _loginFields() => [
        TextField(
          controller: _identifier,
          textDirection: TextDirection.rtl,
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.next,
          style: const TextStyle(fontSize: 16),
          decoration: const InputDecoration(
            hintText: 'رقم الموبايل أو اسم المستخدم',
            prefixIcon: Icon(Icons.person_outline_rounded, color: YoviaColors.muted),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _password,
          obscureText: _showPassword,
          style: const TextStyle(fontSize: 16),
          onSubmitted: (_) => _submitLogin(),
          decoration: InputDecoration(
            hintText: 'الباسورد',
            prefixIcon: const Icon(Icons.lock_outline_rounded, color: YoviaColors.muted),
            suffixIcon: IconButton(
              icon: Icon(
                _showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                color: YoviaColors.muted,
                size: 20,
              ),
              onPressed: () => setState(() => _showPassword = !_showPassword),
            ),
          ),
        ),
      ];

  List<Widget> _registerFields() => [
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          textDirection: TextDirection.ltr,
          style: const TextStyle(fontSize: 16),
          decoration: const InputDecoration(
            hintText: '01xxxxxxxxx',
            prefixIcon: Icon(Icons.phone_iphone_rounded, color: YoviaColors.muted),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _name,
          style: const TextStyle(fontSize: 16),
          decoration: const InputDecoration(
            hintText: 'اسمك',
            prefixIcon: Icon(Icons.badge_outlined, color: YoviaColors.muted),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _username,
          textDirection: TextDirection.ltr,
          style: const TextStyle(fontSize: 16),
          decoration: const InputDecoration(
            hintText: 'اسم المستخدم (اختياري)',
            prefixIcon: Icon(Icons.alternate_email_rounded, color: YoviaColors.muted),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _regPassword,
          obscureText: _showPassword,
          style: const TextStyle(fontSize: 16),
          decoration: const InputDecoration(
            hintText: 'الباسورد (8 حروف على الأقل)',
            prefixIcon: Icon(Icons.lock_outline_rounded, color: YoviaColors.muted),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _regPassword2,
          obscureText: _showPassword,
          style: const TextStyle(fontSize: 16),
          onSubmitted: (_) => _submitRegister(),
          decoration: const InputDecoration(
            hintText: 'تأكيد الباسورد',
            prefixIcon: Icon(Icons.lock_outline_rounded, color: YoviaColors.muted),
          ),
        ),
      ];
}
