import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/photo.dart';
import '../../widgets/common.dart';
import '../dashboard/dashboard_screen.dart';
import '../history/history_screen.dart';
import '../plan/plan_screen.dart';
import '../recap/recap_screen.dart';

/// Tab aktif (bisa diubah dari layar lain, mis. setelah onboarding).
/// 0 Beranda · 1 Rencana · 2 Rekap (input manual) · 3 Riwayat · 4 Lainnya
final homeTab = ValueNotifier<int>(0);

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
      Widget option(IconData icon, Color bg, Color fg, String title, String sub, VoidCallback onTap, {String? badge}) => Padding(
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
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Tambah data penjualan', style: AppText.sheetTitle),
              const SizedBox(height: 4),
              const Text('Pilih cara yang paling mudah untukmu.', style: TextStyle(color: AppColors.muted)),
              const SizedBox(height: 16),
              option(
                Icons.photo_camera_rounded,
                AppColors.accent50,
                AppColors.accent,
                'Scan buku catatan',
                'Foto halaman buku, AI membaca, kamu periksa. Bisa banyak halaman.',
                () => context.push('/scan'),
                badge: 'AI',
              ),
              option(
                Icons.upload_file_rounded,
                AppColors.info50,
                AppColors.infoInk,
                'Impor CSV / Excel',
                'Unggah riwayat dari Excel atau Google Sheets. Kolom dibaca otomatis.',
                () => context.push('/impor'),
                badge: 'AI',
              ),
              option(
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
          floatingActionButton: InputFab(onPressed: () => showInputSheet(context)),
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
    label: 'Input data: scan, impor CSV, atau manual',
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
        child: Semantics(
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
        ),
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

class _MoreScreen extends ConsumerWidget {
  const _MoreScreen();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(sessionProvider);
    Widget tile(IconData icon, String title, String sub, VoidCallback onTap, {Color color = AppColors.brand}) => Padding(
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
    );
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 64),
          children: [
            const PageHeader(
              'Lainnya',
              subtitle: 'Semua menu & rekapan dalam satu tempat',
              help: HelpTipButton(
                title: 'Menu Lainnya',
                items: [
                  HelpItem(label: 'Rekapan & Rencana', text: 'Akses cepat ke Rekap harian, Riwayat penjualan, Rencana produksi, dan Beranda.'),
                  HelpItem(label: 'Input & Data', text: 'Scan buku catatan dengan AI, Impor CSV/Excel, serta kelola Menu & kategori.'),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Panel(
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
            ),
            const SizedBox(height: 18),
            const SectionHeader('Rekapan & Rencana'),
            const SizedBox(height: 10),
            tile(
              Icons.edit_note_rounded,
              'Rekap harian',
              'Input produksi, terjual, terbuang, dan stok habis hari ini',
              () => homeTab.value = 2,
              color: AppColors.brand,
            ),
            tile(
              Icons.history_rounded,
              'Riwayat penjualan',
              'Lihat, ubah, atau tambah catatan penjualan per tanggal',
              () => homeTab.value = 3,
              color: AppColors.brand700,
            ),
            tile(
              Icons.calendar_today_rounded,
              'Rencana produksi',
              'Cek rekomendasi porsi & konfirmasi jumlah masak',
              () => homeTab.value = 1,
              color: AppColors.accent700,
            ),
            tile(
              Icons.home_rounded,
              'Dashboard ringkasan',
              'Ringkasan penjualan, terbuang, dan tren 7 hari',
              () => homeTab.value = 0,
              color: AppColors.infoInk,
            ),
            const SizedBox(height: 10),
            const SectionHeader('Input & Data'),
            const SizedBox(height: 10),
            tile(
              Icons.photo_camera_rounded,
              'Scan buku catatan (AI)',
              'Foto halaman buku catatan, AI membaca otomatis',
              () => context.push('/scan'),
              color: AppColors.accent,
            ),
            tile(
              Icons.upload_file_rounded,
              'Impor CSV / Excel (AI)',
              'Unggah file riwayat, kolom dipetakan otomatis',
              () => context.push('/impor'),
              color: AppColors.infoInk,
            ),
            tile(
              Icons.restaurant_menu_outlined,
              'Menu & kategori',
              'Tambah, ubah, kelompokkan, dan atur alias menu',
              () => context.push('/menu'),
              color: AppColors.warn,
            ),
            const SizedBox(height: 10),
            const SectionHeader('Akun & Lainnya'),
            const SizedBox(height: 10),
            tile(
              Icons.settings_outlined,
              'Pengaturan',
              'Nama, toko, buffer produksi, zona waktu, kata sandi',
              () => context.push('/pengaturan'),
              color: AppColors.ink2,
            ),
            tile(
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
