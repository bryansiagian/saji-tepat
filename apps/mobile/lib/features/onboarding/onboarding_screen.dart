import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/coach_tour.dart';
import '../../widgets/common.dart';
import '../auth/login_screen.dart' show FieldLabel;
import '../home/home_shell.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});
  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

/// Satu panduan per langkah onboarding: Usaha → Menu → Data.
final _tours = [Tour('mulai_usaha'), Tour('mulai_menu'), Tour('mulai_data')];
final _progressKey = GlobalKey(debugLabel: 'tour.mulai.progres');
List<TourStep> _tourSteps(int step) => switch (step) {
      0 => [
          TourStep(_progressKey, 'Tiga langkah singkat', 'Isi nama usaha, tambahkan menu, lalu pilih cara memasukkan data. Kurang dari 2 menit.'),
          const TourStep('nama', 'Nama usaha', 'Nama kantin atau katering kamu. Bisa diubah nanti di Pengaturan.'),
          const TourStep('lanjut', 'Lanjut', 'Simpan nama usaha dan lanjut ke menu.'),
        ],
      1 => [
          const TourStep('menu', 'Menu yang dijual', 'Tulis 1–3 menu utama dulu, misalnya Nasi Goreng. Harga, foto, dan kategori bisa dilengkapi nanti.'),
          const TourStep('baris', 'Tambah baris', 'Tambah kolom isian kalau menunya lebih banyak (sampai 6).'),
          const TourStep('simpan', 'Simpan menu', 'Simpan menu dan lanjut ke langkah terakhir.'),
        ],
      _ => [
          const TourStep('buku', 'Punya buku catatan?', 'Paling disarankan: foto buku catatan penjualan, AI yang membacanya.'),
          const TourStep('file', 'Punya file Excel/CSV?', 'Unggah riwayat penjualan dari Excel atau Google Sheets.'),
          const TourStep('manual', 'Isi manual', 'Catat rekap harian langsung di aplikasi.'),
          const TourStep('kosong', 'Mulai tanpa histori', 'Belum punya catatan? Mulai saja, rekomendasi muncul setelah 7 hari data.'),
        ],
    };

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final Set<int> _toured = {};
  Tour get _tour => _tours[_step];
  late int _step = ref.read(sessionProvider).menus.isNotEmpty ? 2 : 0;
  late final _storeName = TextEditingController(text: ref.read(sessionProvider).store?.name ?? '');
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
    // Panduan langkah ini tampil sekali, saat langkahnya pertama kali terbuka.
    if (_toured.add(_step)) {
      final step = _step;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _tours[step].autoStart(context, _tourSteps(step), stillValid: () => _step == step);
      });
    }
    return Scaffold(
      appBar: AppBar(
        title: const Logo(size: 30),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: HelpTipButton(
              onTour: () => _tour.start(context, _tourSteps(_step)),
              title: 'Mulai pakai SajiTepat',
              items: const [
                HelpItem(label: '1. Usaha', text: 'Nama kantin atau katering kamu.'),
                HelpItem(label: '2. Menu', text: 'Menu utama yang dijual setiap hari.'),
                HelpItem(label: '3. Data', text: 'Cara memasukkan penjualan: scan buku, impor file, atau manual.'),
              ],
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 32), children: [
          Row(key: _progressKey, children: [
            for (var i = 0; i < 3; i++) ...[
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: i < _step ? AppColors.brand50 : (i == _step ? AppColors.brand : AppColors.line), shape: BoxShape.circle),
                child: i < _step
                    ? const Icon(Icons.check_rounded, size: 16, color: AppColors.brand)
                    : Text('${i + 1}', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: i == _step ? Colors.white : AppColors.muted)),
              ),
              const SizedBox(width: 6),
              Text(const ['Usaha', 'Menu', 'Data'][i],
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: i == _step ? AppColors.ink : (i < _step ? AppColors.brand700 : AppColors.muted))),
              if (i < 2) Expanded(child: Container(height: 1.5, margin: const EdgeInsets.symmetric(horizontal: 8), color: i < _step ? AppColors.brand100 : AppColors.line)),
            ],
          ]),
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
        const Text('Kenalkan usahamu', style: _h1),
        const SizedBox(height: 6),
        const Text('Data setiap toko terpisah dan hanya bisa dilihat pemiliknya.', style: TextStyle(color: AppColors.muted)),
        const SizedBox(height: 22),
        const FieldLabel('Nama usaha'),
        TextField(key: _tours[0].key('nama'), controller: _storeName, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(hintText: 'Mis. Kantin Saji Tepat')),
        const SizedBox(height: 26),
        FilledButton(
          key: _tours[0].key('lanjut'),
          onPressed: _busy
              ? null
              : () => _run(() async {
                    await ref.read(sessionProvider.notifier).updateStore({'name': _storeName.text.trim()});
                    setState(() => _step = 1);
                  }),
          child: const Text('Lanjut'),
        ),
      ];

  List<Widget> _menuStep(SessionState s) => [
        const Text('Menu apa saja yang kamu jual?', style: _h1),
        const SizedBox(height: 6),
        const Text('Mulai dengan 1–3 menu utama. Satuan dihitung dalam porsi.', style: TextStyle(color: AppColors.muted)),
        const SizedBox(height: 16),
        if (s.menus.isNotEmpty) Wrap(spacing: 6, runSpacing: 6, children: [for (final m in s.menus) Pill.green(m.name)]),
        const SizedBox(height: 12),
        for (var i = 0; i < _menus.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: TextField(
              key: i == 0 ? _tours[1].key('menu') : null,
              controller: _menus[i],
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: 'Menu ${i + 1}', hintText: const ['Nasi Goreng', 'Ayam Geprek', 'Es Teh'][i % 3]),
            ),
          ),
        if (_menus.length < 6)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
                key: _tours[1].key('baris'),
                onPressed: () => setState(() => _menus.add(TextEditingController())),
                icon: const Icon(Icons.add),
                label: const Text('Tambah baris')),
          ),
        const SizedBox(height: 16),
        Row(children: [
          OutlinedButton(onPressed: () => setState(() => _step = 0), child: const Text('Kembali')),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
              key: _tours[1].key('simpan'),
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
    Widget choice(String tag, IconData icon, String title, String text, VoidCallback onTap, {bool highlight = false, Color bg = AppColors.brand50, Color fg = AppColors.brand}) => Padding(
          key: _tours[2].key(tag),
          padding: const EdgeInsets.only(bottom: 10),
          child: Material(
            color: highlight ? AppColors.accent50 : AppColors.surface,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: highlight ? AppColors.accent100 : AppColors.line)),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: _busy ? null : onTap,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(color: highlight ? AppColors.accent : bg, borderRadius: BorderRadius.circular(14)),
                    child: Icon(icon, color: highlight ? Colors.white : fg),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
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
      const Text('Bagaimana kamu ingin memasukkan data penjualan?', style: _h1),
      const SizedBox(height: 6),
      const Text('Pilih salah satu. Cara lain tetap bisa dipakai nanti.', style: TextStyle(color: AppColors.muted)),
      const SizedBox(height: 18),
      choice('buku', Icons.photo_camera_outlined, 'Saya punya buku catatan', 'Foto halaman buku, AI membaca, kamu periksa & konfirmasi.', () => _finish(3, push: '/scan'), highlight: true),
      choice('file', Icons.upload_file_outlined, 'Saya punya CSV / Excel', 'Unggah file, cek pratinjau, lalu simpan.', () => _finish(3, push: '/impor'), bg: AppColors.info50, fg: AppColors.infoInk),
      choice('manual', Icons.edit_note_rounded, 'Isi manual', 'Catat rekap per hari di tab Rekap.', () => _finish(2)),
      choice('kosong', Icons.auto_awesome_outlined, 'Mulai tanpa histori', 'Rencanakan manual; rekomendasi muncul setelah 7 hari data.', () => _finish(1), bg: AppColors.stockout50, fg: AppColors.stockout),
    ];
  }
}

const _h1 = TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.6, height: 1.2);
