import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'login_screen.dart';

/// Lupa kata sandi, 3 langkah: email → kode OTP dari email → kata sandi baru (lalu kembali ke halaman Masuk).
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  final String initialEmail;
  const ForgotPasswordScreen({super.key, this.initialEmail = ''});
  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  late final _email = TextEditingController(text: widget.initialEmail);
  final _otp = TextEditingController();
  final _pw = TextEditingController();
  final _pw2 = TextEditingController();
  Map<String, String> _f = {};
  String? _error;
  bool _busy = false;
  bool _hidePw = true;

  /// 1 = email, 2 = kode OTP, 3 = kata sandi baru.
  int _step = 1;
  String _sentTo = '';
  int _cooldown = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    for (final c in [_email, _otp, _pw, _pw2]) {
      c.dispose();
    }
    super.dispose();
  }

  void _startCooldown(int sec) {
    _timer?.cancel();
    setState(() => _cooldown = sec);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _cooldown--);
      if (_cooldown <= 0) t.cancel();
    });
  }

  void _fail(Object e) {
    if (!mounted) return;
    setState(() {
      if (e is ApiException && e.fields.isNotEmpty) {
        _f = e.fields;
        if (e.fields.containsKey('email')) {
          _step = 1;
        } else if (e.fields.containsKey('otp')) {
          _step = 2;
        }
      } else {
        _error = errMsg(e);
      }
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
      _f = {};
    });
    try {
      await action();
    } catch (e) {
      _fail(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendOtp() async {
    final email = _email.text.trim();
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      setState(() => _f = {'email': 'Email tidak valid.'});
      return;
    }
    await _run(() async {
      final wait = await ref.read(sessionProvider.notifier).requestResetOtp(email);
      _otp.clear();
      setState(() {
        _sentTo = email.toLowerCase();
        _step = 2;
      });
      _startCooldown(wait);
    });
  }

  Future<void> _verifyOtp() => _run(() async {
    await ref.read(sessionProvider.notifier).verifyResetOtp(_sentTo, _otp.text.trim());
    setState(() => _step = 3);
  });

  Future<void> _submit() async {
    if (_pw.text.length < 8) {
      setState(() => _f = {'new_password': 'Kata sandi baru minimal 8 karakter.'});
      return;
    }
    if (_pw.text != _pw2.text) {
      setState(() => _f = {'confirm': 'Konfirmasi kata sandi tidak sama.'});
      return;
    }
    // Berhasil → kembali ke halaman Masuk (email sudah terisi), pengguna masuk dengan kata sandi baru.
    await _run(() async {
      await ref.read(sessionProvider.notifier).resetPassword(_sentTo, _otp.text.trim(), _pw.text);
      if (!mounted) return;
      showSnack(context, 'Kata sandi berhasil diubah. Silakan masuk dengan kata sandi baru.');
      context.go(Uri(path: '/masuk', queryParameters: {'email': _sentTo}).toString());
    });
  }

  void _back() => setState(() {
    _step = _step == 3 ? 2 : 1;
    _error = null;
    _f = {};
  });

  Widget _title(String text) => Text(
    text,
    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.5),
  );

  Widget _errorBox() => _error == null
      ? const SizedBox.shrink()
      : Padding(padding: const EdgeInsets.only(top: 12), child: AlertBox.danger(_error!));

  Widget _busyOr(String idle, String busy) => Text(_busy ? busy : idle);

  Widget _emailStep() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _title('Lupa kata sandi?'),
      const SizedBox(height: 6),
      const Text(
        'Masukkan email akunmu. Kami kirim kode 6 digit untuk memastikan itu benar-benar kamu.',
        style: TextStyle(color: AppColors.muted, height: 1.4),
      ),
      const SizedBox(height: 20),
      const FieldLabel('Email'),
      TextField(
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        autocorrect: false,
        autofillHints: const [AutofillHints.email],
        onSubmitted: (_) => _sendOtp(),
        decoration: InputDecoration(
          hintText: 'nama@usaha.id',
          prefixIcon: const Icon(Icons.mail_outline_rounded, size: 20),
          errorText: _f['email'],
        ),
      ),
      _errorBox(),
      const SizedBox(height: 20),
      FilledButton(onPressed: _busy ? null : _sendOtp, child: _busyOr('Kirim kode OTP', 'Mengirim kode…')),
    ],
  );

  Widget _otpStep() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _title('Cek email kamu'),
      const SizedBox(height: 6),
      Text.rich(
        TextSpan(
          style: const TextStyle(color: AppColors.muted, height: 1.4),
          children: [
            const TextSpan(text: 'Kode 6 digit sudah dikirim ke '),
            TextSpan(text: _sentTo, style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink)),
            const TextSpan(text: '. Cek juga folder Spam/Promosi.'),
          ],
        ),
      ),
      const SizedBox(height: 20),
      TextField(
        controller: _otp,
        autofocus: true,
        keyboardType: TextInputType.number,
        maxLength: 6,
        textAlign: TextAlign.center,
        autofillHints: const [AutofillHints.oneTimeCode],
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        onChanged: (_) => setState(() {}),
        style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 12),
        decoration: InputDecoration(
          hintText: '••••••',
          counterText: '',
          errorText: _f['otp'],
          helperText: _f['otp'] == null ? 'Kode berlaku 10 menit.' : null,
        ),
      ),
      _errorBox(),
      const SizedBox(height: 20),
      FilledButton(
        onPressed: _busy || _otp.text.length != 6 ? null : _verifyOtp,
        child: _busyOr('Verifikasi kode', 'Memeriksa…'),
      ),
      const SizedBox(height: 6),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text('Tidak menerima kode?', style: TextStyle(color: AppColors.muted)),
          TextButton(
            onPressed: _cooldown > 0 || _busy ? null : _sendOtp,
            child: Text(
              _cooldown > 0 ? 'Kirim ulang ($_cooldown dtk)' : 'Kirim ulang',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    ],
  );

  InputDecoration _pwDecoration(String hint, String? error) => InputDecoration(
    hintText: hint,
    errorText: error,
    prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
    suffixIcon: IconButton(
      tooltip: _hidePw ? 'Tampilkan' : 'Sembunyikan',
      icon: Icon(_hidePw ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 20),
      onPressed: () => setState(() => _hidePw = !_hidePw),
    ),
  );

  Widget _passwordStep() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _title('Buat kata sandi baru'),
      const SizedBox(height: 6),
      Text.rich(
        TextSpan(
          style: const TextStyle(color: AppColors.muted, height: 1.4),
          children: [
            const TextSpan(text: 'Kode terverifikasi. Setelah disimpan, semua perangkat akan dikeluarkan dan kamu masuk lagi dengan kata sandi baru untuk akun '),
            TextSpan(text: _sentTo, style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink)),
            const TextSpan(text: '.'),
          ],
        ),
      ),
      const SizedBox(height: 20),
      const FieldLabel('Kata sandi baru'),
      TextField(
        controller: _pw,
        obscureText: _hidePw,
        autofillHints: const [AutofillHints.newPassword],
        decoration: _pwDecoration('Minimal 8 karakter', _f['new_password']),
      ),
      const SizedBox(height: 14),
      const FieldLabel('Ulangi kata sandi baru'),
      TextField(
        controller: _pw2,
        obscureText: _hidePw,
        autofillHints: const [AutofillHints.newPassword],
        onSubmitted: (_) => _submit(),
        decoration: _pwDecoration('Ketik ulang kata sandi', _f['confirm']),
      ),
      _errorBox(),
      const SizedBox(height: 20),
      FilledButton(onPressed: _busy ? null : _submit, child: _busyOr('Simpan kata sandi', 'Menyimpan…')),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Tombol kembali Android: mundur satu langkah dulu sebelum keluar dari layar ini.
      canPop: _step == 1 && !_busy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy && _step > 1) _back();
      },
      child: AuthScaffold(
        title: 'Atur ulang\nkata sandi',
        subtitle: 'Verifikasi lewat kode OTP di email, lalu buat kata sandi baru.',
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_step > 1)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _busy ? null : _back,
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                    label: Text(_step == 2 ? 'Ubah email' : 'Kembali'),
                  ),
                ),
              switch (_step) {
                1 => _emailStep(),
                2 => _otpStep(),
                _ => _passwordStep(),
              },
              const Spacer(),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('Ingat kata sandimu?', style: TextStyle(color: AppColors.muted)),
                  TextButton(
                    onPressed: () => context.canPop() ? context.pop() : context.go('/masuk'),
                    child: const Text('Masuk', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
