import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/coach_tour.dart';
import '../../widgets/common.dart';
import 'record_sheet.dart';

/// Ringkasan satu hari dari kumpulan rekap per menu.
/// Penjumlahan hanya atas nilai yang diketahui (null ≠ 0).
class DaySummary {
  final String date;
  final List<DailyRecord> records;
  DaySummary(this.date, this.records);

  List<DailyRecord> get open => records.where((r) => !r.isClosed).toList();
  bool get closed => records.isNotEmpty && open.isEmpty;

  int? _sum(int? Function(DailyRecord) f) {
    final v = open.map(f).whereType<int>().toList();
    return v.isEmpty ? null : v.fold<int>(0, (a, b) => a + b);
  }

  int? get produced => _sum((r) => r.produced);
  int? get sold => _sum((r) => r.sold);
  int? get unsold => _sum((r) => r.unsold);
  int? get wasted => _sum((r) => r.wasted);
  int get stockouts => open.where((r) => r.stockout == true).length;
  int get menuCount => open.length;

  /// Persentase laku = terjual ÷ diproduksi (hanya menu yang keduanya diketahui).
  double? get sellThrough {
    var p = 0, s = 0;
    for (final r in open) {
      if (r.produced != null && r.sold != null && r.produced! > 0) {
        p += r.produced!;
        s += r.sold!;
      }
    }
    return p == 0 ? null : s / p * 100;
  }
}

final _tour = Tour('detail_hari');
const _steps = [
  TourStep('ringkasan', 'Ringkasan hari ini', 'Total produksi, terjual, sisa, dan terbuang di tanggal ini.'),
  TourStep('menu', 'Rekap per menu', 'Angka tiap menu. Ketuk kartunya untuk memperbaiki angka yang salah.'),
  TourStep('belum', 'Menu belum dicatat', 'Menu aktif yang belum punya rekap di tanggal ini. Ketuk untuk mengisinya.'),
  TourStep('kosong', 'Isi rekap', 'Tanggal ini belum punya rekap. Isi kalau ternyata ada penjualan.'),
  TourStep('tambah', 'Tambah menu', 'Tambahkan rekap menu lain untuk tanggal ini.'),
];

/// Detail satu hari: ringkasan + kartu per menu (produksi, terjual, sisa/surplus, terbuang).
class DayDetailScreen extends ConsumerStatefulWidget {
  final String date;
  const DayDetailScreen({super.key, required this.date});
  @override
  ConsumerState<DayDetailScreen> createState() => _DayDetailScreenState();
}

class _DayDetailScreenState extends ConsumerState<DayDetailScreen> {
  List<DailyRecord>? _records;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Api.I.get('/api/v1/daily-records', query: {'from': widget.date, 'to': widget.date});
      final list = (r['records'] as List).map((e) => DailyRecord.fromJson(e)).toList()
        ..sort((a, b) => a.menuName.toLowerCase().compareTo(b.menuName.toLowerCase()));
      setState(() {
        _records = list;
        _error = null;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _tour.autoStart(context, _steps);
      });
    } catch (e) {
      setState(() => _error = errMsg(e));
    }
  }

  Future<void> _edit({DailyRecord? rec, String? menuId}) async {
    final menus = ref.read(sessionProvider).menus;
    if (await openRecordSheet(context, rec: rec, date: widget.date, menuId: menuId, menus: menus)) _load();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final menus = session.menus;
    final showRevenue = session.store?.showRevenue == true;
    final byId = {for (final m in menus) m.id: m};
    final recs = _records;
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(weekday(widget.date), style: const TextStyle(fontSize: 13, color: AppColors.muted, fontWeight: FontWeight.w600)),
          Text(dayShort(widget.date), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        ]),
        actions: [
          HelpTipButton(
            small: true,
            onTour: () => _tour.start(context, _steps),
            title: 'Detail hari',
            items: const [
              HelpItem(label: 'Ubah angka', text: 'Ketuk kartu menu untuk memperbaiki rekapnya.'),
              HelpItem(label: 'Tanda —', text: 'Angka kosong berarti tidak diketahui, bukan nol.'),
            ],
          ),
          _tour.mark('tambah', IconButton(tooltip: 'Tambah menu', onPressed: () => _edit(), icon: const Icon(Icons.add_circle_outline_rounded))),
          const SizedBox(width: 4),
        ],
      ),
      body: recs == null
          ? (_error != null ? ErrorView(message: _error!, onRetry: _load) : const Center(child: CircularProgressIndicator()))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 32), children: [
                if (recs.isEmpty)
                  Panel(
                    child: EmptyView(
                      icon: Icons.event_busy_outlined,
                      title: 'Tidak ada rekap · dianggap libur',
                      text: 'Isi rekap kapan saja; hari ini otomatis dihitung sebagai hari kerja.',
                      action: _tour.mark('kosong', FilledButton.icon(onPressed: () => _edit(), icon: const Icon(Icons.add_rounded), label: const Text('Isi rekap'))),
                    ),
                  )
                else ...[
                  _tour.mark('ringkasan', _hero(DaySummary(widget.date, recs), byId, showRevenue: showRevenue)),
                  const SizedBox(height: 20),
                  Row(children: [
                    Text('Per menu', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(width: 8),
                    Text('${recs.length} dicatat', style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                  ]),
                  const SizedBox(height: 10),
                  for (final (k, r) in recs.indexed) ...[
                    k == 0 ? _tour.mark('menu', _menuCard(r, byId[r.menuId], showRevenue: showRevenue)) : _menuCard(r, byId[r.menuId], showRevenue: showRevenue),
                    const SizedBox(height: 10),
                  ],
                  _tour.mark('belum', _missingMenus(menus.where((m) => m.active && !recs.any((r) => r.menuId == m.id)).toList())),
                ],
              ]),
            ),
    );
  }

  // ---------- Ringkasan hari ----------
  Widget _hero(DaySummary s, Map<String, Menu> byId, {required bool showRevenue}) {
    if (s.closed) {
      return const Panel(
        child: Row(children: [
          IconBox(Icons.storefront_outlined, bg: AppColors.line2, fg: AppColors.muted),
          SizedBox(width: 12),
          Expanded(child: Text('Warung tutup / tidak jual pada hari ini', style: TextStyle(fontWeight: FontWeight.w700))),
        ]),
      );
    }
    int? revenue, wasteCost;
    for (final r in s.open) {
      final m = byId[r.menuId];
      if (showRevenue && m?.priceIdr != null && r.sold != null) revenue = (revenue ?? 0) + r.sold! * m!.priceIdr!;
      if (m?.costIdr != null && r.wasted != null) wasteCost = (wasteCost ?? 0) + r.wasted! * m!.costIdr!;
    }
    final st = s.sellThrough;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: AppColors.brand700, borderRadius: BorderRadius.circular(22)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Terjual', style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12.5, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Text(num0(s.sold), style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w800, letterSpacing: -1.5, height: 1)),
          const SizedBox(width: 8),
          Expanded(
            child: Text('porsi${s.produced != null ? ' dari ${num0(s.produced)} diproduksi' : ''}',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 14, fontWeight: FontWeight.w600)),
          ),
        ]),
        if (st != null) ...[
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: (st / 100).clamp(0.0, 1.0),
                  minHeight: 8,
                  backgroundColor: Colors.white.withValues(alpha: 0.15),
                  color: AppColors.accent,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text('${st.round()}% laku', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
          ]),
        ],
        const SizedBox(height: 16),
        Row(children: [
          _heroStat('Sisa', s.unsold, AppColors.unsold),
          _heroStat('Terbuang', s.wasted, const Color(0xFFF08C7D)),
          _heroStat('Stok habis', s.stockouts, const Color(0xFFC6B3E6), suffix: ' menu'),
        ]),
        if (revenue != null || wasteCost != null) ...[
          Divider(height: 28, color: Colors.white.withValues(alpha: 0.15)),
          Row(children: [
            if (revenue != null) _heroMoney('Perkiraan omzet', idr(revenue)),
            if (wasteCost != null) _heroMoney('Kerugian bahan terbuang', idr(wasteCost)),
          ]),
        ],
      ]),
    );
  }

  Widget _heroStat(String label, int? v, Color dot, {String suffix = ''}) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Dot(dot, size: 7),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 12)),
          ]),
          const SizedBox(height: 3),
          Text('${num0(v)}$suffix', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
        ]),
      );

  Widget _heroMoney(String label, String v) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 12)),
          const SizedBox(height: 3),
          Text(v, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
        ]),
      );

  // ---------- Kartu per menu ----------
  Widget _status(DailyRecord r) {
    if (r.stockout == true) return const Pill.purple('Habis terjual');
    final u = r.unsold;
    if (u == null) return const Pill('Sisa ?');
    if (u == 0) return const Pill.green('Pas', icon: Icons.check_rounded);
    return Pill.amber('Surplus $u');
  }

  Widget _menuCard(DailyRecord r, Menu? m, {required bool showRevenue}) {
    final st = (r.produced != null && r.sold != null && r.produced! > 0) ? r.sold! / r.produced! : null;
    final showMenuRev = showRevenue && m?.priceIdr != null && r.sold != null;
    final showMenuLoss = m?.costIdr != null && (r.wasted ?? 0) > 0;
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: AppColors.line)),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _edit(rec: r),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              MenuAvatar(r.menuName, green: r.menuName.length.isOdd, size: 40, photoUrl: m?.photoUrl),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(r.menuName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  if (r.source != 'manual')
                    Text(sourceLabel[r.source] ?? r.source, style: const TextStyle(color: AppColors.accent700, fontSize: 11.5, fontWeight: FontWeight.w700)),
                ]),
              ),
              if (r.isClosed) const Pill('Tidak dijual') else _status(r),
              const SizedBox(width: 2),
              const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.lineStrong),
            ]),
            if (r.isClosed)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text('Tidak dijual hari ini', style: TextStyle(color: AppColors.muted, fontSize: 13)),
              )
            else ...[
              const SizedBox(height: 14),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _cell('Produksi', r.produced, AppColors.produced),
                _cell('Terjual', r.sold, AppColors.sold, strong: true),
                _cell('Sisa', r.unsold, AppColors.unsold),
                _cell('Terbuang', r.wasted, AppColors.wasted),
              ]),
              if (st != null) ...[
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(value: st.clamp(0.0, 1.0), minHeight: 6, backgroundColor: AppColors.line2, color: AppColors.sold),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text('${(st * 100).round()}% laku', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.ink2)),
                ]),
              ],
              if (showMenuRev || showMenuLoss) ...[
                const SizedBox(height: 10),
                Wrap(spacing: 14, children: [
                  if (showMenuRev)
                    Text('Perkiraan omzet ${idr(r.sold! * m!.priceIdr!)}', style: const TextStyle(fontSize: 12, color: AppColors.ink2, fontWeight: FontWeight.w600)),
                  if (showMenuLoss)
                    Text('Rugi bahan ${idr(r.wasted! * m!.costIdr!)}', style: const TextStyle(fontSize: 12, color: AppColors.danger, fontWeight: FontWeight.w600)),
                ]),
              ],
            ],
            if ((r.note ?? '').isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(10)),
                child: Text(r.note!, style: const TextStyle(fontSize: 12.5, color: AppColors.ink2)),
              ),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _cell(String label, int? v, Color c, {bool strong = false}) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Dot(c, size: 6),
            const SizedBox(width: 4),
            Flexible(child: Text(label, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: AppColors.muted))),
          ]),
          const SizedBox(height: 2),
          Text(num0(v), style: TextStyle(fontSize: strong ? 20 : 17, fontWeight: FontWeight.w800, color: v == null ? AppColors.muted : AppColors.ink)),
        ]),
      );

  /// Menu aktif yang belum dicatat pada hari ini — ketuk untuk mengisi.
  Widget _missingMenus(List<Menu> missing) {
    if (missing.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Belum dicatat', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink2, fontSize: 13)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final m in missing)
            ActionChip(
              avatar: const Icon(Icons.add_rounded, size: 16),
              label: Text(m.name),
              onPressed: () => _edit(menuId: m.id),
            ),
        ]),
      ]),
    );
  }
}
