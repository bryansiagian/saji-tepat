import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/google_auth.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// Kerangka layar masuk/daftar: bagian atas hijau + lembar putih berujung bulat.
class AuthScaffold extends StatelessWidget {
  final String title, subtitle;
  final Widget child;

  /// Tombol bantuan (?) di pojok kanan atas, sejajar logo.
  final Widget? help;
  const AuthScaffold({super.key, required this.title, required this.subtitle, required this.child, this.help});

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.brand700,
        body: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ---------- Bagian merek ----------
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned(
                          right: -70,
                          top: -40,
                          child: Container(
                            width: 250,
                            height: 250,
                            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.06), shape: BoxShape.circle),
                          ),
                        ),
                        Positioned(
                          right: -24,
                          top: top + 150,
                          child: Container(
                            width: 92,
                            height: 92,
                            decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
                          ),
                        ),
                        Padding(
                          padding: EdgeInsets.fromLTRB(24, top + 16, 24, 30),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 7),
                                  child: Logo(size: 34, light: true),
                                ),
                                const Spacer(),
                                ?help,
                              ]),
                              const SizedBox(height: 26),
                              Padding(
                                padding: const EdgeInsets.only(right: 56),
                                child: Text(
                                  title,
                                  style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800, height: 1.18, letterSpacing: -0.8),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Padding(
                                padding: const EdgeInsets.only(right: 72),
                                child: Text(subtitle, style: TextStyle(color: Colors.white.withValues(alpha: 0.82), fontSize: 14, height: 1.5)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    // ---------- Lembar formulir ----------
                    Expanded(
                      child: Container(
                        decoration: const BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                        ),
                        padding: EdgeInsets.fromLTRB(24, 28, 24, 24 + MediaQuery.of(context).padding.bottom),
                        child: child,
                      ),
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
}

/// Label di atas kolom input (gaya formulir SajiTepat).
class FieldLabel extends StatelessWidget {
  final String text;
  const FieldLabel(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.ink2),
    ),
  );
}

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});
  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _email = TextEditingController();
  final _pw = TextEditingController();
  bool _busy = false, _hide = true;
  String? _error;

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(sessionProvider.notifier).login(_email.text.trim(), _pw.text);
    } catch (e) {
      setState(() => _error = e is ApiException && e.status == 401 ? 'Email atau kata sandi salah.' : errMsg(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _google() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final token = await pickGoogleIdToken();
      if (token == null) return;
      await ref.read(sessionProvider.notifier).loginWithGoogle(token);
    } catch (e) {
      if (mounted) setState(() => _error = errMsg(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Masak secukupnya,\nlaku semuanya.',
      subtitle: 'Rekomendasi porsi harian dari catatan penjualanmu sendiri.',
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Masuk ke tokomu', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
            const SizedBox(height: 20),
            const FieldLabel('Email'),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(hintText: 'nama@usaha.id', prefixIcon: Icon(Icons.mail_outline_rounded, size: 20)),
            ),
            const SizedBox(height: 16),
            const FieldLabel('Kata sandi'),
            TextField(
              controller: _pw,
              obscureText: _hide,
              autofillHints: const [AutofillHints.password],
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                hintText: 'Kata sandi',
                prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
                suffixIcon: IconButton(
                  tooltip: _hide ? 'Tampilkan' : 'Sembunyikan',
                  icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 20),
                  onPressed: () => setState(() => _hide = !_hide),
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _busy
                    ? null
                    : () {
                        final email = _email.text.trim();
                        context.push(email.isEmpty ? '/lupa-sandi' : Uri(path: '/lupa-sandi', queryParameters: {'email': email}).toString());
                      },
                child: const Text('Lupa kata sandi?', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
            if (_error != null) ...[const SizedBox(height: 6), AlertBox.danger(_error!)],
            const SizedBox(height: 14),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Text('Masuk'),
            ),
            const SizedBox(height: 16),
            const Row(children: [
              Expanded(child: Divider()),
              Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: Text('atau', style: TextStyle(color: AppColors.muted, fontSize: 13))),
              Expanded(child: Divider()),
            ]),
            const SizedBox(height: 16),
            GoogleButton(label: 'Masuk dengan Google', busy: _busy, onPressed: _google),
            const Spacer(),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text('Belum punya akun?', style: TextStyle(color: AppColors.muted)),
                TextButton(
                  onPressed: () => context.go('/daftar'),
                  child: const Text('Daftar gratis', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
