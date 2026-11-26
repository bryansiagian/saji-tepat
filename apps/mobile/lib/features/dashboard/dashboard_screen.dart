import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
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
    final storeName = s.store?.name ?? '';
    final initials = storeName
        .replaceFirst(RegExp(r'^(warung makan|warung|kantin|katering|rumah makan)\s+', caseSensitive: false), '')
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 28), children: [
            // ---------- Header ----------
            Row(children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: AppColors.accent100, shape: BoxShape.circle),
                child: Text(initials.isEmpty ? '?' : initials, style: const TextStyle(color: AppColors.accent700, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('$greet, ${_callName(s.user?.name ?? '')}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -0.2)),
                  Text(dayLong(todayStore()), style: const TextStyle(color: AppColors.muted, fontSize: 12.5, fontWeight: FontWeight.w500)),
                  if (s.store?.isSimulation == true) const Padding(padding: EdgeInsets.only(top: 4), child: SimulasiBadge()),
                ]),
              ),
              const SizedBox(width: 8),
              _RoundButton(icon: Icons.settings_outlined, tooltip: 'Pengaturan', onTap: () => context.push('/pengaturan')),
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
                  action: FilledButton.icon(onPressed: () => homeTab.value = 3, icon: const Icon(Icons.add), label: const Text('Tambah data')),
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
      _Hero(total: total, menus: _plan.length, decided: decided, pending: pending, cold: cold),
      const SizedBox(height: 26),

      // ---------- Rekap terakhir ----------
      SectionHeader('Rekap ${last.date == addDays(today, -1) ? 'kemarin' : 'terakhir'} · ${weekday(last.date).substring(0, 3)}, ${dayShort(last.date)}',
          action: 'Detail', onAction: () => homeTab.value = 3),
      const SizedBox(height: 12),
      Row(children: [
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
      ]),
      if (last.remaining != null) ...[
        const SizedBox(height: 10),
        Panel(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            const IconBox(Icons.eco_outlined, bg: AppColors.brand50, fg: AppColors.brand, size: 36, iconSize: 18, radius: 10),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${last.remaining} porsi tidak terjual, masih layak', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                const Text('Dicatat terpisah dari yang terbuang', style: TextStyle(color: AppColors.muted, fontSize: 12)),
              ]),
            ),
            Text('${last.remaining}', style: const TextStyle(color: AppColors.unsold, fontWeight: FontWeight.w800, fontSize: 18)),
          ]),
        ),
      ],
      if (last.stockoutMenus > 0) ...[
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: AppColors.accent50, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.accent100)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const IconBox(Icons.warning_amber_rounded, bg: AppColors.accent100, fg: AppColors.accent700, size: 36, iconSize: 18, radius: 10),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${last.stockoutMenus} menu habis sebelum tutup', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                const SizedBox(height: 3),
                const Text('Permintaan sebenarnya mungkin lebih tinggi dari yang tercatat. Cek rekomendasi hari ini sebelum memasak.',
                    style: TextStyle(color: AppColors.ink2, fontSize: 12, height: 1.4)),
              ]),
            ),
          ]),
        ),
      ],
      const SizedBox(height: 16),

      // ---------- Tren 7 hari ----------
      Panel(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Tren 7 hari terakhir', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                Text(last7.isEmpty ? '' : '${dayShort(last7.first.date)} – ${dayShort(last7.last.date)} · porsi per hari',
                    style: const TextStyle(color: AppColors.muted, fontSize: 12)),
              ]),
            ),
            if (waste7 != null) Pill.red('Terbuang ${pct(waste7)}', icon: Icons.delete_outline_rounded),
          ]),
          const SizedBox(height: 16),
          SizedBox(height: 150, child: _WeekBars(points: last7, today: today)),
          const SizedBox(height: 14),
          const Wrap(spacing: 14, runSpacing: 6, children: [
            _Legend('Terjual', AppColors.sold),
            _Legend('Sisa layak', AppColors.unsold),
            _Legend('Terbuang', AppColors.wasted),
            _Legend('Habis', AppColors.stockout),
          ]),
        ]),
      ),
      const SizedBox(height: 26),

      // ---------- Aksi cepat ----------
      const SectionHeader('Aksi cepat'),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: _Action(Icons.photo_camera_outlined, 'Scan buku catatan', 'Foto → data otomatis', AppColors.accent50, AppColors.accent700, () => context.push('/scan'))),
        const SizedBox(width: 10),
        Expanded(
            child: _Action(Icons.fact_check_outlined, 'Isi rekap harian', '${_plan.where((i) => i.actual == null).length} menu belum diisi', AppColors.brand50,
                AppColors.brand, () => homeTab.value = 2)),
      ]),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: _Action(Icons.upload_file_outlined, 'Impor CSV', 'Riwayat dari Excel', AppColors.info50, AppColors.infoInk, () => context.push('/impor'))),
        const SizedBox(width: 10),
        Expanded(child: _Action(Icons.restaurant_menu_outlined, 'Kelola menu', '${_plan.length} menu aktif', AppColors.warn50, AppColors.warn, () => context.push('/menu'))),
      ]),
      const SizedBox(height: 26),

      // ---------- Menu hari ini ----------
      SectionHeader('Menu hari ini', action: 'Semua', onAction: () => homeTab.value = 1),
      const SizedBox(height: 12),
      Panel(
        padding: EdgeInsets.zero,
        child: Column(children: [
          for (var i = 0; i < _plan.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            _PlanRow(rec: _plan[i], index: i, onTap: () => homeTab.value = 1),
          ],
          if (_plan.isEmpty) const Padding(padding: EdgeInsets.all(20), child: Text('Belum ada menu aktif.', style: TextStyle(color: AppColors.muted))),
        ]),
      ),
      const SizedBox(height: 26),

      // ---------- Ringkasan 30 hari ----------
      SectionHeader('Ringkasan $_range hari'),
      const SizedBox(height: 12),
      _Summary30(sum: sum),
    ];
  }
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
              Text('HARI INI', style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.9)),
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
                onPressed: () => homeTab.value = 1,
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(pending > 0 ? 'Konfirmasi $pending menu lagi' : 'Lihat rencana'),
                  const SizedBox(width: 4),
                  const Icon(Icons.chevron_right_rounded, size: 20),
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

class _Action extends StatelessWidget {
  final IconData icon;
  final String title, sub;
  final Color bg, fg;
  final VoidCallback onTap;
  const _Action(this.icon, this.title, this.sub, this.bg, this.fg, this.onTap);
  @override
  Widget build(BuildContext context) => Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Panel(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              IconBox(icon, bg: bg, fg: fg),
              const SizedBox(height: 12),
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
              const SizedBox(height: 2),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            ]),
          ),
        ),
      );
}

class _PlanRow extends StatelessWidget {
  final Recommendation rec;
  final int index;
  final VoidCallback onTap;
  const _PlanRow({required this.rec, required this.index, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final words = rec.menuName.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final ini = words.length >= 2 ? '${words[words.length - 2][0]}${words.last[0]}'.toUpperCase() : rec.menuName.substring(0, 1).toUpperCase();
    final odd = index.isOdd;
    final qty = rec.finalQuantity ?? rec.recommended;
    // Habis pada hari sejenis terakhir → tanda permintaan bisa lebih tinggi.
    final stockout = rec.rationale.valuesUsed.isNotEmpty && rec.rationale.valuesUsed.first.stockout;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: odd ? AppColors.brand50 : AppColors.accent50, borderRadius: BorderRadius.circular(12)),
            child: Text(ini, style: TextStyle(color: odd ? AppColors.brand : AppColors.accent700, fontWeight: FontWeight.w800, fontSize: 13)),
          ),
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
                if (stockout) const Pill.purple('Habis minggu lalu'),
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

class _Summary30 extends StatelessWidget {
  final Summary sum;
  const _Summary30({required this.sum});
  @override
  Widget build(BuildContext context) {
    final t = sum.totals;
    Widget kpi(String label, String value, String sub, Color c) => Expanded(
          child: Panel(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Dot(c),
                const SizedBox(width: 6),
                Text(label, style: const TextStyle(color: AppColors.ink2, fontSize: 12)),
              ]),
              const SizedBox(height: 6),
              Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 11.5, fontWeight: FontWeight.w600)),
            ]),
          ),
        );
    final menus = [...sum.perMenu]..sort((a, b) => (b.t.wasteRate ?? 0).compareTo(a.t.wasteRate ?? 0));
    return Column(children: [
      Row(children: [
        kpi('Diproduksi', num0(t.produced), 'porsi', AppColors.produced),
        const SizedBox(width: 10),
        kpi('Terjual', num0(t.sold), '${pct(t.sellThrough)} terserap', AppColors.sold),
      ]),
      const SizedBox(height: 10),
      Row(children: [
        kpi('Terbuang', num0(t.wasted), '${pct(t.wasteRate)}${t.wasteCostIdr != null ? ' · ±${idr(t.wasteCostIdr)}' : ''}', AppColors.wasted),
        const SizedBox(width: 10),
        kpi('Stok habis', '${t.stockoutDays}×', 'menu × hari', AppColors.stockout),
      ]),
      const SizedBox(height: 12),
      Panel(
        padding: EdgeInsets.zero,
        child: Column(children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(children: [
              Expanded(child: Text('Per menu', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
              Text('Urut: terbuang tertinggi', style: TextStyle(color: AppColors.muted, fontSize: 12)),
            ]),
          ),
          Container(
            color: AppColors.surface2,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: const Row(children: [
              Expanded(child: Text('MENU', style: _th)),
              SizedBox(width: 60, child: Text('TERJUAL', textAlign: TextAlign.right, style: _th)),
              SizedBox(width: 56, child: Text('BUANG', textAlign: TextAlign.right, style: _th)),
              SizedBox(width: 44, child: Text('HABIS', textAlign: TextAlign.right, style: _th)),
            ]),
          ),
          for (var i = 0; i < menus.length; i++)
            Container(
              decoration: BoxDecoration(
                color: i == 0 && (menus[i].t.wasteRate ?? 0) >= 5 ? AppColors.danger50 : null,
                border: const Border(top: BorderSide(color: AppColors.line2)),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(menus[i].menuName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                    Text('Diproduksi ${num0(menus[i].t.producedKnown > 0 ? menus[i].t.produced : null)}', style: const TextStyle(color: AppColors.muted, fontSize: 11.5)),
                  ]),
                ),
                SizedBox(width: 60, child: Text(num0(menus[i].t.sold), textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
                SizedBox(
                  width: 56,
                  child: Text(pct(menus[i].t.wasteRate),
                      textAlign: TextAlign.right,
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: (menus[i].t.wasteRate ?? 0) >= 5 ? AppColors.danger : AppColors.ink)),
                ),
                SizedBox(
                  width: 44,
                  child: Text('${menus[i].t.stockoutDays}×',
                      textAlign: TextAlign.right,
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: menus[i].t.stockoutDays >= 3 ? AppColors.stockout : AppColors.ink2)),
                ),
              ]),
            ),
        ]),
      ),
    ]);
  }
}

/// Nama sapaan: "Bu Sari" tetap utuh, "Rina Wulandari" → "Rina".
String _callName(String full) {
  final w = full.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
  if (w.isEmpty) return '';
  const honor = {'bu', 'ibu', 'pak', 'bapak', 'mas', 'mbak', 'kak', 'bang'};
  return honor.contains(w.first.toLowerCase()) && w.length > 1 ? '${w[0]} ${w[1]}' : w.first;
}

const _th = TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: AppColors.muted);
