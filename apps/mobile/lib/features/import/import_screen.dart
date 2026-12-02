import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/coach_tour.dart';
import '../../widgets/common.dart';

final _tour = Tour('impor');
final _previewTour = Tour('impor_pratinjau');
const _tourSteps = [
  TourStep('tahap', 'Tiga langkah', 'Unggah file, periksa hasil bacaan, lalu simpan. Posisi kamu sekarang ditandai hijau.'),
  TourStep('pilih', 'Pilih file', 'Ketuk untuk memilih file Excel (.xlsx) atau CSV dari HP. Judul dan urutan kolom boleh bebas, AI yang mencocokkan.', radius: 20),
  TourStep('bantuan', 'Contoh file', 'Lihat contoh isi file dan kolom apa saja yang dibaca lewat tombol ? ini.'),
];
const _previewSteps = [
  TourStep('file', 'File yang dibaca', 'Jumlah baris, yang siap disimpan, yang bermasalah, dan yang tanggalnya sudah ada. Ketuk Ganti untuk memilih file lain.'),
  TourStep('kolom', 'Kolom dibaca AI', 'Cek sekilas: kolom di file kamu dicocokkan ke Tanggal, Menu, Terjual, dan lainnya.'),
  TourStep('menubaru', 'Menu baru', 'Menu yang belum ada akan dibuat otomatis saat disimpan. Ketuk kategorinya untuk mengubah.'),
  TourStep('asing', 'Menu belum terdaftar', 'Tambahkan sebagai menu baru, atau jadikan alias (nama lain) dari menu yang sudah ada.'),
  TourStep('saring', 'Saring pratinjau', 'Tampilkan hanya menu baru, data yang sudah ada, atau baris yang bermasalah.'),
  TourStep('pratinjau', 'Pratinjau baris', 'Isi tiap baris setelah dibaca. Baris merah tidak akan disimpan.'),
  TourStep('duplikat', 'Data tanggal yang sama', 'Perbarui untuk menimpa angka lama, atau Lewati supaya laporan lama tetap.'),
  TourStep('simpan', 'Simpan ke riwayat', 'Simpan semua baris yang siap ke riwayat penjualan.'),
];

class ImportScreen extends ConsumerStatefulWidget {
  const ImportScreen({super.key});
  @override
  ConsumerState<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends ConsumerState<ImportScreen> {
  String? _fileName;
  Uint8List? _bytes;
  Preview? _p;
  bool _busy = false;
  String _filter = 'all';
  String _dup = 'replace';
  Map<String, dynamic>? _result;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _tour.autoStart(context, _tourSteps, stillValid: () => _p == null);
    });
  }

  Future<void> _pick() async {
    final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['csv', 'txt', 'xlsx']);
    if (f == null) return;
    final ext = f.name.contains('.') ? f.name.split('.').last.toLowerCase() : '';
    if (ext == 'xls') {
      setState(() => _error = 'Format .xls lama belum didukung. Simpan ulang file ke .xlsx atau .csv.');
      return;
    }
    _fileName = f.name;
    _bytes = await f.readAsBytes();
    _result = null;
    await _preview();
  }

  Future<void> _preview() async {
    final bytes = _bytes;
    if (bytes == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final form = FormData.fromMap({'file': MultipartFile.fromBytes(bytes, filename: _fileName ?? 'riwayat.csv')});
      final r = await Api.I.upload('/api/v1/imports/csv/preview', form);
      setState(() => _p = Preview.fromJson(r));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _previewTour.autoStart(context, _previewSteps, stillValid: () => _p != null && _result == null);
      });
    } catch (e) {
      setState(() {
        _p = null;
        _error = errMsg(e);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _commit() async {
    setState(() => _busy = true);
    try {
      final r = await Api.I.post('/api/v1/imports/${_p!.importId}/commit', {
        'duplicate_action': _dup,
        'new_menus': [for (final m in _p!.newMenus) m.toJson()],
      });
      setState(() => _result = r['summary']);
      // Menu & kategori baru langsung muncul di aplikasi.
      await ref.read(sessionProvider.notifier).loadMenus();
    } catch (e) {
      if (mounted) showSnack(context, errMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Pilih kategori untuk menu baru: kategori yang ada, saran, ketik baru, atau tanpa kategori.
  Future<void> _pickCategory(NewMenuSuggestion m) async {
    final existing = ref.read(sessionProvider).categories.map((c) => c.name).toList();
    final suggested = {..._p!.newMenus.map((x) => x.category).where((c) => c.isNotEmpty), 'Makanan', 'Minuman', 'Camilan'};
    final options = [...existing, ...suggested.where((c) => !existing.any((e) => e.toLowerCase() == c.toLowerCase()))];
    final ctl = TextEditingController();
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(c).viewInsets.bottom + 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Kategori untuk ${m.name}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final o in options)
              ChoiceChip(label: Text(o), selected: o.toLowerCase() == m.category.toLowerCase(), onSelected: (_) => Navigator.pop(c, o)),
            ChoiceChip(label: const Text('Tanpa kategori'), selected: m.category.isEmpty, onSelected: (_) => Navigator.pop(c, '')),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: TextField(
                controller: ctl,
                maxLength: 40,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(hintText: 'Atau ketik kategori baru', counterText: ''),
                onSubmitted: (v) => Navigator.pop(c, v.trim()),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(onPressed: () => Navigator.pop(c, ctl.text.trim()), child: const Text('Pakai')),
          ]),
        ]),
      ),
    );
    if (picked != null) setState(() => m.category = picked);
  }

  static const _fieldLabels = {
    'business_date': 'Tanggal',
    'menu_name': 'Menu',
    'sold': 'Terjual',
    'produced': 'Diproduksi',
    'wasted': 'Terbuang',
    'stockout': 'Stok habis',
    'note': 'Catatan',
    'category': 'Kategori',
  };

  Future<void> _addMenu(String name) async {
    try {
      await Api.I.post('/api/v1/menus', {'name': name});
      await ref.read(sessionProvider.notifier).loadMenus();
      await _preview();
    } catch (e) {
      if (mounted) showSnack(context, errMsg(e), error: true);
    }
  }

  Future<void> _addAlias(String name) async {
    final menus = ref.read(sessionProvider).activeMenus;
    final id = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text('"$name" adalah alias dari…'),
        children: [for (final m in menus) SimpleDialogOption(onPressed: () => Navigator.pop(c, m.id), child: Text(m.name))],
      ),
    );
    if (id == null) return;
    try {
      await Api.I.post('/api/v1/menus/$id/aliases', {'alias': name});
      await ref.read(sessionProvider.notifier).loadMenus();
      await _preview();
    } catch (e) {
      if (mounted) showSnack(context, errMsg(e), error: true);
    }
  }

  Widget _steps(int step) {
    const labels = ['Unggah', 'Periksa', 'Simpan'];
    return Row(children: [
      for (var i = 0; i < 3; i++) ...[
        Builder(builder: (context) {
          final done = step > i + 1 || (step == 3 && i == 2);
          final on = step == i + 1 && !done;
          return Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: on ? AppColors.brand : (done ? AppColors.brand50 : AppColors.line), shape: BoxShape.circle),
              child: done
                  ? const Icon(Icons.check_rounded, size: 14, color: AppColors.brand)
                  : Text('${i + 1}', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: on ? Colors.white : AppColors.muted)),
            ),
            const SizedBox(width: 4),
            Text(labels[i], style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: on ? AppColors.ink : (done ? AppColors.brand700 : AppColors.muted))),
          ]);
        }),
        if (i < 2) Expanded(child: Container(height: 1.5, margin: const EdgeInsets.symmetric(horizontal: 3), color: step > i + 1 ? AppColors.brand100 : AppColors.line)),
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    final step = _result != null ? 3 : (p != null ? 2 : 1);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Impor Excel / CSV'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: _tour.mark('bantuan', HelpTipButton(
              onTour: () => _p != null && _result == null ? _previewTour.start(context, _previewSteps) : _tour.start(context, _tourSteps),
              title: 'Panduan Impor Excel / CSV',
              items: [
                HelpItem(label: 'Format file', text: 'Mendukung file Excel (.xlsx) dan CSV (.csv pemisah koma atau titik koma).'),
                HelpItem(label: 'Kolom wajib', text: 'Tanggal, nama menu (atau alias), dan terjual.'),
                HelpItem(label: 'Kolom opsional', text: 'Diproduksi, terbuang, stok habis, catatan, dan kategori.'),
                HelpItem(label: 'Pemetaan AI', text: 'Urutan & judul kolom bebas; AI membaca isi tabel untuk memetakan kolom serta mengelompokkan menu baru.'),
                HelpItem(label: 'Kosong ≠ 0', text: 'Sel kosong berarti tidak diketahui (bukan nol); nominal rupiah tidak dianggap porsi.'),
              ],
              extra: const _SampleFileTable(),
            )),
          ),
        ],
      ),
      bottomNavigationBar: p != null && _result == null
          ? SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                decoration: const BoxDecoration(color: AppColors.surface, border: Border(top: BorderSide(color: AppColors.line))),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Builder(builder: (_) {
                    final changedDups = p.duplicatesChanged > 0
                        ? p.duplicatesChanged
                        : p.rows.where((r) => r.errors.isEmpty && r.duplicate && r.duplicateChanged).length;
                    final sameDups = p.duplicatesSame > 0 ? p.duplicatesSame : (p.duplicates - changedDups).clamp(0, p.duplicates);
                    if (changedDups > 0) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('$changedDups data bertanggal sama berubah:', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                              const SizedBox(height: 2),
                              Text(
                                _dup == 'replace'
                                    ? 'Perbarui = timpa angka yang berubah; data sama tetap dilewati.'
                                    : 'Lewati = laporan lama tetap aman, hanya data baru masuk.',
                                style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
                              ),
                            ]),
                          ),
                          const SizedBox(width: 8),
                          _previewTour.mark('duplikat', SegmentedButton<String>(
                            showSelectedIcon: false,
                            style: const ButtonStyle(visualDensity: VisualDensity.compact),
                            segments: const [ButtonSegment(value: 'replace', label: Text('Perbarui')), ButtonSegment(value: 'skip', label: Text('Lewati'))],
                            selected: {_dup},
                            onSelectionChanged: (v) => setState(() => _dup = v.first),
                          )),
                        ]),
                      );
                    }
                    if (sameDups > 0) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          '$sameDups data sama persis dengan riwayat (otomatis dilewati).',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 12, color: AppColors.muted),
                        ),
                      );
                    }
                    return const SizedBox.shrink();
                  }),
                  SizedBox(
                    width: double.infinity,
                    child: _previewTour.mark('simpan', FilledButton(
                      onPressed: _busy || p.valid == 0 ? null : _commit,
                      child: Text(_busy ? 'Menyimpan…' : 'Simpan ${p.valid} baris ke riwayat'),
                    )),
                  ),
                ]),
              ),
            )
          : null,
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
        _tour.mark('tahap', _steps(step)),
        const SizedBox(height: 18),
        if (_result != null) ...[
          Panel(
            padding: const EdgeInsets.all(24),
            child: Column(children: [
              const IconBox(Icons.check_rounded, bg: AppColors.brand50, fg: AppColors.brand, size: 56, iconSize: 30, radius: 18),
              const SizedBox(height: 14),
              const Text('Impor tersimpan', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text('${_result!['created'] ?? 0} rekap baru · ${_result!['replaced'] ?? 0} diganti · ${_result!['skipped'] ?? 0} dilewati',
                  textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted)),
              if ((_result!['menus_created'] ?? 0) > 0) ...[
                const SizedBox(height: 4),
                Text(
                    '${_result!['menus_created']} menu baru ditambahkan'
                    '${(_result!['categories_created'] ?? 0) > 0 ? ' · ${_result!['categories_created']} kategori baru' : ''}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.brand700, fontWeight: FontWeight.w700)),
              ],
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => setState(() {
                    _p = null;
                    _bytes = null;
                    _result = null;
                  }),
                  child: const Text('Impor file lain'),
                ),
              ),
            ]),
          ),
        ] else if (p == null) ...[
          _tour.mark('pilih', Material(
            color: AppColors.brand50,
            borderRadius: BorderRadius.circular(20),
            child: InkWell(
              onTap: _busy ? null : _pick,
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 20),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: AppColors.brand100, width: 1.5)),
                child: Column(children: [
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18)),
                    child: const Icon(Icons.cloud_upload_outlined, size: 30, color: AppColors.brand),
                  ),
                  const SizedBox(height: 12),
                  Text(_busy ? 'AI sedang membaca file…' : 'Pilih file Excel (.xlsx) atau CSV', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  const SizedBox(height: 4),
                  Text(_busy ? 'Mengenali kolom & mengelompokkan menu baru' : 'Dari Excel (.xlsx / .csv) atau Google Sheets · maks. 3.000 baris',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
                  if (_busy) ...[const SizedBox(height: 12), const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))],
                ]),
              ),
            ),
          )),
          const SizedBox(height: 14),
          if (_error != null) ...[AlertBox.danger(_error!), const SizedBox(height: 12)],
        ] else ...[
          _previewTour.mark('file', Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const IconBox(Icons.description_outlined, bg: AppColors.brand50, fg: AppColors.brand, size: 38, iconSize: 20, radius: 11),
                const SizedBox(width: 10),
                Expanded(child: Text(p.filename, style: const TextStyle(fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis)),
                TextButton(onPressed: _pick, child: const Text('Ganti')),
              ]),
              const SizedBox(height: 10),
              Wrap(spacing: 6, runSpacing: 6, children: [
                Pill('${p.total} baris'),
                Pill.green('${p.valid} siap', icon: Icons.check_rounded),
                if (p.invalid > 0) Pill.red('${p.invalid} bermasalah'),
                if (p.duplicates > 0) Pill.amber('${p.duplicates} sudah ada'),
              ]),
            ]),
          )),
          if (p.missingFields.isNotEmpty) ...[
            const SizedBox(height: 10),
            AlertBox.danger('Kolom wajib tidak ditemukan: ${p.missingFields.join(', ')}. Ubah judul kolom di file (lihat template) atau gunakan versi web untuk memetakan kolom.'),
          ],
          if (p.autoMapped.isNotEmpty) ...[
            const SizedBox(height: 10),
            _previewTour.mark('kolom', Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(p.aiSource.isNotEmpty && p.aiSource != 'aturan' ? Icons.auto_awesome_rounded : Icons.view_column_outlined,
                      size: 18, color: AppColors.brand),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(p.aiSource.isNotEmpty && p.aiSource != 'aturan' ? 'Kolom dibaca AI' : 'Kolom dikenali otomatis',
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ]),
                const SizedBox(height: 4),
                const Text('Nama kolom di file berbeda-beda, jadi judul & isinya dibaca untuk menentukan tiap kolom. Cek sekilas apakah sudah benar.',
                    style: TextStyle(fontSize: 12, color: AppColors.muted)),
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final f in _fieldLabels.keys)
                    if (p.mapping[f] != null) Pill('${_fieldLabels[f]} ← ${p.mapping[f]}', bg: AppColors.brand50, fg: AppColors.brand700),
                ]),
              ]),
            )),
          ],
          if (p.newMenus.isNotEmpty) ...[
            const SizedBox(height: 10),
            _previewTour.mark('menubaru', Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: AppColors.brand50, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.brand100)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.auto_awesome_rounded, size: 18, color: AppColors.brand),
                  const SizedBox(width: 6),
                  Expanded(child: Text('${p.newMenus.length} menu baru ditambahkan otomatis', style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.brand700))),
                ]),
                const SizedBox(height: 4),
                Text(
                  p.aiSource.isNotEmpty && p.aiSource != 'aturan'
                      ? 'Kategori ditebak AI. Ketuk kategori untuk mengubah. Menu dibuat saat kamu menekan Simpan.'
                      : 'Kategori ditebak dari nama menu. Ketuk untuk mengubah. Menu dibuat saat kamu menekan Simpan.',
                  style: const TextStyle(fontSize: 12, color: AppColors.ink2),
                ),
                const SizedBox(height: 8),
                for (final m in p.newMenus)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(children: [
                      Expanded(child: Text(m.name, style: const TextStyle(fontWeight: FontWeight.w700))),
                      ActionChip(
                        avatar: Icon(m.category.isEmpty ? Icons.add_rounded : Icons.sell_outlined, size: 15, color: AppColors.accent700),
                        label: Text(m.category.isEmpty ? 'Pilih kategori' : m.category,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: AppColors.accent700)),
                        backgroundColor: AppColors.accent50,
                        side: BorderSide.none,
                        shape: const StadiumBorder(),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _pickCategory(m),
                      ),
                    ]),
                  ),
              ]),
            )),
          ],
          if (p.unknownMenus.isNotEmpty) ...[
            const SizedBox(height: 10),
            _previewTour.mark('asing', Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: AppColors.warn50, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFEFDCB4))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Row(children: [
                  Icon(Icons.warning_amber_rounded, size: 18, color: AppColors.warn),
                  SizedBox(width: 6),
                  Text('Menu belum terdaftar', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.warn)),
                ]),
                const SizedBox(height: 4),
                const Text('Tambahkan sebagai menu baru, atau jadikan alias menu yang ada.', style: TextStyle(fontSize: 12, color: AppColors.ink2)),
                const SizedBox(height: 6),
                for (final n in p.unknownMenus)
                  Row(children: [
                    Expanded(child: Text(n, style: const TextStyle(fontWeight: FontWeight.w700))),
                    TextButton(onPressed: () => _addMenu(n), child: const Text('Menu baru')),
                    TextButton(onPressed: () => _addAlias(n), child: const Text('Alias')),
                  ]),
              ]),
            )),
          ],
          const SizedBox(height: 12),
          const Text('Pratinjau', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 8),
          Builder(builder: (_) {
            final newCount = p.rows.where((r) => r.newMenu).length;
            return _previewTour.mark('saring', SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final opt in [
                  ('all', 'Semua (${p.rows.length})'),
                  if (newCount > 0) ('new', 'Menu baru ($newCount)'),
                  if (p.duplicates > 0) ('dup', 'Sudah ada (${p.duplicates})'),
                  if (p.invalid > 0) ('err', 'Bermasalah (${p.invalid})'),
                ]) ...[
                  ChoiceChip(
                    label: Text(opt.$2),
                    selected: _filter == opt.$1,
                    onSelected: (_) => setState(() => _filter = opt.$1),
                  ),
                  const SizedBox(width: 6),
                ],
              ]),
            ));
          }),
          const SizedBox(height: 10),
          _previewTour.mark('pratinjau', Panel(
            padding: EdgeInsets.zero,
            child: Column(children: [
              for (final (i, r) in p.rows
                  .where((r) => switch (_filter) {
                        'new' => r.newMenu,
                        'dup' => r.duplicate,
                        'err' => r.errors.isNotEmpty,
                        _ => true,
                      })
                  .take(300)
                  .indexed) ...[
                if (i > 0) const Divider(height: 1),
                Container(
                  color: r.errors.isNotEmpty ? AppColors.danger50 : null,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  child: Row(children: [
                    SizedBox(width: 34, child: Text('#${r.rowNumber}', style: const TextStyle(color: AppColors.muted, fontSize: 12))),
                    if (r.parsed?['menu_id'] is String && (r.parsed!['menu_id'] as String).isNotEmpty) ...[
                      MenuAvatar(r.menuName, green: i.isOdd, size: 30, photoUrl: ref.read(sessionProvider).menuPhoto(r.parsed!['menu_id'] as String)),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(
                          r.parsed != null ? '${dayShort(r.parsed!['business_date'].toString())} · ${r.menuName}' : r.raw.values.join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                        ),
                        const SizedBox(height: 2),
                        if (r.errors.isNotEmpty)
                          Text(r.errors.join(' '), style: const TextStyle(color: AppColors.danger, fontSize: 12))
                        else ...[
                          if (r.newMenu) ...[
                            Text(
                              () {
                                final cat = p.newMenus.where((m) => m.name.toLowerCase() == r.menuName.toLowerCase()).firstOrNull?.category ?? '';
                                return cat.isEmpty ? 'Kategori: Tanpa kategori' : 'Kategori: $cat';
                              }(),
                              style: const TextStyle(color: AppColors.infoInk, fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 1),
                          ] else if (r.duplicate) ...[
                            Text(
                              r.duplicateChanged
                                  ? 'Sebelumnya: Terjual ${r.existingRecord?.sold ?? '—'} → Baru: ${r.parsed?['sold'] ?? '—'}'
                                  : 'Angka sama persis · otomatis dilewati',
                              style: TextStyle(color: r.duplicateChanged ? AppColors.accent700 : AppColors.muted, fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 1),
                          ],
                          Text(
                            'Terjual ${r.parsed!['sold'] ?? '—'} · Prod ${r.parsed!['produced'] ?? '—'} · Buang ${r.parsed!['wasted'] ?? '—'}',
                            style: const TextStyle(color: AppColors.muted, fontSize: 12),
                          ),
                        ],
                      ]),
                    ),
                    const SizedBox(width: 8),
                    r.errors.isNotEmpty
                        ? const Pill.red('Error')
                        : r.duplicate
                            ? (r.duplicateChanged ? const Pill.amber('Berubah') : const Pill('Sama'))
                            : r.newMenu
                                ? const Pill.blue('Menu baru')
                                : const Pill.green('Siap'),
                  ]),
                ),
              ],
            ]),
          )),
        ],
      ]),
    );
  }
}

class _SampleFileTable extends StatelessWidget {
  const _SampleFileTable();

  Widget _cell(String t, {bool head = false}) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        child: Text(t,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11.5, fontWeight: head ? FontWeight.w800 : FontWeight.w500, color: head ? AppColors.brand700 : AppColors.ink2)),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface2,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Contoh isi file', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: AppColors.ink)),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Table(
              border: TableBorder.symmetric(inside: const BorderSide(color: AppColors.line2)),
              columnWidths: const {0: FlexColumnWidth(1.3), 1: FlexColumnWidth(1.5), 2: FlexColumnWidth(1), 3: FlexColumnWidth(1)},
              children: [
                TableRow(decoration: const BoxDecoration(color: AppColors.brand50), children: [for (final h in ['tanggal', 'menu', 'terjual', 'buang']) _cell(h, head: true)]),
                TableRow(children: [for (final c in ['24/11', 'Nasi Goreng', '52', '2']) _cell(c)]),
                TableRow(children: [for (final c in ['24/11', 'Soto Ayam', '19', '0']) _cell(c)]),
                TableRow(children: [for (final c in ['25/11', 'NG', '48', '']) _cell(c)]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
