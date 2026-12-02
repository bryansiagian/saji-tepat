import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/coach_tour.dart';
import '../../widgets/common.dart';

/// Tinjauan hasil AI: penjual memeriksa foto asli, memperbaiki baris, memilih yang disimpan, lalu konfirmasi.
final _tour = Tour('tinjau_scan');
const _steps = [
  TourStep('foto', 'Foto yang dibaca', 'Foto halaman buku yang dibaca AI. Ketuk untuk memperbesar dan mencocokkan dengan tabel di bawah.'),
  TourStep('ringkas', 'Ringkasan hasil', 'Berapa baris yang terbaca yakin, berapa yang perlu dicek, dan berapa yang dipilih untuk disimpan.'),
  TourStep('info', 'Belum tersimpan', 'Tidak ada data yang tersimpan otomatis. Semua masih draf sampai kamu menekan Simpan.'),
  TourStep('filter', 'Saring baris', 'Tampilkan hanya menu baru, data yang tanggalnya sudah ada, atau baris yang perlu dicek.'),
  TourStep('baris', 'Periksa tiap baris', 'Cocokkan menu, tanggal, dan angkanya dengan buku. Ketuk untuk mengubah, hilangkan centang kalau baris tidak mau disimpan.'),
  TourStep('duplikat', 'Data tanggal yang sama', 'Pilih Perbarui untuk menimpa angka lama, atau Lewati supaya laporan lama tetap.'),
  TourStep('ulang', 'Foto ulang', 'Buang hasil ini dan foto ulang kalau tulisannya banyak yang salah terbaca.'),
  TourStep('simpan', 'Simpan ke riwayat', 'Simpan baris yang dicentang ke riwayat penjualan.'),
];

class ScanReviewScreen extends ConsumerStatefulWidget {
  final LedgerScan scan;
  const ScanReviewScreen({super.key, required this.scan});
  @override
  ConsumerState<ScanReviewScreen> createState() => _ScanReviewScreenState();
}

class _ScanReviewScreenState extends ConsumerState<ScanReviewScreen> {
  late final List<DraftRow> _rows = widget.scan.rows;
  String _dup = 'replace';
  String _filter = 'all';
  bool _busy = false;
  Map<String, String> _fieldErr = {};

  int get _selected => _rows.where((r) => r.include).length;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _tour.autoStart(context, _steps);
    });
  }

  Future<void> _confirm() async {
    final chosen = _rows.where((r) => r.include).toList();
    for (final r in chosen) {
      if ((r.menuId == null && !r.createNew) || r.businessDate == null || r.sold == null) {
        return showSnack(context, 'Lengkapi menu, tanggal, dan terjual pada baris yang dipilih (atau hapus centangnya).', error: true);
      }
    }
    setState(() {
      _busy = true;
      _fieldErr = {};
    });
    try {
      final r = await Api.I.post('/api/v1/ledger-scans/${widget.scan.id}/confirm', {
        'duplicate_action': _dup,
        'rows': [
          for (final x in chosen)
            {
              'index': x.index,
              'menu_id': x.createNew ? '' : x.menuId,
              if (x.createNew) 'new_menu_name': x.newMenu!.name,
              if (x.createNew) 'category': x.newMenu!.category,
              'business_date': x.businessDate,
              'sold': x.sold,
              'produced': x.produced,
              'wasted': x.wasted,
              'stockout': x.stockout,
            },
        ],
      });
      if (!mounted) return;
      final made = (r['menus_created'] ?? 0) as num;
      if (made > 0) await ref.read(sessionProvider.notifier).loadMenus();
      if (!mounted) return;
      await showDialog(
        context: context,
        builder: (c) => AlertDialog(
          icon: const Icon(Icons.check_circle, color: AppColors.brand, size: 40),
          title: const Text('Tersimpan'),
          content: Text(
            '${r['created']} rekap baru, ${r['replaced']} diganti, ${r['skipped']} dilewati.'
            '${made > 0 ? '\n$made menu baru ditambahkan ke daftar menu.' : ''}',
          ),
          actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Selesai'))],
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (e is ApiException) setState(() => _fieldErr = e.fields);
      if (mounted) showSnack(context, errMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _discard() async {
    try {
      await Api.I.delete('/api/v1/ledger-scans/${widget.scan.id}');
      if (mounted) Navigator.pop(context, false);
    } catch (e) {
      if (mounted) showSnack(context, errMsg(e), error: true);
    }
  }

  String _imageUrl(int page) => '${Api.I.baseUrl}/api/v1/ledger-scans/${widget.scan.id}/image?page=$page';

  void _showImage([int page = 1]) {
    showDialog(
      context: context,
      builder: (c) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            InteractiveViewer(
              maxScale: 5,
              child: Center(child: Image.network(_imageUrl(page), headers: Api.I.authHeaders)),
            ),
            Positioned(
              top: 40,
              right: 16,
              child: IconButton.filled(onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close)),
            ),
            if (widget.scan.pageCount > 1)
              Positioned(
                top: 48,
                left: 16,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(99)),
                  child: Text(
                    'Halaman $page dari ${widget.scan.pageCount}',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Baris yang sedang dibuka untuk diedit (tertutup sampai diketuk).
  final Set<int> _open = {};

  @override
  Widget build(BuildContext context) {
    final menus = ref.watch(sessionProvider).menus;
    final needs = _rows.where((r) => r.needsReview).length;
    final changedDups = _rows.where((r) => r.include && r.isChangedDuplicate).length;
    final sameDups = _rows.where((r) => r.isSameAsExisting).length;
    final fallbackDups = _rows.where((r) => r.duplicate && r.include && r.existingRecord == null).length;
    final hasAnyDups = changedDups + fallbackDups > 0;
    final newCount = _rows.where((r) => r.createNew).length;
    final dupCount = _rows.where((r) => r.duplicate).length;
    final shownRows = _rows.where((r) => switch (_filter) {
          'new' => r.createNew,
          'dup' => r.duplicate,
          'review' => r.needsReview,
          _ => true,
        }).toList();
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        titleSpacing: 0,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Tinjau hasil scan', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            Text(
              'Periksa sebelum disimpan ke riwayat',
              style: TextStyle(fontSize: 12, color: AppColors.muted, fontWeight: FontWeight.w500),
            ),
          ],
        ),
        actions: [
          const Padding(padding: EdgeInsets.only(right: 4), child: Pill.amber('Draf')),
          HelpTipButton(
            small: true,
            onTour: () => _tour.start(context, _steps),
            title: 'Tinjau hasil scan',
            items: const [
              HelpItem(label: 'Belum tersimpan', text: 'Hasil scan masih draf sampai kamu menekan Simpan.'),
              HelpItem(label: 'Kosong', text: 'Angka kosong berarti tidak diketahui, bukan nol.'),
              HelpItem(label: 'Menu baru', text: 'Menu yang belum ada bisa dibuat otomatis beserta kategorinya.'),
            ],
          ),
          IconButton(tooltip: 'Buang hasil scan', onPressed: _discard, icon: const Icon(Icons.delete_outline_rounded)),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(top: BorderSide(color: AppColors.line)),
            boxShadow: [BoxShadow(color: Color(0x140F3323), blurRadius: 16, offset: Offset(0, -2))],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hasAnyDups) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${changedDups + fallbackDups} data bertanggal sama berubah:', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text(
                            _dup == 'replace'
                                ? 'Perbarui = timpa angka lama; data sama tetap dilewati.'
                                : 'Lewati = laporan lama tetap aman.',
                            style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _tour.mark('duplikat', SegmentedButton<String>(
                      showSelectedIcon: false,
                      style: const ButtonStyle(visualDensity: VisualDensity.compact),
                      segments: const [
                        ButtonSegment(value: 'replace', label: Text('Perbarui')),
                        ButtonSegment(value: 'skip', label: Text('Lewati')),
                      ],
                      selected: {_dup},
                      onSelectionChanged: (v) => setState(() => _dup = v.first),
                    )),
                  ],
                ),
                const SizedBox(height: 10),
              ] else if (sameDups > 0) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    '$sameDups data sama persis dengan riwayat (otomatis dilewati).',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                ),
              ],
              Row(
                children: [
                  Tooltip(
                    message: 'Buang & foto ulang',
                    child: _tour.mark('ulang', OutlinedButton(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(50, 50), padding: EdgeInsets.zero),
                      onPressed: _busy ? null : _discard,
                      child: const Icon(Icons.refresh_rounded),
                    )),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _tour.mark('simpan', FilledButton(
                      onPressed: _busy || _selected == 0 ? null : _confirm,
                      child: Text(
                        _busy
                            ? 'Menyimpan…'
                            : (_selected == 0 && sameDups > 0 ? 'Tidak ada perubahan baru' : 'Simpan $_selected baris ke riwayat'),
                      ),
                    )),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          // ---------- Foto ----------
          if (widget.scan.pageCount > 1 && widget.scan.hasImage) ...[
            _tour.mark('foto', SizedBox(
              height: 170,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: widget.scan.pageCount,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (_, i) {
                  final n = i + 1;
                  final count = _rows.where((r) => r.page == n).length;
                  return GestureDetector(
                    onTap: () => _showImage(n),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        width: 128,
                        color: const Color(0xFF2B2A26),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.network(
                              _imageUrl(n),
                              headers: Api.I.authHeaders,
                              fit: BoxFit.cover,
                              cacheWidth: 300,
                              errorBuilder: (_, _, _) => const Icon(Icons.menu_book_rounded, color: Colors.white24),
                            ),
                            Positioned(
                              left: 6,
                              top: 6,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(color: AppColors.brand, borderRadius: BorderRadius.circular(99)),
                                child: Text(
                                  'Hal. $n',
                                  style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800),
                                ),
                              ),
                            ),
                            Positioned(
                              left: 6,
                              bottom: 6,
                              right: 6,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(99)),
                                child: Text(
                                  count > 0 ? '$count baris' : 'Tidak terbaca',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: count > 0 ? AppColors.ink : AppColors.danger),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            )),
          ] else
            _tour.mark('foto', ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Container(
                height: 190,
                color: const Color(0xFF2B2A26),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (widget.scan.hasImage)
                      GestureDetector(
                        onTap: _showImage,
                        child: Image.network(
                          '${Api.I.baseUrl}/api/v1/ledger-scans/${widget.scan.id}/image',
                          headers: Api.I.authHeaders,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const Center(
                            child: Text('Foto tidak tersedia', style: TextStyle(color: Colors.white70)),
                          ),
                        ),
                      )
                    else
                      const Center(child: Icon(Icons.menu_book_rounded, size: 56, color: Colors.white24)),
                    Positioned(
                      left: 12,
                      bottom: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(99)),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.auto_awesome_rounded, size: 14, color: AppColors.accent),
                            const SizedBox(width: 6),
                            Text(
                              '${_rows.length} baris terbaca${needs > 0 ? ' · $needs perlu dicek' : ''}',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (widget.scan.hasImage)
                      Positioned(
                        right: 12,
                        bottom: 12,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(99)),
                          child: const Icon(Icons.zoom_in_rounded, color: Colors.white, size: 18),
                        ),
                      ),
                  ],
                ),
              ),
            )),
          const SizedBox(height: 14),
          _tour.mark('ringkas', Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Pill.green('${_rows.length - needs} yakin', icon: Icons.check_rounded),
              if (needs > 0) Pill('$needs perlu dicek', bg: AppColors.accent50, fg: AppColors.accent700, icon: Icons.warning_amber_rounded),
              Pill('$_selected dipilih', bg: AppColors.surface, fg: AppColors.ink2),
            ],
          )),
          const SizedBox(height: 12),
          for (final e in widget.scan.pageErrors) ...[AlertBox.warn(e), const SizedBox(height: 8)],
          _tour.mark('info', const AlertBox.info('Belum ada yang tersimpan. Periksa tiap baris, ketuk untuk mengubah, lalu tekan Simpan. Kosong = tidak diketahui.')),
          if (newCount > 0 || dupCount > 0 || needs > 0) ...[
            const SizedBox(height: 10),
            _tour.mark('filter', SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final opt in [
                    ('all', 'Semua (${_rows.length})'),
                    if (newCount > 0) ('new', 'Menu baru ($newCount)'),
                    if (dupCount > 0) ('dup', 'Sudah ada ($dupCount)'),
                    if (needs > 0) ('review', 'Perlu dicek ($needs)'),
                  ]) ...[
                    ChoiceChip(
                      label: Text(opt.$2),
                      selected: _filter == opt.$1,
                      onSelected: (_) => setState(() => _filter = opt.$1),
                    ),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            )),
          ],
          const SizedBox(height: 14),
          if (_rows.isEmpty)
            const Panel(
              child: EmptyView(icon: Icons.search_off, title: 'Tidak ada baris yang terbaca', text: 'Coba foto ulang dengan cahaya lebih terang.'),
            )
          else
            Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.line),
              ),
              child: Column(
                children: [
                  for (final (i, r) in shownRows.indexed) ...[
                    if (i > 0) const Divider(height: 1, color: AppColors.line),
                    i == 0 ? _tour.mark('baris', _rowCard(i, r, menus)) : _rowCard(i, r, menus),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  static const _newKey = '__menu_baru__';

  Future<void> _pickCategory(NewMenuSuggestion m) async {
    final existing = ref.read(sessionProvider).categories.map((c) => c.name).toList();
    final options = [
      ...existing,
      ...['Makanan', 'Minuman', 'Camilan', m.category].where((c) => c.isNotEmpty && !existing.any((e) => e.toLowerCase() == c.toLowerCase())),
    ];
    final unique = <String>[];
    for (final o in options) {
      if (!unique.any((u) => u.toLowerCase() == o.toLowerCase())) unique.add(o);
    }
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Kategori untuk ${m.name}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final o in unique)
                  ChoiceChip(label: Text(o), selected: o.toLowerCase() == m.category.toLowerCase(), onSelected: (_) => Navigator.pop(c, o)),
                ChoiceChip(label: const Text('Tanpa kategori'), selected: m.category.isEmpty, onSelected: (_) => Navigator.pop(c, '')),
              ],
            ),
          ],
        ),
      ),
    );
    if (picked != null) setState(() => m.category = picked);
  }

  Widget _rowCard(int pos, DraftRow r, List<Menu> menus) {
    final idx = _rows.where((x) => x.include).toList().indexOf(r);
    String? fe(String f) => idx >= 0 ? _fieldErr['rows[$idx].$f'] : null;
    final matched = r.menuId == null ? null : menus.where((m) => m.id == r.menuId).firstOrNull;
    final menuName = r.createNew ? r.newMenu!.name : matched?.name;
    final open = _open.contains(r.index);
    final review = r.needsReview;
    final hasErr = ['menu_id', 'business_date', 'sold', 'produced', 'wasted'].any((f) => fe(f) != null);

    Widget numBox(String label, int? v, {bool warn = false}) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: warn ? AppColors.surface : AppColors.surface2,
          borderRadius: BorderRadius.circular(10),
          border: warn ? Border.all(color: AppColors.accent, width: 1.5) : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
            Text(
              v?.toString() ?? (warn ? '?' : '—'),
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: warn ? AppColors.accent700 : (v == null ? AppColors.muted : AppColors.ink)),
            ),
          ],
        ),
      ),
    );

    return Container(
      color: AppColors.surface,
      child: Opacity(
        opacity: r.include ? 1 : 0.55,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              onTap: () => setState(() => open ? _open.remove(r.index) : _open.add(r.index)),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 10, 14, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Checkbox(value: r.include, onChanged: (v) => setState(() => r.include = v ?? false)),
                        if (matched != null) ...[
                          MenuAvatar(matched.name, green: pos.isOdd, size: 32, photoUrl: matched.photoUrl),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                menuName ?? (r.menuText != null ? '“${r.menuText}”' : 'Menu belum dipilih'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: menuName == null ? AppColors.accent700 : AppColors.ink),
                              ),
                              const SizedBox(height: 2),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    r.businessDate != null ? dayShort(r.businessDate!) : 'Tanggal belum terbaca',
                                    style: TextStyle(fontSize: 12, color: r.businessDate == null ? AppColors.accent700 : AppColors.muted),
                                  ),
                                  if (widget.scan.pageCount > 1) Pill('Hal. ${r.page}', bg: AppColors.brand50, fg: AppColors.brand700),
                                  if (r.createNew)
                                    Pill.blue(
                                      r.newMenu!.category.isEmpty ? 'Menu baru' : 'Menu baru · ${r.newMenu!.category}',
                                      icon: Icons.auto_awesome_rounded,
                                    ),
                                  if (r.stockout == true) const Pill.purple('Habis'),
                                  if (r.isChangedDuplicate)
                                    const Pill.amber('Angka berubah')
                                  else if (r.isSameAsExisting)
                                    const Pill('Sama · dilewati')
                                  else if (r.duplicate)
                                    const Pill('Sudah ada'),
                                ],
                              ),
                            ],
                          ),
                        ),
                        if (hasErr)
                          const Pill.red('Periksa', icon: Icons.warning_amber_rounded)
                        else if (review)
                          const Pill('Cek', bg: AppColors.accent100, fg: AppColors.accent700, icon: Icons.warning_amber_rounded)
                        else
                          const Icon(Icons.check_rounded, color: AppColors.brand, size: 20),
                        const SizedBox(width: 4),
                        Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: AppColors.muted, size: 20),
                      ],
                    ),
                    if (!open) ...[
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.only(left: 40),
                        child: Row(
                          children: [
                            numBox('Produksi', r.produced),
                            const SizedBox(width: 8),
                            numBox('Terjual', r.sold, warn: r.sold == null),
                            const SizedBox(width: 8),
                            numBox('Terbuang', r.wasted),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (open && (r.issues.isNotEmpty || r.isChangedDuplicate || r.isSameAsExisting))
              Padding(
                padding: EdgeInsets.fromLTRB(16, 2, 16, r.include ? 12 : 16),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppColors.surface2,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: review ? AppColors.accent100 : AppColors.line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (r.isChangedDuplicate)
                        Padding(
                          padding: EdgeInsets.only(bottom: r.issues.isNotEmpty ? 4 : 0),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.only(top: 2),
                                child: Icon(Icons.sync_alt_rounded, size: 14, color: AppColors.accent700),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Sebelumnya tersimpan: Terjual ${r.existingRecord?.sold ?? '—'} (akan diperbarui bila dipilih)',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.accent700, height: 1.35),
                                ),
                              ),
                            ],
                          ),
                        )
                      else if (r.isSameAsExisting)
                        Padding(
                          padding: EdgeInsets.only(bottom: r.issues.isNotEmpty ? 4 : 0),
                          child: const Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: EdgeInsets.only(top: 2),
                                child: Icon(Icons.check_circle_outline_rounded, size: 14, color: AppColors.muted),
                              ),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Angka sama persis dengan riwayat — otomatis dilewati.',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.muted, height: 1.35),
                                ),
                              ),
                            ],
                          ),
                        ),
                      for (final (j, is_) in r.issues.indexed) ...[
                        if (j > 0) const SizedBox(height: 4),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Icon(
                                review ? Icons.info_outline_rounded : Icons.check_circle_outline_rounded,
                                size: 14,
                                color: review ? AppColors.accent700 : AppColors.muted,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                issueLabel[is_] ?? is_,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: review ? AppColors.accent700 : AppColors.ink2,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            if (open && r.include)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  children: [
                    if (r.createNew) ...[
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Kategori menu baru',
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.ink2),
                            ),
                          ),
                          ActionChip(
                            avatar: const Icon(Icons.sell_outlined, size: 15, color: AppColors.accent700),
                            label: Text(
                              r.newMenu!.category.isEmpty ? 'Pilih kategori' : r.newMenu!.category,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: AppColors.accent700),
                            ),
                            backgroundColor: AppColors.accent50,
                            side: BorderSide.none,
                            shape: const StadiumBorder(),
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _pickCategory(r.newMenu!),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 3,
                          child: DropdownButtonFormField<String>(
                            initialValue: r.createNew ? _newKey : (menus.any((m) => m.id == r.menuId) ? r.menuId : null),
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: 'Menu',
                              helperText: r.menuId == null && r.menuText != null ? 'AI membaca: "${r.menuText}"' : null,
                              errorText: fe('menu_id'),
                            ),
                            items: [
                              if (r.newMenu != null)
                                DropdownMenuItem(
                                  value: _newKey,
                                  child: Text('+ Menu baru: ${r.newMenu!.name}', overflow: TextOverflow.ellipsis),
                                ),
                              for (final m in menus.where((m) => m.active))
                                DropdownMenuItem(
                                  value: m.id,
                                  child: Text(m.name, overflow: TextOverflow.ellipsis),
                                ),
                            ],
                            onChanged: (v) => setState(() {
                              r.createNew = v == _newKey;
                              r.menuId = r.createNew ? null : v;
                            }),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: InkWell(
                            onTap: () async {
                              final init = r.businessDate != null ? parseDay(r.businessDate!) : DateTime.now();
                              final d = await showDatePicker(context: context, initialDate: init, firstDate: DateTime(2023), lastDate: DateTime.now());
                              if (d != null) setState(() => r.businessDate = isoDay(d));
                            },
                            child: InputDecorator(
                              decoration: InputDecoration(labelText: 'Tanggal', errorText: fe('business_date')),
                              child: Text(
                                r.businessDate != null ? dayShort(r.businessDate!) : 'Pilih',
                                style: TextStyle(fontWeight: FontWeight.w700, color: r.businessDate == null ? AppColors.danger : null),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: PortionStepper(
                            label: 'Produksi',
                            color: AppColors.produced,
                            value: r.produced,
                            error: fe('produced') != null,
                            onChanged: (v) => setState(() => r.produced = v),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: PortionStepper(
                            label: 'Terjual',
                            color: AppColors.sold,
                            value: r.sold,
                            error: fe('sold') != null || r.sold == null,
                            onChanged: (v) => setState(() => r.sold = v),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: PortionStepper(
                            label: 'Terbuang',
                            color: AppColors.wasted,
                            value: r.wasted,
                            error: fe('wasted') != null,
                            onChanged: (v) => setState(() => r.wasted = v),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Expanded(
                          child: Text('Stok habis?', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                        ),
                        TriStateChips(value: r.stockout, onChanged: (v) => setState(() => r.stockout = v)),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
