import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/photo.dart';
import '../../widgets/coach_tour.dart';
import '../../widgets/common.dart';
import '../dashboard/dashboard_screen.dart';
import '../history/history_screen.dart';
import '../plan/plan_screen.dart';
import '../recap/recap_screen.dart';

/// Tab aktif (bisa diubah dari layar lain, mis. setelah onboarding).
/// 0 Beranda · 1 Rencana · 2 Rekap (input manual) · 3 Riwayat · 4 Lainnya
final homeTab = ValueNotifier<int>(0);

/// Penanda taskbar & tombol "+" untuk panduan sorotan (dipakai di panduan Beranda).
final shellTour = Tour('shell');

/// Langkah panduan untuk taskbar (ditambahkan di akhir panduan Beranda).
List<TourStep> get shellTourSteps => [
  TourStep(shellTour.key('tab0'), 'Beranda', 'Ringkasan harian: rencana hari ini, rekap kemarin, dan tren 7 hari.', pad: 2),
  TourStep(shellTour.key('tab1'), 'Rencana', 'Rekomendasi berapa porsi yang dimasak per menu. Setujui atau ubah angkanya di sini.', pad: 2),
  TourStep(shellTour.key('fab'), 'Tambah data', 'Tombol utama untuk memasukkan penjualan: scan buku catatan, impor Excel/CSV, atau isi rekap manual.', pad: 4),
  TourStep(shellTour.key('tab3'), 'Riwayat', 'Semua catatan penjualan per hari. Ketuk satu hari untuk melihat atau mengubah detailnya.', pad: 2),
  TourStep(shellTour.key('tab4'), 'Lainnya', 'Kelola menu & kategori, scan buku, impor file, pengaturan toko, dan buka versi web.', pad: 2),
];

/// Tanggal target yang dibuka saat beralih ke tab Rencana (null = default tanggal aktif).
final planDate = ValueNotifier<String?>(null);

final _inputTour = Tour('tambah_data');
const _inputSteps = [
  TourStep('scan', 'Scan buku catatan', 'Paling cepat kalau penjualan dicatat di buku: foto halamannya, AI membaca, kamu periksa.'),
  TourStep('impor', 'Impor CSV / Excel', 'Kalau riwayat penjualan sudah ada di Excel atau Google Sheets.'),
  TourStep('manual', 'Input manual', 'Isi rekap hari ini langsung: diproduksi, terjual, dan terbuang.'),
];

/// Pilihan cara memasukkan data penjualan: Scan, Impor CSV, atau Input manual.
/// Dipanggil dari tombol tengah taskbar dan dari tombol "Tambah data" di layar lain.
Future<void> showInputSheet(BuildContext context) {
  HapticFeedback.selectionClick();
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    // Tinggi mengikuti isi (bawaan Flutter dibatasi ±56% layar → isi bisa meluap di HP kecil).
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    builder: (c) {
      Widget option(String tag, IconData icon, Color bg, Color fg, String title, String sub, VoidCallback onTap, {String? badge}) => Padding(
        key: _inputTour.key(tag),
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: AppColors.line),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () {
              Navigator.pop(c);
              onTap();
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
              child: Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
                    child: Icon(icon, color: fg, size: 26),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                            ),
                            if (badge != null) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(color: AppColors.accent50, borderRadius: BorderRadius.circular(99)),
                                child: Text(
                                  badge,
                                  style: const TextStyle(color: AppColors.accent700, fontWeight: FontWeight.w800, fontSize: 10.5),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(sub, style: const TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.35)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
                ],
              ),
            ),
          ),
        ),
      );
      return TourAutoStart(
        tour: _inputTour,
        steps: _inputSteps,
        child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                const Expanded(child: Text('Tambah data penjualan', style: AppText.sheetTitle)),
                HelpTipButton(
                  small: true,
                  onTour: () => _inputTour.start(c, _inputSteps),
                  title: 'Tambah data penjualan',
                  items: const [
                    HelpItem(label: 'Scan', text: 'Foto buku catatan, AI membaca.'),
                    HelpItem(label: 'Impor', text: 'Unggah file Excel/CSV.'),
                    HelpItem(label: 'Manual', text: 'Isi rekap harian langsung.'),
                  ],
                ),
              ]),
              const SizedBox(height: 4),
              const Text('Pilih cara yang paling mudah untukmu.', style: TextStyle(color: AppColors.muted)),
              const SizedBox(height: 16),
              option(
                'scan',
                Icons.photo_camera_rounded,
                AppColors.accent50,
                AppColors.accent,
                'Scan buku catatan',
                'Foto halaman buku, AI membaca, kamu periksa. Bisa banyak halaman.',
                () => context.push('/scan'),
                badge: 'AI',
              ),
              option(
                'impor',
                Icons.upload_file_rounded,
                AppColors.info50,
                AppColors.infoInk,
                'Impor CSV / Excel',
                'Unggah riwayat dari Excel atau Google Sheets. Kolom dibaca otomatis.',
                () => context.push('/impor'),
                badge: 'AI',
              ),
              option(
                'manual',
                Icons.edit_note_rounded,
                AppColors.brand50,
                AppColors.brand,
                'Input manual',
                'Catat produksi, terjual, dan terbuang hari ini.',
                () => homeTab.value = 2,
              ),
            ],
          ),
        ),
      ),
      );
    },
  );
}

class HomeShell extends ConsumerWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ValueListenableBuilder<int>(
      valueListenable: homeTab,
      builder: (context, tab, _) {
        final body = switch (tab) {
          0 => const DashboardScreen(),
          1 => const PlanScreen(),
          2 => const RecapScreen(),
          3 => const HistoryScreen(),
          _ => const _MoreScreen(),
        };
        return Scaffold(
          body: body,
          // Tombol tengah ditambatkan ke taskbar oleh Scaffold → posisi, ruang, dan area sentuh dihitung benar.
          floatingActionButton: shellTour.mark('fab', InputFab(onPressed: () => showInputSheet(context))),
          floatingActionButtonLocation: const LoweredCenterDocked(),
          bottomNavigationBar: AppBottomBar(tab: tab, onTab: (i) => homeTab.value = i, onInput: () => showInputSheet(context)),
        );
      },
    );
  }
}

/// Posisi tombol "+": di tengah taskbar, sedikit lebih rendah dari centerDocked bawaan
/// (bawaan menaruh titik tengah tombol tepat di tepi atas taskbar → terlihat terlalu tinggi).
class LoweredCenterDocked extends FloatingActionButtonLocation {
  final double drop;
  const LoweredCenterDocked({this.drop = 14});
  @override
  Offset getOffset(ScaffoldPrelayoutGeometry g) {
    final o = FloatingActionButtonLocation.centerDocked.getOffset(g);
    return Offset(o.dx, o.dy + drop);
  }
}

/// Tombol bulat "+" di tengah taskbar (FloatingActionButton yang ditambatkan).
class InputFab extends StatelessWidget {
  final VoidCallback onPressed;
  const InputFab({super.key, required this.onPressed});
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Input data: scan, impor Excel atau CSV, atau manual',
    excludeSemantics: true,
    child: Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.surface, width: 4),
        boxShadow: [BoxShadow(color: AppColors.brand.withValues(alpha: 0.4), blurRadius: 14, offset: const Offset(0, 6))],
      ),
      child: Material(
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: const BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [AppColors.brand, AppColors.brand700]),
          ),
          child: InkWell(
            onTap: onPressed,
            child: const Center(child: Icon(Icons.add_rounded, color: Colors.white, size: 28)),
          ),
        ),
      ),
    ),
  );
}

/// Taskbar: 2 tab · celah untuk tombol "+" · 2 tab.
class AppBottomBar extends StatelessWidget {
  final int tab;
  final ValueChanged<int> onTab;
  final VoidCallback onInput;
  const AppBottomBar({super.key, required this.tab, required this.onTab, required this.onInput});

  static const double height = 66;

  @override
  Widget build(BuildContext context) {
    Widget item(int i, IconData icon, IconData activeIcon, String label) {
      final on = tab == i;
      return Expanded(
        child: shellTour.mark('tab$i', Semantics(
          selected: on,
          button: true,
          label: label,
          excludeSemantics: true,
          child: InkResponse(
            onTap: () {
              if (!on) HapticFeedback.selectionClick();
              onTab(i);
            },
            radius: 34,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  width: on ? 50 : 40,
                  height: 28,
                  decoration: BoxDecoration(color: on ? AppColors.brand50 : Colors.transparent, borderRadius: BorderRadius.circular(99)),
                  child: Icon(on ? activeIcon : icon, size: 22, color: on ? AppColors.brand : AppColors.muted),
                ),
                const SizedBox(height: 3),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.2,
                    fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                    color: on ? AppColors.brand : AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
        )),
      );
    }

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        boxShadow: [BoxShadow(color: Color(0x1F0F3323), blurRadius: 20, offset: Offset(0, -4))],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: height,
          child: Row(
            children: [
              item(0, Icons.home_outlined, Icons.home_rounded, 'Beranda'),
              item(1, Icons.calendar_today_outlined, Icons.calendar_today_rounded, 'Rencana'),
              // Celah untuk tombol "+" (digambar Scaffold di atas taskbar).
              const Expanded(child: SizedBox()),
              item(3, Icons.history_rounded, Icons.history_rounded, 'Riwayat'),
              item(4, Icons.grid_view_outlined, Icons.grid_view_rounded, 'Lainnya'),
            ],
          ),
        ),
      ),
    );
  }
}

/// Membuka dashboard web di browser luar. Sesi login web terpisah dari aplikasi,
/// jadi di web perlu masuk sekali dengan email & kata sandi yang sama.
Future<void> _openWeb(BuildContext context) async {
  final ok = await launchUrl(Uri.parse('$kWebUrl/dashboard'), mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) showSnack(context, 'Tidak dapat membuka browser. Buka $kWebUrl secara manual.', error: true);
}

class _MoreScreen extends ConsumerStatefulWidget {
  const _MoreScreen();
  @override
  ConsumerState<_MoreScreen> createState() => _MoreScreenState();
}

class _MoreScreenState extends ConsumerState<_MoreScreen> {
  final _tour = Tour('lainnya');
  List<TourStep> get _steps => const [
        TourStep('toko', 'Toko kamu', 'Nama dan foto toko yang sedang aktif. Ubah lewat Pengaturan.'),
        TourStep('menu', 'Menu & kategori', 'Tambah atau ubah menu, harga, foto, kategori, dan alias (singkatan di buku catatan) supaya AI mengenali menunya.'),
        TourStep('scan', 'Scan buku catatan', 'Foto halaman buku catatan penjualan, AI membaca tulisannya, lalu kamu periksa sebelum disimpan.'),
        TourStep('impor', 'Impor CSV / Excel', 'Unggah file riwayat penjualan. Judul kolom boleh bebas, AI yang mencocokkan.'),
        TourStep('pengaturan', 'Pengaturan', 'Profil, toko, cadangan produksi, zona waktu, kata sandi, dan memutar ulang semua panduan.'),
        TourStep('web', 'Dashboard web', 'Buka SajiTepat versi web di browser. Datanya sama dengan aplikasi ini.'),
      ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _tour.autoStart(context, _steps, stillValid: () => homeTab.value == 4);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(sessionProvider);
    Widget tile(String tag, IconData icon, String title, String sub, VoidCallback onTap, {Color color = AppColors.brand}) => _tour.mark(tag, Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        padding: EdgeInsets.zero,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          leading: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: color),
          ),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text(sub, style: const TextStyle(fontSize: 12.5)),
          trailing: const Icon(Icons.chevron_right),
          onTap: onTap,
        ),
      ),
    ));
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 64),
          children: [
            PageHeader(
              'Lainnya',
              subtitle: 'Kelola menu, unggah data, dan pengaturan toko',
              help: HelpTipButton(
                onTour: () => _tour.start(context, _steps),
                title: 'Menu Lainnya',
                items: [
                  HelpItem(label: 'Menu & Data', text: 'Kelola daftar menu dan kategori, scan buku catatan dengan AI, atau impor file Excel/CSV.'),
                  HelpItem(label: 'Akun & Pengaturan', text: 'Ubah profil toko, persentase cadangan masak, zona waktu, dan buka versi web.'),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _tour.mark('toko', Panel(
              color: AppColors.surface2,
              child: Row(
                children: [
                  PhotoBox(url: s.store?.photoUrl, size: 44, radius: 14, semanticLabel: 'Foto toko', fallback: const IconBox(Icons.storefront_rounded, bg: AppColors.brand50, fg: AppColors.brand, size: 44, iconSize: 22, radius: 14)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.store?.name ?? '', style: const TextStyle(fontWeight: FontWeight.w800)),
                        Text(s.user?.name ?? '', style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
                      ],
                    ),
                  ),
                ],
              ),
            )),
            const SizedBox(height: 18),
            const SectionHeader('Menu & Data'),
            const SizedBox(height: 10),
            tile(
              'menu',
              Icons.restaurant_menu_outlined,
              'Menu & kategori',
              'Tambah, ubah, kelompokkan, dan atur alias menu',
              () => context.push('/menu'),
              color: AppColors.warn,
            ),
            tile(
              'scan',
              Icons.photo_camera_rounded,
              'Scan buku catatan (AI)',
              'Foto halaman buku catatan, AI membaca otomatis',
              () => context.push('/scan'),
              color: AppColors.accent,
            ),
            tile(
              'impor',
              Icons.upload_file_rounded,
              'Impor CSV / Excel (AI)',
              'Unggah file riwayat, kolom dipetakan otomatis',
              () => context.push('/impor'),
              color: AppColors.infoInk,
            ),
            const SizedBox(height: 10),
            const SectionHeader('Akun & Lainnya'),
            const SizedBox(height: 10),
            tile(
              'pengaturan',
              Icons.settings_outlined,
              'Pengaturan',
              'Nama, toko, buffer produksi, zona waktu, kata sandi',
              () => context.push('/pengaturan'),
              color: AppColors.ink2,
            ),
            tile(
              'web',
              Icons.laptop_mac_rounded,
              'Dashboard web',
              'Buka ${Uri.parse(kWebUrl).host} di browser',
              () => _openWeb(context),
              color: AppColors.brand,
            ),
          ],
        ),
      ),
    );
  }
}
