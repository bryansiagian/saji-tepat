import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/category_chips.dart';
import '../../widgets/coach_tour.dart';
import '../../widgets/common.dart';
import '../home/home_shell.dart' show homeTab, planDate;

/// Rencana produksi: pilih tanggal → pilih menu → setujui atau ubah rekomendasi.
/// Panduan halaman Rencana (daftar menu) dan panduan detail satu menu.
final _tour = Tour('rencana');
final _detailTour = Tour('rencana_detail');
const _steps = [
  TourStep('tanggal', 'Pilih tanggal', 'Ketuk hari lain untuk melihat rencana hari itu. Titik oranye menandai hari ini.'),
  TourStep('kalender', 'Kalender', 'Lompat ke tanggal tertentu, sampai 14 hari ke depan.'),
  TourStep('progres', 'Progres konfirmasi', 'Berapa menu yang sudah kamu setujui atau ubah untuk tanggal ini.'),
  TourStep('filter', 'Cari & saring', 'Cari menu, saring per kategori, atau langsung pilih satu menu.'),
  TourStep('total', 'Total rencana', 'Jumlah semua porsi yang direncanakan untuk tanggal ini.'),
  TourStep('daftar', 'Daftar menu', 'Rekomendasi porsi tiap menu. Ketuk satu menu untuk melihat alasannya, lalu setujui atau ubah.'),
];
const _detailSteps = [
  TourStep('rekom', 'Rekomendasi sistem', 'Jumlah porsi yang disarankan, dihitung dari penjualan di hari yang sama beberapa minggu terakhir. Batang oranye adalah rekomendasinya.'),
  TourStep('kenapa', 'Kenapa sekian porsi?', 'Ketuk untuk melihat perhitungannya secara transparan: data yang dipakai, tren, dan cadangan.'),
  TourStep('jumlah', 'Atur jumlah masak', 'Pakai tombol − dan + kalau kondisi di lapangan berbeda. Kalau diubah, pilih alasannya.'),
  TourStep('setujui', 'Setujui', 'Simpan keputusanmu. Riwayat penjualan tidak ikut berubah.'),
  TourStep('ubah', 'Sudah diputuskan', 'Menu ini sudah disetujui. Ketuk Ubah kalau mau mengganti jumlahnya.'),
];

class PlanScreen extends StatefulWidget {
  const PlanScreen({super.key});
  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends State<PlanScreen> {
  String _date = todayStore();
  List<Recommendation>? _items;
  String? _selected;
  String _cat = '';
  String _q = '';
  final _search = TextEditingController();

  /// Nilai _selected untuk tampilan "Semua menu" (daftar + total).
  static const _all = '__semua__';

  @override
  void dispose() {
    planDate.removeListener(_onExternalDate);
    _search.dispose();
    super.dispose();
  }
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    if (planDate.value != null) {
      _date = planDate.value!;
      planDate.value = null;
    }
    planDate.addListener(_onExternalDate);
    _load();
  }

  void _onExternalDate() {
    final next = planDate.value;
    if (next == null || !mounted) return;
    planDate.value = null;
    if (next != _date) {
      _setDate(next);
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await Api.I.get('/api/v1/recommendations', query: {'date': _date});
      final items = (r['items'] as List).map((e) => Recommendation.fromJson(e)).toList();
      setState(() {
        _items = items;
        if (_cat.isNotEmpty && !items.any((i) => matchesCategory(_cat, i.categoryId))) _cat = '';
        _ensureSelection();
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _tour.autoStart(context, _steps, stillValid: () => homeTab.value == 1 && _selected == _all);
      });
    } catch (e) {
      setState(() => _error = errMsg(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Recommendation> get _shown {
    final q = _q.trim().toLowerCase();
    return (_items ?? [])
        .where((i) => matchesCategory(_cat, i.categoryId) && (q.isEmpty || i.menuName.toLowerCase().contains(q)))
        .toList();
  }

  /// Default ke tampilan "Semua"; menu terpilih yang tersaring keluar → kembali ke "Semua".
  void _ensureSelection() {
    if (_selected == null || (_selected != _all && !_shown.any((i) => i.id == _selected))) _selected = _all;
  }

  void _setQuery(String v) => setState(() {
        _q = v;
        _ensureSelection();
      });

  void _setCat(String c) => setState(() {
        _cat = c;
        _ensureSelection();
      });

  void _setDate(String d) {
    setState(() {
      _date = d;
      _selected = _all;
    });
    _load();
  }

  void _onChanged(Recommendation r) {
    setState(() {
      _items = [for (final x in _items!) x.id == r.id ? r : x];
      // Lanjut otomatis ke menu berikutnya yang belum diputuskan; bila semua beres, tampilkan "Semua".
      final next = _shown.where((i) => !i.decided).toList();
      _selected = next.isNotEmpty ? next.first.id : _all;
    });
  }

  @override
  Widget build(BuildContext context) {
    final today = todayStore();
    final items = _items ?? [];
    final total = items.fold<int>(0, (a, i) => a + (i.finalQuantity ?? i.recommended ?? 0));
    final decided = items.where((i) => i.decided).length;
    final shown = _shown;
    final sel = _selected == _all ? null : shown.where((i) => i.id == _selected).firstOrNull;
    // Item dari API sudah urut per kategori, jadi urutan kemunculan = urutan kategori.
    final cats = <(String, String)>[];
    for (final i in items) {
      if (i.categoryId != null && !cats.any((c) => c.$1 == i.categoryId)) cats.add((i.categoryId!, i.categoryName ?? ''));
    }
    final catOpts = categoryOptions(cats, items, (Recommendation i) => i.categoryId);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 64), children: [
            PageHeader(
              'Rencana Produksi',
              subtitle: '${items.length} menu · total ${num0(total)} porsi',
              help: HelpTipButton(
                onTour: () => _selected == _all ? _tour.start(context, _steps) : _detailTour.start(context, _detailSteps),
                title: 'Cara Kerja Rencana Produksi',
                items: [
                  HelpItem(label: 'Estimasi statistik', text: 'Rekomendasi dihitung dari pola hari yang sama ditambah koreksi tren terbaru.'),
                  HelpItem(label: 'Hari stok habis', text: 'Dianggap batas bawah permintaan karena permintaan sebenarnya bisa lebih tinggi.'),
                  HelpItem(label: 'Hari libur & tanpa rekap', text: 'Dianggap toko tutup dan tidak menurunkan rata-rata.'),
                  HelpItem(label: 'Ubah jumlah', text: 'Ketuk menu untuk menyetujui atau mengubah jumlah masak tanpa mengubah riwayat.'),
                ],
              ),
              trailing: _tour.mark('kalender', _CalendarButton(date: _date, max: addDays(today, 14), onPicked: _setDate)),
            ),
            const SizedBox(height: 16),
            _tour.mark('tanggal', _DateStrip(date: _date, today: today, onPick: _setDate)),
            const SizedBox(height: 14),
            if (items.isNotEmpty) ...[
              _tour.mark('progres', _Progress(decided: decided, total: items.length)),
              const SizedBox(height: 14),
              // ---------- Cari + filter kategori + pilih menu (1 baris) ----------
              _tour.mark('filter', SearchFilterBar(
                controller: _search,
                query: _q,
                onQueryChanged: _setQuery,
                onClearQuery: () {
                  _search.clear();
                  _setQuery('');
                },
                hintText: 'Cari...',
                categories: catOpts,
                selectedCategory: _cat,
                onCategoryChanged: _setCat,
                trailing: _MenuPicker(
                  items: shown,
                  selected: _selected,
                  allKey: _all,
                  onPick: (id) => setState(() => _selected = id),
                ),
              )),
              const SizedBox(height: 14),
            ],
            if (_loading && _items == null)
              const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
            else if (_error != null && _items == null)
              ErrorView(message: _error!, onRetry: _load)
            else if (items.isEmpty)
              const Panel(child: EmptyView(icon: Icons.restaurant_menu, title: 'Belum ada menu aktif', text: 'Tambahkan menu di Lainnya → Menu.'))
            else if (shown.isEmpty)
              Panel(
                child: EmptyView(
                  icon: Icons.search_off_rounded,
                  title: 'Menu tidak ditemukan',
                  text: _q.isNotEmpty ? 'Tidak ada menu yang cocok dengan “$_q”.' : 'Belum ada menu di kategori ini.',
                ),
              )
            else if (_selected == _all)
              _AllMenus(items: shown, onPick: (id) => setState(() => _selected = id))
            else if (sel != null) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(() => _selected = _all),
                  icon: const Icon(Icons.arrow_back_rounded, size: 17),
                  label: Text('Semua menu (${shown.length})'),
                  style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                ),
              ),
              const SizedBox(height: 6),
              _RecDetail(key: ValueKey(sel.id + sel.targetDate + (sel.finalQuantity?.toString() ?? '')), item: sel, onChanged: _onChanged, onReload: _load),
            ],
          ]),
        ),
      ),
    );
  }
}

// =====================================================================

class _CalendarButton extends StatelessWidget {
  final String date, max;
  final ValueChanged<String> onPicked;
  const _CalendarButton({required this.date, required this.max, required this.onPicked});
  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.surface,
        shape: const CircleBorder(side: BorderSide(color: AppColors.line)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () async {
            final picked = await showDatePicker(context: context, initialDate: parseDay(date), firstDate: DateTime(2023), lastDate: parseDay(max));
            if (picked != null) onPicked(isoDay(picked));
          },
          child: const SizedBox(width: 44, height: 44, child: Icon(Icons.calendar_month_outlined, size: 21, color: AppColors.brand)),
        ),
      );
}

class _DateStrip extends StatelessWidget {
  final String date, today;
  final ValueChanged<String> onPick;
  const _DateStrip({required this.date, required this.today, required this.onPick});
  @override
  Widget build(BuildContext context) {
    final days = [for (var i = -2; i <= 2; i++) addDays(date, i)];
    final max = addDays(today, 14);
    return Row(children: [
      for (final d in days) ...[
        Expanded(
          child: Builder(builder: (context) {
            final on = d == date;
            final disabled = d.compareTo(max) > 0;
            final past = d.compareTo(today) < 0;
            return Opacity(
              opacity: disabled ? 0.4 : 1,
              child: Material(
                color: on ? AppColors.brand : AppColors.surface,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: on ? BorderSide.none : const BorderSide(color: AppColors.line)),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: disabled ? null : () => onPick(d),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(children: [
                      Text(weekday(d).substring(0, 3), style: TextStyle(fontSize: 12, color: on ? Colors.white.withValues(alpha: 0.85) : AppColors.muted)),
                      const SizedBox(height: 2),
                      Text('${parseDay(d).day}', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: on ? Colors.white : AppColors.ink)),
                      const SizedBox(height: 4),
                      Dot(d == today ? AppColors.accent : (past ? AppColors.brand100 : Colors.transparent), size: 6),
                    ]),
                  ),
                ),
              ),
            );
          }),
        ),
        if (d != days.last) const SizedBox(width: 8),
      ],
    ]);
  }
}

class _Progress extends StatelessWidget {
  final int decided, total;
  const _Progress({required this.decided, required this.total});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: AppColors.brand50, borderRadius: BorderRadius.circular(16)),
        child: Column(children: [
          Row(children: [
            Expanded(child: Text('$decided dari $total menu dikonfirmasi', style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.brand700, fontSize: 13.5))),
            Text(decided == total ? 'Selesai' : 'Sisa ${total - decided}', style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.brand, fontSize: 12.5)),
          ]),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(value: total == 0 ? 0 : decided / total, minHeight: 8, backgroundColor: AppColors.brand100, color: AppColors.brand),
          ),
        ]),
      );
}

class _MenuPicker extends StatelessWidget {
  final List<Recommendation> items;
  final String? selected;
  final String allKey;
  final ValueChanged<String> onPick;
  const _MenuPicker({required this.items, required this.selected, required this.allKey, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final isAll = selected == null || selected == allKey;
    final sel = isAll ? null : items.where((i) => i.id == selected).firstOrNull;
    final label = sel?.menuName ?? 'Menu (${items.length})';

    return FilterMenuButton<String>(
      tooltip: 'Pilih menu',
      icon: Icons.view_list_rounded,
      label: label,
      active: !isAll,
      darkActive: true,
      maxLabelWidth: 82,
      onSelected: onPick,
      items: [
        PopupMenuItem<String>(
          value: allKey,
          child: Row(children: [
            Icon(Icons.view_list_rounded, size: 16, color: isAll ? AppColors.brand : AppColors.muted),
            const SizedBox(width: 8),
            Expanded(child: Text('Semua menu (${items.length})', style: TextStyle(fontWeight: isAll ? FontWeight.w700 : FontWeight.w500, fontSize: 13.5))),
            if (isAll) const Icon(Icons.check_rounded, size: 16, color: AppColors.brand),
          ]),
        ),
        const PopupMenuDivider(height: 6),
        for (final it in items)
          PopupMenuItem<String>(
            value: it.id,
            child: Row(children: [
              Icon(
                it.decided ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                size: 16,
                color: it.decided ? AppColors.brand : AppColors.muted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  it.menuName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: it.id == selected ? FontWeight.w700 : FontWeight.w500, fontSize: 13.5),
                ),
              ),
              if (it.id == selected) ...[const SizedBox(width: 6), const Icon(Icons.check_rounded, size: 16, color: AppColors.brand)],
            ]),
          ),
      ],
    );
  }
}

/// Tampilan "Semua": total porsi menu yang tersaring + daftar menu (ketuk untuk membuka detail).
class _AllMenus extends ConsumerWidget {
  final List<Recommendation> items;
  final ValueChanged<String> onPick;
  const _AllMenus({required this.items, required this.onPick});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final total = items.fold<int>(0, (a, i) => a + (i.finalQuantity ?? i.recommended ?? 0));
    final decided = items.where((i) => i.decided).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _tour.mark('total', Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: AppColors.brand700, borderRadius: BorderRadius.circular(18)),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Total rencana', style: TextStyle(color: Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                Text(num0(total), style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -0.8)),
                const SizedBox(width: 6),
                const Text('porsi', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
              ]),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${items.length} menu', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text('$decided dikonfirmasi', style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
          ]),
        ]),
      )),
      const SizedBox(height: 12),
      _tour.mark('daftar', Panel(
        padding: EdgeInsets.zero,
        child: Column(children: [
          for (final (k, it) in items.indexed) ...[
            if (k > 0) const Divider(height: 1),
            InkWell(
              onTap: () => onPick(it.id),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                child: Row(children: [
                  MenuAvatar(it.menuName, green: it.decided, photoUrl: session.menuPhoto(it.menuId)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(it.menuName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                      const SizedBox(height: 2),
                      Text(
                        [if (it.categoryName != null) it.categoryName!, it.decided ? (it.overridden ? 'Diubah' : 'Disetujui') : 'Menunggu'].join(' · '),
                        style: TextStyle(fontSize: 12, color: it.decided ? AppColors.brand700 : AppColors.muted, fontWeight: FontWeight.w600),
                      ),
                    ]),
                  ),
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(
                      (it.finalQuantity ?? it.recommended)?.toString() ?? '—',
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.4),
                    ),
                    const Text('porsi', style: TextStyle(color: AppColors.muted, fontSize: 11)),
                  ]),
                  const SizedBox(width: 4),
                  const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
                ]),
              ),
            ),
          ],
        ]),
      )),
    ]);
  }
}

// =====================================================================

class _RecDetail extends StatefulWidget {
  final Recommendation item;
  final ValueChanged<Recommendation> onChanged;
  final VoidCallback onReload;
  const _RecDetail({super.key, required this.item, required this.onChanged, required this.onReload});
  @override
  State<_RecDetail> createState() => _RecDetailState();
}

class _RecDetailState extends State<_RecDetail> {
  static const _reasons = ['Pesanan katering', 'Cuaca hujan', 'Ada acara', 'Hari libur', 'Bahan terbatas'];
  late int? _qty = widget.item.finalQuantity ?? widget.item.recommended;
  late final TextEditingController _reason = TextEditingController(text: widget.item.overrideReason ?? '');
  bool _busy = false, _why = false;
  String? _err;

  Recommendation get it => widget.item;
  bool get _changed => _qty != it.recommended;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _detailTour.autoStart(context, _detailSteps, stillValid: () => homeTab.value == 1);
    });
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _decide(int? qty, String reason) async {
    if (qty == null) return;
    if (!it.isCold && qty != it.recommended && reason.trim().isEmpty) {
      setState(() => _err = 'Pilih atau tulis alasan mengubah rekomendasi.');
      return;
    }
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      final r = await Api.I.post('/api/v1/recommendations/${it.id}/override', {'quantity': qty, 'reason': reason.trim()});
      final rec = Recommendation.fromJson(r);
      if (mounted) showSnack(context, rec.overridden ? 'Rencana ${rec.menuName} disimpan' : 'Rekomendasi ${rec.menuName} disetujui');
      widget.onChanged(rec);
    } catch (e) {
      if (mounted) setState(() => _err = e is ApiException && e.fields.isNotEmpty ? e.fields.values.first : errMsg(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reset() async {
    setState(() => _busy = true);
    try {
      await Api.I.post('/api/v1/recommendations/${it.id}/reset');
      widget.onReload();
    } catch (e) {
      if (mounted) showSnack(context, errMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = it.rationale;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _detailTour.mark('rekom', _recCard(r)),
      const SizedBox(height: 16),
      if (!it.isCold && _why) ...[_whyCard(r), const SizedBox(height: 16)],
      if (it.decided) _detailTour.mark('ubah', _decidedCard()) else _decideCard(),
      if (it.actual != null) ...[
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.line)),
          child: Text(
            'Realisasi: diproduksi ${num0(it.actual!.produced)} · terjual ${num0(it.actual!.sold)} · terbuang ${num0(it.actual!.wasted)}${it.actual!.stockout == true ? ' · stok habis' : ''}',
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ]);
  }

  Widget _recCard(Rationale r) {
    final values = r.valuesUsed.reversed.toList();
    var maxV = it.recommended ?? 1;
    for (final v in values) {
      if (v.sold > maxV) maxV = v.sold;
    }
    return Panel(
      padding: const EdgeInsets.all(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.auto_awesome_rounded, size: 16, color: AppColors.accent),
          const SizedBox(width: 6),
          const Expanded(
            child: Text('Rekomendasi sistem', style: TextStyle(color: AppColors.accent700, fontSize: 12, fontWeight: FontWeight.w800)),
          ),
          if (it.isCold) const Pill('Data belum cukup', bg: AppColors.accent50, fg: AppColors.accent700) else Pill.green('${r.validDays} hari data', icon: Icons.check_rounded),
        ]),
        const SizedBox(height: 10),
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Text(it.isCold ? '—' : '${it.recommended}',
              style: TextStyle(fontSize: 40, fontWeight: FontWeight.w800, letterSpacing: -1.5, height: 1, color: it.isCold ? AppColors.muted : AppColors.ink)),
          const SizedBox(width: 8),
          const Text('porsi', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.ink2)),
        ]),
        if (it.isCold) ...[
          const SizedBox(height: 8),
          Text(r.summary, style: const TextStyle(color: AppColors.ink2, fontSize: 13, height: 1.4)),
        ],
        if (!it.isCold && r.min != null && r.max != null) ...[
          const SizedBox(height: 4),
          Text('Biasanya terjual ${r.min}–${r.max} porsi', style: const TextStyle(color: AppColors.muted, fontSize: 13)),
        ],
        if (!it.isCold && values.isNotEmpty) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(14)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Terjual ${values.length} ${r.weekday.isEmpty ? 'hari' : r.weekday} terakhir',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: AppColors.ink2)),
              const SizedBox(height: 12),
              SizedBox(
                height: 104,
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  for (final v in values) _histBar('${v.sold}', v.sold / maxV, dayShort(v.date), v.stockout ? AppColors.stockout : AppColors.brand),
                  _histBar('${it.recommended}', (it.recommended ?? 0) / maxV, dayShort(it.targetDate), AppColors.accent, rec: true),
                ]),
              ),
            ]),
          ),
        ],
        if (!it.isCold)
          Align(
            alignment: Alignment.centerLeft,
            child: _detailTour.mark('kenapa', TextButton.icon(
              style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
              onPressed: () => setState(() => _why = !_why),
              icon: Icon(_why ? Icons.expand_less : Icons.expand_more, size: 18),
              label: Text('Kenapa ${it.recommended} porsi?', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            )),
          ),
      ]),
    );
  }

  Widget _histBar(String label, double frac, String date, Color c, {bool rec = false}) => Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 1.5),
          child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
            SizedBox(
              height: 14,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, maxLines: 1, softWrap: false, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: rec ? AppColors.accent700 : AppColors.ink)),
              ),
            ),
            const SizedBox(height: 3),
            Container(
              height: 58 * frac.clamp(0.08, 1.0),
              decoration: BoxDecoration(
                color: rec ? AppColors.accent100 : c,
                borderRadius: BorderRadius.circular(7),
                border: rec ? Border.all(color: AppColors.accent, width: 1.5) : null,
              ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: 13,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(date, maxLines: 1, softWrap: false, style: TextStyle(fontSize: 9.5, color: rec ? AppColors.accent700 : AppColors.muted, fontWeight: rec ? FontWeight.w700 : FontWeight.w500)),
              ),
            ),
          ]),
        ),
      );

  Widget _whyCard(Rationale r) {
    final baseRounded = (r.baseEstimate ?? r.estimate ?? it.recommended ?? 0).round();
    final trendVal = !r.trendApplied || r.trendPercent == null
        ? 'Tetap'
        : '${r.trendPercent! > 0 ? 'Naik' : 'Turun'} ${r.trendPercent!.abs()}%';
    return Panel(
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Cara dapat angka ${it.recommended} porsi', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: AppColors.brand50, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.brand100)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              _calcStep('1. Pola biasa', '~$baseRounded porsi'),
              const SizedBox(width: 6),
              _calcStep('2. Tren', trendVal),
              const SizedBox(width: 6),
              _calcStep('3. Cadangan', r.bufferPortions > 0 ? '+${r.bufferPortions} porsi' : '0 porsi'),
            ]),
            const SizedBox(height: 10),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              const Text('Jadi, disarankan masak', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.brand700)),
              Text('${it.recommended} porsi', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.brand700)),
            ]),
          ]),
        ),
        const SizedBox(height: 16),
        _reasonRow(
          Icons.calendar_view_week_rounded,
          AppColors.brand50,
          AppColors.brand,
          r.baseEstimate != null
              ? 'Biasanya ${r.weekday.isEmpty ? 'di hari ini' : 'hari ${r.weekday}'} laku sekitar ${num0(r.baseEstimate!.round())} porsi'
              : r.summary,
          r.min != null && r.max != null
              ? 'Dari ${r.observationsUsed} ${r.weekday.isEmpty ? 'hari' : 'hari ${r.weekday}'} terakhir, paling sedikit laku ${r.min} dan paling banyak ${r.max} porsi.'
              : 'Dihitung dari hari yang sama agar pola ramai atau sepi tiap hari terbaca.',
        ),
        if (r.trendPercent != null) _trendRow(r),
        if (r.closedDays > 0)
          _reasonRow(
            Icons.event_busy_outlined,
            AppColors.surface2,
            AppColors.muted,
            '${r.closedDays} hari libur atau kosong tidak ikut dihitung',
            r.noInputDays > 0
                ? 'Ada ${r.noInputDays} hari belum ada rekapnya. Jika toko buka hari itu, lengkapi catatannya kapan saja.'
                : 'Hari tutup sengaja dilewati agar rata-rata hari buka tidak turun.',
          ),
        if (r.stockoutDays > 0)
          _reasonRow(
            Icons.inventory_2_outlined,
            AppColors.stockout50,
            AppColors.stockout,
            '${r.stockoutDays} hari menu habis di hari itu',
            'Menu sempat habis duluan sehingga bisa jadi masih ada pembeli yang belum kebagian. ${r.excludedStockoutDays > 0 ? '${r.excludedStockoutDays} hari tersebut dipisahkan' : 'Data hari tersebut diperhatikan'} agar saran masak tidak kekecilan.',
          ),
        _reasonRow(
          Icons.info_outline_rounded,
          AppColors.info50,
          AppColors.infoInk,
          'Cadangan aman +${r.bufferPercent}%${r.bufferPortions > 0 ? ' (+${r.bufferPortions} porsi)' : ''}',
          'Porsi ekstra untuk jaga-jaga agar pelanggan tidak kehabisan. Kamu bebas mengubah angka masak kapan saja.',
        ),
        for (final w in r.warnings) Padding(padding: const EdgeInsets.only(bottom: 10), child: AlertBox.warn(w)),
        const Divider(height: 20),
        _row('Periode catatan', '${dayShort(r.windowFrom)} – ${dayShort(r.windowTo)} (${r.validDays} hari kerja)'),
        _row('Data yang dipakai', '${r.observationsUsed} hari${r.min != null && r.max != null ? ' · ${r.min}–${r.max} porsi' : ''}'),
      ]),
    );
  }

  Widget _calcStep(String label, String val) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.line)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10.5, color: AppColors.muted, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(val, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.ink)),
          ]),
        ),
      );

  Widget _trendRow(Rationale r) {
    final p = r.trendPercent!;
    final down = p < 0;
    final title = r.trendApplied
        ? 'Penjualan ${r.trendDays.length} hari terakhir sedang ${down ? 'sepi' : 'ramai'} (${down ? 'turun' : 'naik'} ${p.abs()}%)'
        : 'Penjualan ${r.trendDays.length} hari kerja terakhir masih normal';
    final sub = r.trendApplied
        ? 'Saran masak ikut ${down ? 'dikurangi' : 'ditambah'} supaya sesuai kondisi beberapa hari ini.'
        : 'Naik-turun masih wajar (di bawah 15%), jadi patokan dasarnya tidak perlu diubah.';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _reasonRow(
        down ? Icons.trending_down_rounded : Icons.trending_up_rounded,
        r.trendApplied ? (down ? AppColors.danger50 : AppColors.brand50) : AppColors.surface2,
        r.trendApplied ? (down ? AppColors.danger : AppColors.brand) : AppColors.muted,
        title,
        sub,
      ),
      if (r.trendDays.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(left: 44, bottom: 14),
          child: Wrap(spacing: 6, runSpacing: 6, children: [
            for (final d in r.trendDays)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(8), border: Border.all(color: AppColors.line)),
                child: Text('${dayShort(d.date)}: laku ${d.sold} (biasa ${d.expected.round()})',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: d.ratio < 0.85 ? AppColors.danger : (d.ratio > 1.15 ? AppColors.brand : AppColors.ink2))),
              ),
          ]),
        ),
    ]);
  }

  Widget _reasonRow(IconData icon, Color bg, Color fg, String t1, String t2) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          IconBox(icon, bg: bg, fg: fg, size: 32, iconSize: 16, radius: 10),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t1, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
              const SizedBox(height: 2),
              Text(t2, style: const TextStyle(color: AppColors.muted, fontSize: 12, height: 1.35)),
            ]),
          ),
        ]),
      );

  Widget _decidedCard() => Panel(
        borderColor: AppColors.brand100,
        child: Row(children: [
          const IconBox(Icons.check_rounded, bg: AppColors.brand50, fg: AppColors.brand, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${it.finalQuantity} porsi ${it.overridden ? 'direncanakan' : 'disetujui'}',
                  style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.brand700, fontSize: 15)),
              Text(it.overridden ? 'Diubah dari rekomendasi ${it.recommended}${it.overrideReason != null ? ' · ${it.overrideReason}' : ''}' : 'Sesuai rekomendasi',
                  style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
            ]),
          ),
          OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size(64, 40)),
            onPressed: _busy ? null : _reset,
            child: const Text('Ubah'),
          ),
        ]),
      );

  Widget _decideCard() {
    final delta = (_qty != null && it.recommended != null) ? _qty! - it.recommended! : 0;
    return Panel(
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Jumlah yang akan dimasak', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        const SizedBox(height: 12),
        _detailTour.mark('jumlah', PortionStepper(value: _qty, big: true, onChanged: (v) => setState(() => _qty = v))),
        if (!it.isCold && delta != 0) ...[
          const SizedBox(height: 6),
          Text('${delta > 0 ? '+' : ''}$delta dari rekomendasi',
              textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: delta > 0 ? AppColors.accent700 : AppColors.infoInk)),
        ],
        if (_changed || it.isCold) ...[
          const SizedBox(height: 16),
          Text(it.isCold ? 'Catatan (opsional)' : 'Alasan perubahan', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppColors.ink2)),
          const SizedBox(height: 8),
          if (!it.isCold) ...[
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final t in _reasons)
                ChoiceChip(
                  label: Text(t),
                  selected: _reason.text == t,
                  showCheckmark: true,
                  checkmarkColor: AppColors.brand,
                  selectedColor: AppColors.brand50,
                  side: BorderSide(color: _reason.text == t ? AppColors.brand : AppColors.lineStrong),
                  shape: const StadiumBorder(),
                  labelStyle: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: _reason.text == t ? AppColors.brand : AppColors.ink2),
                  onSelected: (_) => setState(() => _reason.text = _reason.text == t ? '' : t),
                ),
            ]),
            const SizedBox(height: 10),
          ],
          TextField(
            controller: _reason,
            maxLength: 300,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: it.isCold ? 'Mis. perkiraan sendiri' : 'Atau tulis alasanmu',
              prefixIcon: const Icon(Icons.edit_outlined, size: 18),
              counterText: '',
            ),
          ),
        ],
        if (_err != null) ...[const SizedBox(height: 10), AlertBox.danger(_err!)],
        const SizedBox(height: 16),
        Row(children: [
          if (_changed && !it.isCold) ...[
            OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(100, 50)),
              onPressed: _busy ? null : () => _decide(it.recommended, ''),
              child: Text('Pakai ${it.recommended}'),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: _detailTour.mark('setujui', FilledButton(
              style: (_changed || it.isCold) ? FilledButton.styleFrom(backgroundColor: AppColors.accent) : null,
              onPressed: _busy || _qty == null ? null : () => _decide(_qty, _reason.text),
              child: _busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text(it.isCold ? 'Simpan rencana' : (_changed ? 'Simpan ${_qty ?? ''} porsi' : 'Setujui ${_qty ?? ''} porsi')),
            )),
          ),
        ]),
      ]),
    );
  }

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(k, style: const TextStyle(color: AppColors.muted, fontSize: 11.5)),
          Text(v, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
        ]),
      );
}
