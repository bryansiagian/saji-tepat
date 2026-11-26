import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../auth/login_screen.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});
  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late final _name = TextEditingController(text: ref.read(sessionProvider).store?.name ?? '');
  late double _buffer = (ref.read(sessionProvider).store?.bufferPercent ?? 0).toDouble();
  List<dynamic> _events = [];
  bool _busy = false;

  static const _label = {
    'auth.register': 'Mendaftar',
    'auth.login': 'Masuk',
    'store.update': 'Mengubah pengaturan toko',
    'menu.create': 'Menambah menu',
    'menu.update': 'Mengubah menu',
    'menu.deleted': 'Menghapus menu',
    'menu.deactivated': 'Menonaktifkan menu',
    'daily_record.created': 'Menambah rekap',
    'daily_record.updated': 'Mengubah rekap',
    'daily_record.delete': 'Menghapus rekap',
    'import.commit': 'Menyimpan impor CSV',
    'recommendation.decide': 'Memutuskan rencana produksi',
    'ledger_scan.create': 'Mengunggah foto buku',
    'ledger_scan.confirm': 'Mengonfirmasi hasil scan',
    'seed.simulation': 'Membuat data simulasi',
  };

  @override
  void initState() {
    super.initState();
    Api.I.get('/api/v1/audit-events').then((r) {
      if (mounted) setState(() => _events = r['events'] as List);
    }).catchError((_) {});
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await ref.read(sessionProvider.notifier).updateStore({'name': _name.text.trim(), 'buffer_percent': _buffer.round()});
      if (mounted) showSnack(context, 'Pengaturan disimpan.');
    } catch (e) {
      if (mounted) showSnack(context, errMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(sessionProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Toko', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 12),
            TextField(controller: _name, decoration: const InputDecoration(labelText: 'Nama usaha')),
            const SizedBox(height: 16),
            Row(children: [
              const Expanded(child: Text('Buffer produksi', style: TextStyle(fontWeight: FontWeight.w700))),
              Pill.green('${_buffer.round()}%'),
            ]),
            Slider(value: _buffer, min: 0, max: 30, divisions: 30, onChanged: (v) => setState(() => _buffer = v)),
            const Text('Ditambahkan di atas estimasi statistik. Lebih besar = lebih jarang kehabisan, tetapi potensi sisa bertambah.',
                style: TextStyle(color: AppColors.muted, fontSize: 12)),
            const SizedBox(height: 12),
            FilledButton(onPressed: _busy ? null : _save, child: const Text('Simpan')),
          ]),
        ),
        const SizedBox(height: 12),
        Panel(
          padding: EdgeInsets.zero,
          child: Column(children: [
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: Text(s.user?.name ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(s.user?.email ?? ''),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.dns_outlined),
              title: const Text('Alamat server'),
              subtitle: Text(Api.I.baseUrl, style: const TextStyle(fontSize: 12)),
              onTap: () async {
                await showServerDialog(context);
                setState(() {});
              },
            ),
            const Divider(),
            const ListTile(
              leading: Icon(Icons.verified_user_outlined),
              title: Text('Privasi data'),
              subtitle: Text('Data toko terisolasi di server. Foto buku dihapus otomatis sesuai kebijakan retensi.', style: TextStyle(fontSize: 12)),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.logout, color: AppColors.danger),
              title: const Text('Keluar', style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700)),
              onTap: () => ref.read(sessionProvider.notifier).logout(),
            ),
          ]),
        ),
        const SizedBox(height: 18),
        Text('Log audit', style: Theme.of(context).textTheme.titleMedium),
        const Text('Aktivitas terakhir, termasuk perubahan data riwayat.', style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
        const SizedBox(height: 8),
        Panel(
          padding: EdgeInsets.zero,
          child: Column(children: [
            if (_events.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Belum ada aktivitas.', style: TextStyle(color: AppColors.muted))),
            for (final (i, e) in _events.take(40).indexed) ...[
              if (i > 0) const Divider(),
              ListTile(
                dense: true,
                leading: Icon(
                  Icons.circle,
                  size: 10,
                  color: '${e['type']}'.contains('delete') ? AppColors.danger : '${e['type']}'.contains('update') ? AppColors.accent : AppColors.brand,
                ),
                title: Text(_label[e['type']] ?? '${e['type']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${e['actor_name'] ?? 'Sistem'} · ${dateTime(e['created_at'])}'),
              ),
            ],
          ]),
        ),
      ]),
    );
  }
}
