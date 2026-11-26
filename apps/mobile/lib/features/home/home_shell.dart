import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../dashboard/dashboard_screen.dart';
import '../history/history_screen.dart';
import '../plan/plan_screen.dart';
import '../recap/recap_screen.dart';

/// Tab aktif (bisa diubah dari layar lain, mis. setelah onboarding).
final homeTab = ValueNotifier<int>(0);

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
          bottomNavigationBar: DecoratedBox(
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.line)),
              boxShadow: [BoxShadow(color: Color(0x1A0F3323), blurRadius: 16, offset: Offset(0, -2))],
            ),
            child: NavigationBar(
              selectedIndex: tab,
              onDestinationSelected: (i) => homeTab.value = i,
              destinations: const [
                NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Beranda'),
                NavigationDestination(icon: Icon(Icons.calendar_today_outlined), selectedIcon: Icon(Icons.calendar_today_rounded), label: 'Rencana'),
                NavigationDestination(icon: Icon(Icons.fact_check_outlined), selectedIcon: Icon(Icons.fact_check_rounded), label: 'Rekap'),
                NavigationDestination(icon: Icon(Icons.history_rounded), selectedIcon: Icon(Icons.history_rounded), label: 'Riwayat'),
                NavigationDestination(icon: Icon(Icons.grid_view_outlined), selectedIcon: Icon(Icons.grid_view_rounded), label: 'Lainnya'),
              ],
            ),
          ),
        );
      },
    );
  }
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
      appBar: AppBar(title: const Text('Lainnya'), toolbarHeight: 64),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
        Panel(
          color: AppColors.surface2,
          child: Row(children: [
            MenuAvatar((s.store?.name ?? '?').replaceFirst(RegExp(r'^(warung makan|warung|kantin|katering|rumah makan)\s+', caseSensitive: false), ''), size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.store?.name ?? '', style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(s.user?.email ?? '', style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
                if (s.store?.isSimulation == true) const Padding(padding: EdgeInsets.only(top: 6), child: SimulasiBadge()),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 16),
        tile(Icons.photo_camera_outlined, 'Scan buku catatan', 'Foto halaman buku → AI membaca → kamu periksa', () => context.push('/scan'), color: AppColors.accent),
        tile(Icons.upload_file_outlined, 'Impor CSV', 'Unggah riwayat dari Excel / Google Sheets', () => context.push('/impor'), color: AppColors.produced),
        tile(Icons.restaurant_menu_outlined, 'Menu', 'Tambah, ubah, alias nama di buku', () => context.push('/menu'), color: AppColors.warn),
        tile(Icons.settings_outlined, 'Pengaturan', 'Buffer produksi, server, log audit, keluar', () => context.push('/pengaturan'), color: AppColors.ink2),
      ]),
    );
  }
}
