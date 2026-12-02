import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import 'history_search.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/coach_tour.dart';
import '../../widgets/common.dart';
import '../home/home_shell.dart' show homeTab;
import 'day_detail_screen.dart';
import 'record_sheet.dart';

const _bulan = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];

final _tour = Tour('riwayat');
const _steps = [
  TourStep('tambah', 'Tambah rekap', 'Catat penjualan untuk tanggal mana pun secara manual.'),
  TourStep('cari', 'Cari', 'Cari nama menu, tanggal, atau kata kunci seperti "habis" untuk menemukan rekap lama.'),
  TourStep('periode', 'Ringkasan periode', 'Total terjual, sisa yang masih layak, dan terbuang selama periode yang tampil.'),
  TourStep('hari', 'Kartu per hari', 'Ringkasan satu hari. Batangnya: hijau terjual, kuning sisa, merah terbuang. Ketuk untuk melihat dan mengubah detail per menu.'),
  TourStep('libur', 'Hari tanpa rekap', 'Dianggap libur dan tidak menurunkan rata-rata. Ketuk Isi kalau ternyata ada penjualan.'),
  TourStep('muat', 'Muat lebih banyak', 'Tampilkan riwayat 30 hari sebelumnya.'),
];

/// Riwayat: satu kartu ringkasan per hari. Ketuk kartu untuk melihat detail per menu.
class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});
  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  int _days = 30;
  String _q = '';
  final _search = TextEditingController();
  List<DailyRecord>? _records;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final today = todayStore();
    try {
      final r = await Api.I.get('/api/v1/daily-records', query: {'from': addDays(today, -(_days - 1)), 'to': today});
      setState(() => _records = (r['records'] as List).map((e) => DailyRecord.fromJson(e)).toList());
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _tour.autoStart(context, _steps, stillValid: () => homeTab.value == 3);
      });
    } catch (e) {
      setState(() => _error = errMsg(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _add({String? date}) async {
    final menus = ref.read(sessionProvider).menus;
    if (menus.where((m) => m.active).isEmpty) return showSnack(context, 'Tambahkan menu terlebih dahulu.', error: true);
    if (await openRecordSheet(context, date: date, menus: menus)) _load();
  }

  Future<void> _open(String date) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => DayDetailScreen(date: date)));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final showRevenue = session.store?.showRevenue == true;
    final byId = {for (final m in session.menus) m.id: m};
    final q = _q.trim().toLowerCase();
    final query = HistoryQuery.parse(q);
    final shown = (_records ?? <DailyRecord>[]).where((r) => query.isEmpty || query.matches(r)).toList();
    final byDate = <String, List<DailyRecord>>{};
    for (final r in shown) {
      (byDate[r.businessDate] ??= []).add(r);
    }
    // Linimasa: dari rekap paling awal sampai hari ini. Tanggal tanpa rekap = libur (tidak ditampilkan saat mencari).
    final days = <String>[];
    if (byDate.isNotEmpty) {
      if (q.isEmpty) {
        final earliest = byDate.keys.reduce((a, b) => a.compareTo(b) < 0 ? a : b);
        for (var d = todayStore(); d.compareTo(earliest) >= 0; d = addDays(d, -1)) {
          days.add(d);
        }
      } else {
        days.addAll(byDate.keys.toList()..sort((a, b) => b.compareTo(a)));
      }
    }
    final period = DaySummary('', shown);

    final children = <Widget>[];
    String? month;
    var dayMarked = false, liburMarked = false;
    for (final d in days) {
      final m = d.substring(0, 7);
      if (m != month) {
        month = m;
        children.add(Padding(
          padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
          child: Text('${_bulan[int.parse(d.substring(5, 7)) - 1]} ${d.substring(0, 4)}',
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.muted)),
        ));
      }
      final recs = byDate[d];
      Widget card;
      if (recs == null) {
        card = _liburCard(d, mark: !liburMarked);
        liburMarked = true;
      } else {
        card = _dayCard(DaySummary(d, recs));
        if (!dayMarked) card = _tour.mark('hari', card);
        dayMarked = true;
      }
      children.add(Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: card,
      ));
    }

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 64), children: [
            PageHeader(
              'Riwayat',
              subtitle: 'Rekap penjualan per hari',
              help: HelpTipButton(
                onTour: () => _tour.start(context, _steps),
                title: 'Panduan Riwayat Penjualan',
                items: [
                  HelpItem(label: 'Pengelompokan tanggal', text: 'Semua catatan dikelompokkan per hari dari terbaru ke terlama.'),
                  HelpItem(label: 'Tanda —', text: 'Angka kosong berarti tidak diketahui, bukan nol.'),
                  HelpItem(label: 'Tanggal tanpa rekap', text: 'Dianggap libur dan tidak menurunkan rata-rata rekomendasi.'),
                ],
              ),
              trailing: _tour.mark('tambah', FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 42), padding: const EdgeInsets.symmetric(horizontal: 14)),
                onPressed: () => _add(),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Tambah'),
              )),
            ),
            const SizedBox(height: 16),
            _tour.mark('cari', TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Cari',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _q.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Hapus pencarian',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => setState(() {
                          _search.clear();
                          _q = '';
                        }),
                      ),
              ),
              onChanged: (v) => setState(() => _q = v),
            )),
            const SizedBox(height: 12),
            _tour.mark('periode', _periodCard(period, q, byId, showRevenue)),
            if (_loading && _records == null)
              const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
            else if (_error != null && _records == null)
              ErrorView(message: _error!, onRetry: _load)
            else if (days.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Panel(
                  child: q.isNotEmpty
                      ? EmptyView(
                          icon: Icons.search_off_rounded,
                          title: 'Tidak ada "${_q.trim()}"',
                          text: 'Tidak ada rekap yang cocok dalam $_days hari terakhir. Coba muat lebih banyak hari atau ubah kata kunci.',
                          action: _days < 365
                              ? OutlinedButton(
                                  onPressed: () {
                                    setState(() => _days += 30);
                                    _load();
                                  },
                                  child: Text('Cari di ${_days + 30} hari'),
                                )
                              : null,
                        )
                      : EmptyView(
                          icon: Icons.history,
                          title: 'Belum ada rekap $_days hari terakhir',
                          text: 'Scan buku catatan, impor Excel/CSV, atau tambah rekap manual.',
                          action: FilledButton.icon(
                              onPressed: () => context.push('/scan').then((_) => _load()), icon: const Icon(Icons.photo_camera_outlined), label: const Text('Scan buku')),
                        ),
                ),
              )
            else ...[
              ...children,
              const SizedBox(height: 8),
              if (_days < 365)
                Center(
                  child: _tour.mark('muat', OutlinedButton(
                    onPressed: () {
                      setState(() => _days += 30);
                      _load();
                    },
                    child: Text('Muat ${_days + 30} hari'),
                  )),
                ),
            ],
          ]),
        ),
      ),
    );
  }

  /// Ringkasan periode yang sedang ditampilkan.
  Widget _periodCard(DaySummary s, String q, Map<String, Menu> byId, bool showRevenue) {
    int? revenue;
    if (showRevenue) {
      for (final r in s.open) {
        final p = byId[r.menuId]?.priceIdr;
        if (p != null && r.sold != null) revenue = (revenue ?? 0) + r.sold! * p;
      }
    }
    return Panel(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(q.isEmpty ? '$_days hari terakhir' : 'Hasil pencarian · ${s.records.length} rekap · $_days hari',
            style: const TextStyle(fontSize: 12, color: AppColors.muted, fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        Row(children: [
          _stat('Terjual', s.sold, AppColors.sold),
          _stat('Sisa', s.unsold, AppColors.unsold),
          _stat('Terbuang', s.wasted, AppColors.wasted),
        ]),
        if (showRevenue) ...[
          const Divider(height: 20),
          Row(children: [
            const Text('Perkiraan omzet', style: TextStyle(fontSize: 12.5, color: AppColors.ink2, fontWeight: FontWeight.w600)),
            const Spacer(),
            Text(idr(revenue), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.brand700)),
          ]),
        ],
      ]),
    );
  }

  Widget _stat(String label, int? v, Color c) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Dot(c, size: 7), const SizedBox(width: 5), Text(label, style: const TextStyle(fontSize: 12, color: AppColors.ink2))]),
          const SizedBox(height: 2),
          Text(num0(v ?? 0), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
        ]),
      );

  /// Lencana tanggal di kiri kartu.
  Widget _dateBadge(String d, {bool muted = false}) {
    final today = d == todayStore();
    final bg = muted ? AppColors.line2 : (today ? AppColors.accent50 : AppColors.brand50);
    final fg = muted ? AppColors.muted : (today ? AppColors.accent700 : AppColors.brand700);
    return Container(
      width: 52,
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
      child: Column(children: [
        Text(weekday(d).substring(0, 3), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg)),
        Text('${int.parse(d.substring(8, 10))}', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: fg, height: 1.15)),
      ]),
    );
  }

  Widget _dayCard(DaySummary s) {
    final p = s.produced;
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: AppColors.line)),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _open(s.date),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            _dateBadge(s.date, muted: s.closed),
            const SizedBox(width: 14),
            Expanded(
              child: s.closed
                  ? const Text('Tidak dijual', style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700))
                  : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Text('${num0(s.sold)} terjual', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: -0.2)),
                        const Spacer(),
                        if (s.stockouts > 0) Pill.purple('${s.stockouts} habis'),
                      ]),
                      const SizedBox(height: 3),
                      Text(
                        '${s.menuCount} menu · sisa ${num0(s.unsold)}${s.wasted != null ? ', ${num0(s.wasted)} dibuang' : ''}',
                        style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
                      ),
                      if (p != null && p > 0) ...[
                        const SizedBox(height: 8),
                        _mixBar(s),
                      ],
                    ]),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right_rounded, color: AppColors.lineStrong),
          ]),
        ),
      ),
    );
  }

  /// Batang komposisi produksi: terjual · sisa (tidak dibuang) · terbuang.
  Widget _mixBar(DaySummary s) {
    final p = s.produced!.toDouble();
    final sold = (s.sold ?? 0).clamp(0, p).toDouble();
    final wasted = (s.wasted ?? 0).clamp(0, p - sold).toDouble();
    final rest = (p - sold - wasted).clamp(0, p).toDouble();
    Widget seg(double v, Color c) => v <= 0 ? const SizedBox.shrink() : Expanded(flex: (v * 100).round(), child: Container(color: c));
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: SizedBox(height: 6, child: Row(children: [seg(sold, AppColors.sold), seg(rest, AppColors.unsold), seg(wasted, AppColors.wasted)])),
    );
  }

  /// Hari tanpa rekap: dianggap libur, tetap bisa diisi kapan saja.
  Widget _liburCard(String d, {bool mark = false}) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.surface2,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.line),
        ),
        child: Row(children: [
          _dateBadge(d, muted: true),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Libur', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.ink2)),
              Text(d == todayStore() ? 'Belum ada rekap hari ini' : 'Tidak ada rekap', style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
            ]),
          ),
          if (mark)
            _tour.mark('libur', TextButton.icon(onPressed: () => _add(date: d), icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Isi')))
          else
            TextButton.icon(onPressed: () => _add(date: d), icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Isi')),
        ]),
      );
}
