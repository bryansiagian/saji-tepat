import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'login_screen.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});
  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _name = TextEditingController();
  final _store = TextEditingController();
  final _email = TextEditingController();
  final _pw = TextEditingController();
  Map<String, String> _f = {};
  String? _error;
  bool _busy = false;

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
      _f = {};
    });
    try {
      await ref.read(sessionProvider.notifier).register(_name.text.trim(), _email.text.trim(), _pw.text, _store.text.trim());
    } catch (e) {
      setState(() {
        if (e is ApiException && e.fields.isNotEmpty) {
          _f = e.fields;
        } else {
          _error = errMsg(e);
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Daftarkan usahamu',
      subtitle: 'Satu akun untuk satu kantin atau katering. Datamu terpisah dari toko lain.',
      showFeatures: false,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Buat akun baru', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
        const SizedBox(height: 20),
        const FieldLabel('Nama kamu'),
        TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: InputDecoration(hintText: 'Mis. Sari Wulandari', errorText: _f['name'])),
        const SizedBox(height: 14),
        const FieldLabel('Nama usaha'),
        TextField(controller: _store, textCapitalization: TextCapitalization.words, decoration: InputDecoration(hintText: 'Mis. Kantin Bu Sari', errorText: _f['store_name'])),
        const SizedBox(height: 14),
        const FieldLabel('Email'),
        TextField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: InputDecoration(hintText: 'nama@usaha.id', errorText: _f['email'])),
        const SizedBox(height: 14),
        const FieldLabel('Kata sandi'),
        TextField(controller: _pw, obscureText: true, decoration: InputDecoration(hintText: 'Minimal 8 karakter', errorText: _f['password'])),
        if (_error != null) ...[const SizedBox(height: 12), AlertBox.danger(_error!)],
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(_busy ? 'Mendaftarkan…' : 'Buat akun'),
        ),
        const SizedBox(height: 10),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Text('Sudah punya akun?', style: TextStyle(color: AppColors.muted)),
          TextButton(onPressed: () => context.go('/masuk'), child: const Text('Masuk', style: TextStyle(fontWeight: FontWeight.w800))),
        ]),
      ]),
    );
  }
}
