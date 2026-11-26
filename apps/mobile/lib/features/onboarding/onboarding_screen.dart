import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../home/home_shell.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});
  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  late int _step = ref.read(sessionProvider).menus.isNotEmpty ? 2 : 0;
  late final _storeName = TextEditingController(text: ref.read(sessionProvider).store?.name ?? '');
  late double _buffer = (ref.read(sessionProvider).store?.bufferPercent ?? 0).toDouble();
  final List<TextEditingController> _menus = [TextEditingController(), TextEditingController()];
  bool _busy = false;
  String? _error;

  Future<void> _run(Future<void> Function() f) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await f();
    } catch (e) {
      setState(() => _error = errMsg(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _finish(int tab, {String? push}) => _run(() async {
        await ref.read(sessionProvider.notifier).updateStore({'onboarding_done': true});
        homeTab.value = tab;
        if (!mounted) return;
        context.go('/');
        if (push != null) context.push(push);
      });

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(sessionProvider);
    return Scaffold(
      appBar: AppBar(title: const Logo(size: 30)),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 32), children: [
          Row(children: List.generate(3, (i) {
            final on = i <= _step;
            return Expanded(
              child: Container(
                height: 6,
                margin: EdgeInsets.only(right: i < 2 ? 6 : 0),
                decoration: BoxDecoration(color: on ? AppColors.brand : AppColors.line, borderRadius: BorderRadius.circular(9)),
              ),
            );
          })),
          const SizedBox(height: 8),
          Text('Langkah ${_step + 1} dari 3', style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600, fontSize: 12.5)),
          const SizedBox(height: 18),
          if (_step == 0) ..._storeStep(),
          if (_step == 1) ..._menuStep(s),
          if (_step == 2) ..._sourceStep(),
          if (_error != null) ...[const SizedBox(height: 14), AlertBox.danger(_error!)],
        ]),
      ),
    );
  }

  List<Widget> _storeStep() => [
        Text('Kenalkan usaha Anda', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 6),
        const Text('Data setiap toko terpisah dan hanya bisa dilihat pemiliknya.', style: TextStyle(color: AppColors.muted)),
        const SizedBox(height: 22),
        TextField(controller: _storeName, decoration: const InputDecoration(labelText: 'Nama usaha')),
        const SizedBox(height: 20),
        Row(children: [
          const Expanded(child: Text('Cadangan produksi (buffer)', style: TextStyle(fontWeight: FontWeight.w700))),
          Pill.green('${_buffer.round()}%'),
        ]),
        Slider(value: _buffer, min: 0, max: 30, divisions: 30, onChanged: (v) => setState(() => _buffer = v)),
        const Text('Tambahan di atas estimasi agar tidak cepat kehabisan. 0% = tanpa cadangan.', style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
        const SizedBox(height: 26),
        FilledButton(
          onPressed: _busy
              ? null
              : () => _run(() async {
                    await ref.read(sessionProvider.notifier).updateStore({'name': _storeName.text.trim(), 'buffer_percent': _buffer.round()});
                    setState(() => _step = 1);
                  }),
          child: const Text('Lanjut'),
        ),
      ];

  List<Widget> _menuStep(SessionState s) => [
        Text('Menu apa saja yang Anda jual?', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 6),
        const Text('Mulai dengan 1–3 menu utama. Satuan dihitung dalam porsi.', style: TextStyle(color: AppColors.muted)),
        const SizedBox(height: 16),
        if (s.menus.isNotEmpty) Wrap(spacing: 6, runSpacing: 6, children: [for (final m in s.menus) Pill.green(m.name)]),
        const SizedBox(height: 12),
        for (var i = 0; i < _menus.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: TextField(
              controller: _menus[i],
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: 'Menu ${i + 1}', hintText: const ['Nasi Goreng', 'Ayam Geprek', 'Es Teh'][i % 3]),
            ),
          ),
        if (_menus.length < 6)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(onPressed: () => setState(() => _menus.add(TextEditingController())), icon: const Icon(Icons.add), label: const Text('Tambah baris')),
          ),
        const SizedBox(height: 16),
        Row(children: [
          OutlinedButton(onPressed: () => setState(() => _step = 0), child: const Text('Kembali')),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
              onPressed: _busy
                  ? null
                  : () => _run(() async {
                        final names = _menus.map((c) => c.text.trim()).where((t) => t.isNotEmpty).toList();
                        if (names.isEmpty && s.menus.isEmpty) throw ApiException(0, 'X', 'Tambahkan minimal satu menu.');
                        for (final n in names) {
                          await Api.I.post('/api/v1/menus', {'name': n});
                        }
                        await ref.read(sessionProvider.notifier).loadMenus();
                        setState(() => _step = 2);
                      }),
              child: Text(_busy ? 'Menyimpan…' : 'Simpan menu'),
            ),
          ),
        ]),
      ];

  List<Widget> _sourceStep() {
    Widget choice(IconData icon, String title, String text, VoidCallback onTap, {bool highlight = false}) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Material(
            color: highlight ? AppColors.brand50 : AppColors.surface,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: highlight ? AppColors.brand100 : AppColors.line)),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: _busy ? null : onTap,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(color: highlight ? AppColors.brand : AppColors.brand50, borderRadius: BorderRadius.circular(14)),
                    child: Icon(icon, color: highlight ? Colors.white : AppColors.brand),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                      Text(text, style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
                    ]),
                  ),
                  const Icon(Icons.chevron_right, color: AppColors.muted),
                ]),
              ),
            ),
          ),
        );
    return [
      Text('Bagaimana Anda ingin memasukkan data penjualan?', style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 6),
      const Text('Pilih salah satu. Cara lain tetap bisa dipakai nanti.', style: TextStyle(color: AppColors.muted)),
      const SizedBox(height: 18),
      choice(Icons.document_scanner_outlined, 'Saya punya buku catatan', 'Foto halaman buku, AI membaca, Anda periksa & konfirmasi.', () => _finish(3, push: '/scan'), highlight: true),
      choice(Icons.table_chart_outlined, 'Saya punya CSV / Excel', 'Unggah file, cek pratinjau, lalu simpan.', () => _finish(3, push: '/impor')),
      choice(Icons.edit_note_rounded, 'Isi manual', 'Catat rekap per hari di tab Rekap.', () => _finish(2)),
      choice(Icons.auto_awesome_outlined, 'Mulai tanpa histori', 'Rencanakan manual; rekomendasi muncul setelah 7 hari data.', () => _finish(1)),
    ];
  }
}
