import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/photo.dart';
import '../../widgets/coach_tour.dart';
import '../../widgets/common.dart';
import '../home/home_shell.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});
  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  static const _range = 30;
  Summary? _sum;
  List<Recommendation> _plan = [];
  String? _error;
  bool _loading = true;
  final _tour = Tour('beranda');

  List<TourStep> get _steps => [
        const TourStep('kosong', 'Mulai dari sini', 'Belum ada data penjualan. Ketuk Tambah data untuk scan buku catatan, impor Excel/CSV, atau isi manual.'),
        const TourStep('hero', 'Rencana hari ini', 'Total porsi yang disarankan untuk dimasak hari ini dan berapa menu yang sudah kamu konfirmasi. Ketuk tombolnya untuk membuka rencana.'),
        const TourStep('rekap', 'Rekap kemarin', 'Berapa porsi yang diproduksi, terjual, dan terbuang pada hari terakhir yang tercatat.'),
        const TourStep('tren', 'Tren 7 hari', 'Grafik tiap hari: hijau terjual, kuning sisa yang masih layak, merah terbuang.'),
        const TourStep('aksi', 'Aksi cepat', 'Pintasan ke Scan buku, Rekap harian, Impor file, dan daftar Menu.'),
        const TourStep('menu', 'Menu hari ini', 'Rekomendasi porsi tiap menu untuk hari ini. Ketuk salah satu untuk membuka Rencana.'),
        const TourStep('help', 'Tombol bantuan', 'Di setiap halaman ada tombol ? untuk penjelasan singkat dan memutar ulang panduan ini.'),
        const TourStep('setelan', 'Pengaturan', 'Ubah profil toko, cadangan produksi, zona waktu, dan kata sandi.'),
        ...shellTourSteps,
      ];

  void _startTour() => _tour.start(context, _steps);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final today = todayStore();
    try {
      final r = await Future.wait([
        Api.I.get('/api/v1/reports/summary', query: {'from': addDays(today, -(_range - 1)), 'to': today}),
        Api.I.get('/api/v1/recommendations', query: {'date': today}),
      ]);
      setState(() {
        _sum = Summary.fromJson(r[0]);
        _plan = (r[1]['items'] as List).map((e) => Recommendation.fromJson(e)).toList();
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _tour.autoStart(context, _steps, stillValid: () => homeTab.value == 0);
      });
    } catch (e) {
      setState(() => _error = errMsg(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(sessionProvider);
    final h = DateTime.now().hour;
    final greet = h < 11 ? 'Selamat pagi' : h < 15 ? 'Selamat siang' : h < 18 ? 'Selamat sore' : 'Selamat malam';
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 64), children: [
            // ---------- Header ----------
            Row(children: [
              PhotoBox(url: s.store?.photoUrl, size: 44, radius: 14, semanticLabel: 'Foto toko', fallback: const IconBox(Icons.storefront_rounded, bg: AppColors.brand50, fg: AppColors.brand, size: 44, iconSize: 22, radius: 14)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('$greet, ${_callName(s.user?.name ?? '')}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -0.2)),
                  Text(dayLong(todayStore()), style: const TextStyle(color: AppColors.muted, fontSize: 12.5, fontWeight: FontWeight.w500)),
                ]),
              ),
              const SizedBox(width: 8),
              _tour.mark('help', HelpTipButton(
                onTour: _startTour,
                title: 'Tentang Beranda',
                items: [
                  HelpItem(label: 'Rencana hari ini', text: 'Total porsi yang disarankan atau sudah dikonfirmasi untuk hari ini.'),
                  HelpItem(label: 'Terjual & Terbuang', text: 'Persentase terbuang dihitung dari porsi terbuang dibagi produksi pada catatan lengkap.'),
                  HelpItem(label: 'Stok habis', text: 'Menu yang stoknya habis di hari itu; sudah diperhitungkan dalam rekomendasi.'),
                  HelpItem(label: 'Perkiraan omzet', text: 'Aktifkan di Pengaturan jika ingin melihat estimasi omzet (terjual × harga jual) di Beranda.'),
                  HelpItem(label: 'Tanda —', text: 'Berarti tidak tercatat atau belum diketahui, bukan angka nol.'),
                ],
              )),
              const SizedBox(width: 8),
              _tour.mark('setelan', _RoundButton(icon: Icons.settings_outlined, tooltip: 'Pengaturan', onTap: () => context.push('/pengaturan'))),
            ]),
            const SizedBox(height: 20),
            if (_loading && _sum == null)
              const Padding(padding: EdgeInsets.all(60), child: Center(child: CircularProgressIndicator()))
            else if (_error != null && _sum == null)
              ErrorView(message: _error!, onRetry: _load)
            else if (_sum != null && _sum!.recordsEver == 0)
              Panel(
                child: EmptyView(
                  icon: Icons.edit_note_rounded,
                  title: 'Belum ada data penjualan',
                  text: 'Masukkan riwayat penjualan agar SajiTepat bisa memberi rekomendasi produksi.',
                  action: _tour.mark('kosong', FilledButton.icon(onPressed: () => showInputSheet(context), icon: const Icon(Icons.add), label: const Text('Tambah data'))),
                ),
              )
            else if (_sum != null)
              ..._content(_sum!),
          ]),
        ),
      ),
    );
  }

  List<Widget> _content(Summary sum) {
    final showRevenue = ref.watch(sessionProvider).store?.showRevenue == true;
    final total = _plan.fold<int>(0, (a, i) => a + (i.finalQuantity ?? i.recommended ?? 0));
    final decided = _plan.where((i) => i.decided).length;
    final pending = _plan.length - decided;
    final cold = _plan.where((i) => i.isCold).length;

    // Rekap terakhir yang punya data (biasanya kemarin).
    final today = todayStore();
    final last = sum.series.lastWhere((p) => p.date != today && p.sold != null, orElse: () => sum.series.isNotEmpty ? sum.series.last : DayPoint.empty(today));
    // 7 hari terakhir yang sudah lewat (hari ini belum direkap).
    final past = sum.series.where((p) => p.date != today).toList();
    final last7 = past.length > 7 ? past.sublist(past.length - 7) : past;

    int w7p = 0, w7w = 0;
    for (final p in last7) {
      if (p.produced != null && p.wasted != null) {
        w7p += p.produced!;
        w7w += p.wasted!;
      }
    }
    final waste7 = w7p > 0 ? w7w / w7p * 100 : null;

    return [
      _tour.mark('hero', _Hero(total: total, menus: _plan.length, decided: decided, pending: pending, cold: cold)),
      const SizedBox(height: 26),

      // ---------- Rekap terakhir ----------
      SectionHeader('Rekap ${last.date == addDays(today, -1) ? 'kemarin' : 'terakhir'} · ${weekday(last.date).substring(0, 3)}, ${dayShort(last.date)}',
          action: 'Detail', onAction: () => homeTab.value = 3),
      const SizedBox(height: 12),
      _tour.mark('rekap', Row(children: [
        Expanded(child: _MiniStat(label: 'Diproduksi', value: num0(last.produced), sub: 'porsi', color: AppColors.produced, subColor: AppColors.muted)),
        const SizedBox(width: 10),
        Expanded(
            child: _MiniStat(
                label: 'Terjual',
                value: num0(last.sold),
                sub: last.produced != null && last.sold != null && last.produced! > 0 ? pct(last.sold! / last.produced! * 100) : 'porsi',
                color: AppColors.sold)),
        const SizedBox(width: 10),
        Expanded(
            child: _MiniStat(
                label: 'Terbuang',
                value: num0(last.wasted),
                sub: last.produced != null && last.wasted != null && last.produced! > 0 ? pct(last.wasted! / last.produced! * 100) : 'porsi',
                color: AppColors.wasted)),
      ])),
      const SizedBox(height: 28),

      // ---------- Tren 7 hari ----------
      Row(children: [
        const Expanded(child: Text('7 hari terakhir', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -0.2))),
        if (waste7 != null) Text('Terbuang ${pct(waste7)}', style: const TextStyle(color: AppColors.wasted, fontWeight: FontWeight.w700, fontSize: 12.5)),
      ]),
      const SizedBox(height: 12),
      _tour.mark('tren', Panel(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
        child: Column(children: [
          SizedBox(height: 140, child: _WeekBars(points: last7, today: today)),
          const SizedBox(height: 12),
          const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _Legend('Terjual', AppColors.sold),
            SizedBox(width: 14),
            _Legend('Sisa', AppColors.unsold),
            SizedBox(width: 14),
            _Legend('Terbuang', AppColors.wasted),
          ]),
        ]),
      )),
      if (showRevenue) ...[
        const SizedBox(height: 12),
        _RevenueCard(revenueIdr: sum.totals.revenueIdr, wasteCostIdr: sum.totals.wasteCostIdr, days: _range),
      ],
      const SizedBox(height: 22),

      // ---------- Aksi cepat ----------
      _tour.mark('aksi', Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
        _QuickAction(Icons.photo_camera_outlined, 'Scan', AppColors.accent50, AppColors.accent700, () => context.push('/scan')),
        _QuickAction(Icons.fact_check_outlined, 'Rekap', AppColors.brand50, AppColors.brand, () => homeTab.value = 2),
        _QuickAction(Icons.upload_file_outlined, 'Impor', AppColors.info50, AppColors.infoInk, () => context.push('/impor')),
        _QuickAction(Icons.restaurant_menu_outlined, 'Menu', AppColors.warn50, AppColors.warn, () => context.push('/menu')),
      ])),
      const SizedBox(height: 26),

      // ---------- Menu hari ini ----------
      SectionHeader('Menu hari ini', action: 'Semua', onAction: () => homeTab.value = 1),
      const SizedBox(height: 12),
      _tour.mark('menu', Panel(
        padding: EdgeInsets.zero,
        child: Column(children: [
          for (var i = 0; i < _plan.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            _PlanRow(rec: _plan[i], index: i, photoUrl: ref.watch(sessionProvider).menuPhoto(_plan[i].menuId), onTap: () => homeTab.value = 1),
          ],
          if (_plan.isEmpty) const Padding(padding: EdgeInsets.all(20), child: Text('Belum ada menu aktif.', style: TextStyle(color: AppColors.muted))),
        ]),
      )),
    ];
  }
}

class _RevenueCard extends StatelessWidget {
  final int? revenueIdr, wasteCostIdr;
  final int days;
  const _RevenueCard({required this.revenueIdr, required this.wasteCostIdr, required this.days});
  @override
  Widget build(BuildContext context) => Panel(
        padding: const EdgeInsets.all(16),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const IconBox(Icons.payments_outlined, bg: AppColors.brand50, fg: AppColors.brand, size: 40, iconSize: 20, radius: 12),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Perkiraan omzet · $days hari terakhir', style: const TextStyle(fontSize: 12, color: AppColors.muted, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(idr(revenueIdr), style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: AppColors.ink)),
              if (revenueIdr == null)
                const Padding(
                  padding: EdgeInsets.only(top: 3),
                  child: Text('Isi harga jual di Menu untuk menghitung omzet.', style: TextStyle(fontSize: 11.5, color: AppColors.muted)),
                )
              else if (wasteCostIdr != null && wasteCostIdr! > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text('Kerugian bahan terbuang: ${idr(wasteCostIdr)}', style: const TextStyle(fontSize: 12, color: AppColors.wasted, fontWeight: FontWeight.w600)),
                ),
            ]),
          ),
        ]),
      );
}

class _QuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color bg, fg;
  final VoidCallback onTap;
  const _QuickAction(this.icon, this.label, this.bg, this.fg, this.onTap);
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Column(children: [
            Container(width: 54, height: 54, decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(18)), child: Icon(icon, color: fg, size: 24)),
            const SizedBox(height: 6),
            Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.ink2)),
          ]),
        ),
      );
}

// =====================================================================
// Komponen
// =====================================================================

class _RoundButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  const _RoundButton({required this.icon, required this.tooltip, required this.onTap});
  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: AppColors.surface, shape: BoxShape.circle, border: Border.all(color: AppColors.line)),
            child: Icon(icon, size: 21, color: AppColors.ink2),
          ),
        ),
      );
}

class _Hero extends StatelessWidget {
  final int total, menus, decided, pending, cold;
  const _Hero({required this.total, required this.menus, required this.decided, required this.pending, required this.cold});
  @override
  Widget build(BuildContext context) {
    final progress = menus == 0 ? 0.0 : decided / menus;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [AppColors.brand700, AppColors.brand]),
        boxShadow: const [BoxShadow(color: Color(0x471E7A4E), blurRadius: 20, offset: Offset(0, 8), spreadRadius: -6)],
      ),
      child: Stack(children: [
        Positioned(
          right: -50,
          top: -60,
          child: Container(width: 180, height: 180, decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.07), shape: BoxShape.circle)),
        ),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text('Hari ini', style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12.5, fontWeight: FontWeight.w700)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(99)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(cold > 0 ? Icons.edit_note_rounded : Icons.auto_awesome_rounded, size: 13, color: AppColors.brand700),
                  const SizedBox(width: 5),
                  Text(cold > 0 ? '$cold perlu rencana manual' : 'Rekomendasi siap',
                      style: const TextStyle(color: AppColors.brand700, fontSize: 11.5, fontWeight: FontWeight.w800)),
                ]),
              ),
            ]),
            const SizedBox(height: 10),
            Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              Text(num0(total), style: const TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w800, height: 1.05, letterSpacing: -1.2)),
              const SizedBox(width: 8),
              Text('porsi · $menus menu', style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontWeight: FontWeight.w700, fontSize: 14)),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: Text('$decided dari $menus menu sudah dikonfirmasi',
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12, fontWeight: FontWeight.w500)),
              ),
              Text('${(progress * 100).round()}%', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
            ]),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 8,
                backgroundColor: Colors.white.withValues(alpha: 0.2),
                valueColor: const AlwaysStoppedAnimation(AppColors.accent),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.brand700, minimumSize: const Size(48, 46)),
                onPressed: () {
                  planDate.value = todayStore();
                  homeTab.value = 1;
                },
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(pending > 0 ? 'Konfirmasi $pending menu lagi' : 'Lihat rencana'),
                  const SizedBox(width: 4),
                  const Icon(Icons.chevron_right_rounded, size: 20),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  backgroundColor: Colors.white.withValues(alpha: 0.14),
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.45)),
                  minimumSize: const Size(48, 44),
                ),
                onPressed: () {
                  planDate.value = addDays(todayStore(), 1);
                  homeTab.value = 1;
                },
                child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.event_rounded, size: 17),
                  SizedBox(width: 6),
                  Text('Lihat rencana masak besok'),
                  SizedBox(width: 4),
                  Icon(Icons.chevron_right_rounded, size: 19),
                ]),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label, value, sub;
  final Color color;
  final Color? subColor;
  const _MiniStat({required this.label, required this.value, required this.sub, required this.color, this.subColor});
  @override
  Widget build(BuildContext context) => Panel(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Dot(color),
            const SizedBox(width: 6),
            Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.ink2, fontSize: 12, fontWeight: FontWeight.w500))),
          ]),
          const SizedBox(height: 6),
          Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.6, height: 1.1)),
          const SizedBox(height: 4),
          Text(sub, style: TextStyle(color: subColor ?? color, fontSize: 12, fontWeight: FontWeight.w700)),
        ]),
      );
}

class _Legend extends StatelessWidget {
  final String label;
  final Color color;
  const _Legend(this.label, this.color);
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Dot(color),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 12, color: AppColors.ink2)),
      ]);
}

/// Batang bertumpuk 7 hari: terjual + sisa layak + terbuang, titik ungu = stok habis.
class _WeekBars extends StatelessWidget {
  final List<DayPoint> points;
  final String today;
  const _WeekBars({required this.points, required this.today});
  @override
  Widget build(BuildContext context) {
    const labelH = 22.0, dotH = 14.0;
    int maxV = 1;
    for (final p in points) {
      final tot = p.produced ?? ((p.sold ?? 0) + (p.wasted ?? 0));
      if (tot > maxV) maxV = tot;
    }
    return LayoutBuilder(builder: (context, box) {
      final plotH = box.maxHeight - labelH - dotH;
      double hOf(int v) => v <= 0 ? 0 : (v / maxV * plotH).clamp(3, plotH).toDouble();
      return Row(crossAxisAlignment: CrossAxisAlignment.end, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        for (final p in points)
          SizedBox(
            width: 30,
            child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
              SizedBox(
                height: dotH,
                child: p.stockoutMenus > 0 ? const Align(alignment: Alignment.topCenter, child: Dot(AppColors.stockout)) : null,
              ),
              if (p.sold == null)
                Container(
                  width: 26,
                  height: plotH * 0.75,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: AppColors.lineStrong)),
                  child: const RotatedBox(quarterTurns: 1, child: Text('Kosong', style: TextStyle(fontSize: 10, color: AppColors.muted))),
                )
              else
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Column(children: [
                    if ((p.wasted ?? 0) > 0) Container(width: 26, height: hOf(p.wasted!), color: AppColors.wasted),
                    if (p.remaining != null && p.remaining! > 0) Container(width: 26, height: hOf(p.remaining!), color: AppColors.unsold),
                    Container(width: 26, height: hOf(p.sold!), color: AppColors.sold),
                  ]),
                ),
              SizedBox(
                height: labelH,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Text(weekday(p.date).substring(0, 3),
                      style: TextStyle(fontSize: 11.5, color: p.date == addDays(today, -1) ? AppColors.ink : AppColors.muted, fontWeight: FontWeight.w600)),
                ),
              ),
            ]),
          ),
      ]);
    });
  }
}

class _PlanRow extends StatelessWidget {
  final Recommendation rec;
  final int index;
  final String? photoUrl;
  final VoidCallback onTap;
  const _PlanRow({required this.rec, required this.index, this.photoUrl, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final qty = rec.finalQuantity ?? rec.recommended;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(children: [
          MenuAvatar(rec.menuName, green: index.isOdd, size: 44, photoUrl: photoUrl),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(rec.menuName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              const SizedBox(height: 4),
              Wrap(spacing: 6, runSpacing: 4, children: [
                if (rec.decided)
                  Pill.green(rec.overridden ? 'Diubah' : 'Dikonfirmasi', icon: Icons.check_rounded)
                else if (rec.isCold)
                  const Pill('Isi manual', bg: AppColors.accent50, fg: AppColors.accent700)
                else
                  const Pill.amber('Perlu dicek'),
              ]),
            ]),
          ),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(qty?.toString() ?? '—', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
            const Text('porsi', style: TextStyle(color: AppColors.muted, fontSize: 11.5)),
          ]),
        ]),
      ),
    );
  }
}

/// Nama sapaan: "Bu Sari" tetap utuh, "Rina Wulandari" → "Rina".
String _callName(String full) {
  final w = full.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
  if (w.isEmpty) return '';
  const honor = {'bu', 'ibu', 'pak', 'bapak', 'mas', 'mbak', 'kak', 'bang'};
  return honor.contains(w.first.toLowerCase()) && w.length > 1 ? '${w[0]} ${w[1]}' : w.first;
}
