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

  IconData _icon(String t) {
    if (t.startsWith('auth.login')) return Icons.login_rounded;
    if (t.startsWith('auth')) return Icons.person_add_alt_rounded;
    if (t.startsWith('store')) return Icons.tune_rounded;
    if (t.startsWith('menu')) return Icons.restaurant_menu_rounded;
    if (t.contains('delete')) return Icons.delete_outline_rounded;
    if (t.startsWith('daily_record')) return Icons.edit_note_rounded;
    if (t.startsWith('import')) return Icons.upload_file_outlined;
    if (t.startsWith('recommendation')) return Icons.event_available_outlined;
    if (t.startsWith('ledger')) return Icons.photo_camera_outlined;
    return Icons.science_outlined;
  }

  (Color, Color) _tone(String t) {
    if (t.contains('delete') || t.contains('deactivated')) return (AppColors.danger50, AppColors.danger);
    if (t.contains('update') || t.startsWith('ledger')) return (AppColors.accent50, AppColors.accent700);
    if (t.startsWith('auth') || t.startsWith('store')) return (AppColors.info50, AppColors.infoInk);
    if (t.startsWith('seed')) return (AppColors.surface2, AppColors.ink2);
    return (AppColors.brand50, AppColors.brand);
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(sessionProvider);
    final storeName = s.store?.name ?? '';
    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 32), children: [
        // ---------- Profil ----------
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [AppColors.brand700, AppColors.brand]),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: AppColors.accent100, borderRadius: BorderRadius.circular(14)),
                child: Text(
                  storeName.replaceFirst(RegExp(r'^(warung makan|warung|kantin|katering|rumah makan)\s+', caseSensitive: false), '').split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join(),
                  style: const TextStyle(color: AppColors.accent700, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(storeName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                  Text('${s.user?.name ?? ''} · ${s.user?.email ?? ''}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12.5)),
                ]),
              ),
            ]),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
              child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.verified_user_outlined, color: Colors.white, size: 16),
                SizedBox(width: 8),
                Expanded(
                  child: Text('Data toko terisolasi di server. Foto buku dihapus otomatis sesuai kebijakan retensi.',
                      style: TextStyle(color: Colors.white, fontSize: 12, height: 1.4)),
                ),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 14),
        // ---------- Toko ----------
        Panel(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Row(children: [
              IconBox(Icons.storefront_outlined, bg: AppColors.brand50, fg: AppColors.brand, size: 36, iconSize: 18, radius: 10),
              SizedBox(width: 10),
              Text('Toko', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ]),
            const SizedBox(height: 16),
            const FieldLabel('Nama usaha'),
            TextField(controller: _name),
            const SizedBox(height: 18),
            Row(children: [
              const Expanded(child: Text('Buffer produksi', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppColors.ink2))),
              Pill.green('${_buffer.round()}%'),
            ]),
            Slider(value: _buffer, min: 0, max: 30, divisions: 30, onChanged: (v) => setState(() => _buffer = v)),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: AppColors.accent50, borderRadius: BorderRadius.circular(12)),
              child: Text('Contoh: estimasi 40 porsi → disarankan ${(40 * (1 + _buffer / 100)).ceil()} porsi',
                  style: const TextStyle(color: AppColors.accent700, fontSize: 12.5, fontWeight: FontWeight.w600)),
            ),
            const SizedBox(height: 8),
            const Text('Lebih besar = lebih jarang kehabisan, tetapi potensi sisa bertambah.', style: TextStyle(color: AppColors.muted, fontSize: 12)),
            const SizedBox(height: 14),
            FilledButton(onPressed: _busy ? null : _save, child: const Text('Simpan pengaturan')),
          ]),
        ),
        const SizedBox(height: 14),
        Panel(
          padding: EdgeInsets.zero,
          child: Column(children: [
            ListTile(
              leading: const IconBox(Icons.dns_outlined, bg: AppColors.info50, fg: AppColors.infoInk, size: 36, iconSize: 18, radius: 10),
              title: const Text('Alamat server', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(Api.I.baseUrl, style: const TextStyle(fontSize: 12)),
              trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
              onTap: () async {
                await showServerDialog(context);
                setState(() {});
              },
            ),
            const Divider(height: 1),
            ListTile(
              leading: const IconBox(Icons.logout_rounded, bg: AppColors.danger50, fg: AppColors.danger, size: 36, iconSize: 18, radius: 10),
              title: const Text('Keluar', style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700)),
              onTap: () => ref.read(sessionProvider.notifier).logout(),
            ),
          ]),
        ),
        const SizedBox(height: 22),
        const SectionHeader('Log audit'),
        const Text('Aktivitas terakhir, termasuk perubahan data riwayat.', style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
        const SizedBox(height: 10),
        Panel(
          padding: EdgeInsets.zero,
          child: Column(children: [
            if (_events.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Belum ada aktivitas.', style: TextStyle(color: AppColors.muted))),
            for (final (i, e) in _events.take(40).indexed) ...[
              if (i > 0) const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(children: [
                  IconBox(_icon('${e['type']}'), bg: _tone('${e['type']}').$1, fg: _tone('${e['type']}').$2, size: 34, iconSize: 17, radius: 10),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_label[e['type']] ?? '${e['type']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                      Text('${e['actor_name'] ?? 'Sistem'} · ${dateTime(e['created_at'])}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                    ]),
                  ),
                ]),
              ),
            ],
          ]),
        ),
      ]),
    );
  }
}
