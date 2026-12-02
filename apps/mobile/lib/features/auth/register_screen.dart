import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/google_auth.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/coach_tour.dart';
import '../../widgets/common.dart';
import 'login_screen.dart';

/// Pendaftaran 2 langkah: isi data → verifikasi email dengan kode OTP.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});
  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

final _tour = Tour('daftar');
final _otpTour = Tour('daftar_otp');
const _steps = [
  TourStep('google', 'Daftar cepat dengan Google', 'Cara tercepat: akun langsung jadi tanpa kode verifikasi.'),
  TourStep('nama', 'Nama kamu', 'Nama pemilik atau pengelola usaha.'),
  TourStep('usaha', 'Nama usaha', 'Nama kantin atau katering. Satu akun untuk satu usaha.'),
  TourStep('email', 'Email aktif', 'Kode verifikasi 6 digit akan dikirim ke email ini.'),
  TourStep('sandi', 'Kata sandi', 'Minimal 8 karakter. Ketuk ikon mata untuk melihatnya.'),
  TourStep('kirim', 'Kirim kode', 'Kirim kode verifikasi ke email kamu.'),
  TourStep('masuk', 'Sudah punya akun?', 'Kembali ke halaman Masuk.'),
];
const _otpSteps = [
  TourStep('kode', 'Masukkan kode', 'Ketik 6 digit kode dari email. Cek juga folder Spam atau Promosi. Kode berlaku 10 menit.'),
  TourStep('verifikasi', 'Verifikasi', 'Setelah kode benar, akun langsung dibuat.'),
  TourStep('ulang', 'Kirim ulang', 'Belum menerima kode? Kirim ulang setelah hitungan mundur selesai.'),
  TourStep('ubah', 'Ubah data', 'Kembali kalau email atau data lain salah ketik.'),
];

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _name = TextEditingController();
  final _store = TextEditingController();
  final _email = TextEditingController();
  final _pw = TextEditingController();
  final _otp = TextEditingController();
  Map<String, String> _f = {};
  String? _error;
  bool _busy = false;
  bool _otpStep = false;
  bool _hidePw = true;
  String _sentTo = '';
  int _cooldown = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _tour.autoStart(context, _steps, stillValid: () => !_otpStep);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final c in [_name, _store, _email, _pw, _otp]) {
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

  /// Cek isian dulu supaya kode OTP tidak terbuang karena form belum lengkap.
  bool _localCheck() {
    final f = <String, String>{};
    if (_name.text.trim().isEmpty) f['name'] = 'Nama wajib diisi.';
    if (_store.text.trim().isEmpty) f['store_name'] = 'Nama usaha wajib diisi.';
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(_email.text.trim())) {
      f['email'] = 'Email tidak valid.';
    }
    if (_pw.text.length < 8) f['password'] = 'Kata sandi minimal 8 karakter.';
    setState(() => _f = f);
    return f.isEmpty;
  }

  Future<void> _sendOtp() async {
    setState(() => _error = null);
    if (!_otpStep && !_localCheck()) return;
    setState(() => _busy = true);
    try {
      final wait = await ref
          .read(sessionProvider.notifier)
          .requestRegisterOtp(_email.text.trim());
      _otp.clear();
      setState(() {
        _sentTo = _email.text.trim().toLowerCase();
        _otpStep = true;
      });
      _startCooldown(wait);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _otpTour.autoStart(context, _otpSteps, stillValid: () => _otpStep);
      });
    } catch (e) {
      setState(() {
        if (e is ApiException && e.fields.isNotEmpty) {
          _f = e.fields;
          _otpStep = false;
        } else {
          _error = errMsg(e);
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
      _f = {};
    });
    try {
      await ref
          .read(sessionProvider.notifier)
          .register(
            _name.text.trim(),
            _email.text.trim(),
            _pw.text,
            _store.text.trim(),
            _otp.text.trim(),
          );
    } catch (e) {
      setState(() {
        if (e is ApiException && e.fields.isNotEmpty) {
          _f = e.fields;
          if (!e.fields.containsKey('otp')) _otpStep = false;
        } else {
          _error = errMsg(e);
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _google() async {
    setState(() {
      _busy = true;
      _error = null;
      _f = {};
    });
    try {
      final token = await pickGoogleIdToken();
      if (token == null) return;
      await ref.read(sessionProvider.notifier).loginWithGoogle(token, storeName: _store.text.trim());
    } catch (e) {
      if (mounted) setState(() => _error = errMsg(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _formStep() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        'Buat akun baru',
        style: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
      ),
      const SizedBox(height: 6),
      const Text(
        'Daftar instan lewat Google atau pakai email aktif untuk kode verifikasi.',
        style: TextStyle(color: AppColors.muted),
      ),
      const SizedBox(height: 16),
      _tour.mark('google', GoogleButton(label: 'Daftar cepat dengan Google', busy: _busy, onPressed: _google)),
      const SizedBox(height: 16),
      const Row(children: [
        Expanded(child: Divider()),
        Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: Text('atau isi manual', style: TextStyle(color: AppColors.muted, fontSize: 13))),
        Expanded(child: Divider()),
      ]),
      const SizedBox(height: 16),
      const FieldLabel('Nama kamu'),
      TextField(
        key: _tour.key('nama'),
        controller: _name,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(
          hintText: 'Mis. Saji Tepat',
          errorText: _f['name'],
        ),
      ),
      const SizedBox(height: 14),
      const FieldLabel('Nama usaha'),
      TextField(
        key: _tour.key('usaha'),
        controller: _store,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(
          hintText: 'Mis. Kantin Saji Tepat',
          errorText: _f['store_name'],
        ),
      ),
      const SizedBox(height: 14),
      const FieldLabel('Email'),
      TextField(
        key: _tour.key('email'),
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        autocorrect: false,
        decoration: InputDecoration(
          hintText: 'nama@mail.com',
          errorText: _f['email'],
        ),
      ),
      const SizedBox(height: 14),
      const FieldLabel('Kata sandi'),
      TextField(
        key: _tour.key('sandi'),
        controller: _pw,
        obscureText: _hidePw,
        decoration: InputDecoration(
          hintText: 'Minimal 8 karakter',
          errorText: _f['password'],
          suffixIcon: IconButton(
            tooltip: _hidePw ? 'Tampilkan' : 'Sembunyikan',
            icon: Icon(
              _hidePw
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
              size: 20,
            ),
            onPressed: () => setState(() => _hidePw = !_hidePw),
          ),
        ),
      ),
      if (_error != null) ...[
        const SizedBox(height: 12),
        AlertBox.danger(_error!),
      ],
      const SizedBox(height: 20),
      FilledButton(
        key: _tour.key('kirim'),
        onPressed: _busy ? null : _sendOtp,
        child: Text(_busy ? 'Mengirim kode…' : 'Kirim kode verifikasi'),
      ),
    ],
  );

  Widget _otpStepView() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: _otpTour.key('ubah'),
          onPressed: _busy
              ? null
              : () => setState(() {
                  _otpStep = false;
                  _error = null;
                  _f = {};
                }),
          icon: const Icon(Icons.arrow_back_rounded, size: 18),
          label: const Text('Ubah data'),
        ),
      ),
      const Text(
        'Cek email kamu',
        style: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
      ),
      const SizedBox(height: 6),
      Text.rich(
        TextSpan(
          style: const TextStyle(color: AppColors.muted, height: 1.4),
          children: [
            const TextSpan(text: 'Kode 6 digit sudah dikirim ke '),
            TextSpan(
              text: _sentTo,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
            const TextSpan(text: '. Cek juga folder Spam/Promosi.'),
          ],
        ),
      ),
      const SizedBox(height: 20),
      TextField(
        key: _otpTour.key('kode'),
        controller: _otp,
        autofocus: true,
        keyboardType: TextInputType.number,
        maxLength: 6,
        textAlign: TextAlign.center,
        autofillHints: const [AutofillHints.oneTimeCode],
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        onChanged: (_) => setState(() {}),
        style: const TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.w800,
          letterSpacing: 12,
        ),
        decoration: InputDecoration(
          hintText: '••••••',
          counterText: '',
          errorText: _f['otp'],
          helperText: _f['otp'] == null ? 'Kode berlaku 10 menit.' : null,
        ),
      ),
      if (_error != null) ...[
        const SizedBox(height: 12),
        AlertBox.danger(_error!),
      ],
      const SizedBox(height: 20),
      FilledButton(
        key: _otpTour.key('verifikasi'),
        onPressed: _busy || _otp.text.length != 6 ? null : _submit,
        child: Text(_busy ? 'Memverifikasi…' : 'Verifikasi & buat akun'),
      ),
      const SizedBox(height: 6),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text(
            'Tidak menerima kode?',
            style: TextStyle(color: AppColors.muted),
          ),
          TextButton(
            key: _otpTour.key('ulang'),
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

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Daftarkan usahamu',
      subtitle:
          'Satu akun untuk satu kantin atau katering. Datamu terpisah dari toko lain.',
      help: HelpTipButton(
        onTour: () => _otpStep ? _otpTour.start(context, _otpSteps) : _tour.start(context, _steps),
        title: 'Daftar akun',
        items: const [
          HelpItem(label: 'Google', text: 'Daftar paling cepat, tanpa kode verifikasi.'),
          HelpItem(label: 'Email', text: 'Isi data, lalu masukkan kode 6 digit yang dikirim ke email.'),
          HelpItem(label: 'Satu usaha', text: 'Satu akun untuk satu kantin atau katering.'),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _otpStep ? _otpStepView() : _formStep(),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text(
                'Sudah punya akun?',
                style: TextStyle(color: AppColors.muted),
              ),
              TextButton(
                key: _tour.key('masuk'),
                onPressed: () => context.go('/masuk'),
                child: const Text(
                  'Masuk',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
