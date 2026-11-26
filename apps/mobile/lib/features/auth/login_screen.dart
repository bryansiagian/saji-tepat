import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// Kerangka layar masuk/daftar: bagian atas hijau + lembar putih berujung bulat.
class AuthScaffold extends StatelessWidget {
  final String title, subtitle;
  final Widget child;
  final bool showFeatures;
  const AuthScaffold({super.key, required this.title, required this.subtitle, required this.child, this.showFeatures = true});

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
                              Row(
                                children: [
                                  const Logo(size: 34, light: true),
                                  const Spacer(),
                                  IconButton(
                                    tooltip: 'Alamat server',
                                    onPressed: () => showServerDialog(context),
                                    icon: const Icon(Icons.dns_outlined, color: Colors.white70),
                                  ),
                                ],
                              ),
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
                              if (showFeatures) ...[
                                const SizedBox(height: 16),
                                const Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [_FeaturePill(Icons.insights_rounded, 'Rekomendasi'), _FeaturePill(Icons.photo_camera_outlined, 'Scan buku')],
                                ),
                              ],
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

class _FeaturePill extends StatelessWidget {
  final IconData icon;
  final String label;
  const _FeaturePill(this.icon, this.label);
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(99)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: Colors.white),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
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

Future<void> showServerDialog(BuildContext context) async {
  final c = TextEditingController(text: Api.I.baseUrl);
  await showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Alamat server API'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: c,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(labelText: 'URL', hintText: 'https://…'),
          ),
          const SizedBox(height: 8),
          Text('Bawaan: $kDefaultApiBase', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
        TextButton(
          onPressed: () async {
            await Api.I.setBaseUrl('');
            if (ctx.mounted) Navigator.pop(ctx);
          },
          child: const Text('Pakai bawaan'),
        ),
        FilledButton(
          onPressed: () async {
            await Api.I.setBaseUrl(c.text);
            if (ctx.mounted) Navigator.pop(ctx);
          },
          child: const Text('Simpan'),
        ),
      ],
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
            if (_error != null) ...[const SizedBox(height: 14), AlertBox.danger(_error!)],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Text('Masuk'),
            ),
            const SizedBox(height: 16),
            InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () {
                _email.text = 'demo@sajitepat.id';
                _pw.text = 'sajitepat123';
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: AppColors.accent50,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.accent100),
                ),
                child: const Row(
                  children: [
                    IconBox(Icons.auto_awesome_rounded, bg: AppColors.accent100, fg: AppColors.accent700, size: 36, iconSize: 18, radius: 10),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Coba akun demo',
                            style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.ink),
                          ),
                          Text('Data simulasi 60 hari, siap dicoba', style: TextStyle(fontSize: 12.5, color: AppColors.ink2)),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: AppColors.accent700),
                  ],
                ),
              ),
            ),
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
