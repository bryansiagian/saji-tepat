import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/validate.dart';
import '../../widgets/category_chips.dart';
import '../../widgets/coach_tour.dart';
import '../home/home_shell.dart' show homeTab;
import '../../widgets/common.dart';

final _tour = Tour('rekap');
const _steps = [
  TourStep('tanggal', 'Tanggal rekap', 'Pilih hari yang mau direkap. Panah kiri/kanan untuk pindah sehari.'),
  TourStep('progres', 'Progres pengisian', 'Berapa menu yang sudah diisi hari ini. Menu yang dibiarkan kosong tidak disimpan.'),
  TourStep('filter', 'Cari & saring', 'Cari menu atau saring per kategori supaya cepat ketemu.'),
  TourStep('angka', 'Isi angkanya', 'Diproduksi, terjual, dan terbuang. Terbuang hanya untuk porsi yang benar-benar dibuang, sisa yang masih layak tidak dihitung terbuang. Kosongkan kalau tidak tahu (kosong ≠ 0).'),
  TourStep('pakai', 'Pakai rencana', 'Isi "diproduksi" otomatis dari rencana yang sudah disetujui.'),
  TourStep('stok', 'Stok habis?', 'Tandai kalau menu ini habis terjual. Ini membantu rekomendasi besok jadi lebih tepat.'),
  TourStep('tutup', 'Tidak dijual', 'Aktifkan kalau menu ini tidak dijual di hari itu, supaya tidak dianggap laku nol.'),
  TourStep('simpan', 'Simpan rekap', 'Simpan semua menu yang sudah diisi sekaligus.'),
];

class RecapScreen extends ConsumerStatefulWidget {
  const RecapScreen({super.key});
  @override
  ConsumerState<RecapScreen> createState() => _RecapScreenState();
}

class _Row {
  final String menuName;
  final String? categoryId;
  final RecordInput input;
  final String? source;
  final int? plan;
  _Row(this.menuName, this.categoryId, this.input, this.source, this.plan);
}

class _RecapScreenState extends ConsumerState<RecapScreen> {
  String _date = todayStore();
  String _q = '';
  String _cat = '';
  final _search = TextEditingController();
  List<_Row> _rows = [];
  Map<String, Map<String, String>> _err = {};
  bool _loading = true, _saving = false;
  String? _error;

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
      _err = {};
    });
    try {
      if (ref.read(sessionProvider).menus.isEmpty) {
        await ref.read(sessionProvider.notifier).loadMenus();
      }
      final menus = ref.read(sessionProvider).menus;
      final res = await Future.wait([
        Api.I.get('/api/v1/daily-records', query: {'from': _date, 'to': _date}),
        Api.I.get('/api/v1/recommendations', query: {'date': _date}).catchError((_) => {'items': []}),
      ]);
      final recs = {for (final r in (res[0]['records'] as List).map((e) => DailyRecord.fromJson(e))) r.menuId: r};
      final plans = {for (final i in (res[1]['items'] as List)) i['menu_id'] as String: (i['final_quantity'] ?? i['recommended']) as int?};
      setState(() {
        _rows = [
          for (final m in menus.where((m) => m.active || recs.containsKey(m.id)))
            _Row(
              m.name,
              m.categoryId,
              recs[m.id] != null ? RecordInput.from(recs[m.id]!) : RecordInput(menuId: m.id, businessDate: _date),
              recs[m.id]?.source,
              plans[m.id],
            ),
        ];
      });
    } catch (e) {
      setState(() => _error = errMsg(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
    if (mounted && _error == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _tour.autoStart(context, _steps, stillValid: () => homeTab.value == 2);
      });
    }
  }

  Future<void> _save() async {
    final filled = _rows.where((r) => !r.input.isBlank).toList();
    final today = todayStore();
    final errs = <String, Map<String, String>>{};
    for (final r in filled) {
      final e = validateRecord(r.input, today);
      if (e.isNotEmpty) errs[r.input.menuId] = e;
    }
    setState(() => _err = errs);
    if (errs.isNotEmpty) return showSnack(context, 'Periksa isian yang ditandai merah.', error: true);
    if (filled.isEmpty) return showSnack(context, 'Belum ada angka yang diisi.');
    setState(() => _saving = true);
    try {
      final r = await Api.I.put('/api/v1/daily-records', {'records': filled.map((e) => e.input.toJson()).toList()});
      if (mounted) showSnack(context, 'Rekap tersimpan: ${r['created']} baru, ${r['updated']} diperbarui.');
      await _load();
    } catch (e) {
      if (e is ApiException && e.fields.isNotEmpty) {
        final m = <String, Map<String, String>>{};
        e.fields.forEach((k, v) {
          final g = RegExp(r'records\[(\d+)\]\.(\w+)').firstMatch(k);
          if (g != null) (m[filled[int.parse(g.group(1)!)].input.menuId] ??= {})[g.group(2)!] = v;
        });
        setState(() => _err = m);
      }
      if (mounted) showSnack(context, errMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final today = todayStore();
    final filled = _rows.where((r) => !r.input.isBlank).length;
    final q = _q.trim().toLowerCase();
    final catOpts = categoryOptions([for (final c in session.categories) (c.id, c.name)], _rows, (_Row r) => r.categoryId);
    final activeCat = _cat.isEmpty || _cat == 'none' || session.categories.any((c) => c.id == _cat) ? _cat : '';
    final shown = _rows.where((r) => matchesCategory(activeCat, r.categoryId) && (q.isEmpty || r.menuName.toLowerCase().contains(q))).toList();
    return Scaffold(
      bottomNavigationBar: _rows.isEmpty
          ? null
          : Container(
              // Ruang bawah ekstra: tombol "+" taskbar menonjol ±14px ke atas, jangan sampai menutupi tombol Simpan.
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 30),
              decoration: const BoxDecoration(color: AppColors.surface, border: Border(top: BorderSide(color: AppColors.line))),
              child: _tour.mark('simpan', FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text('Simpan rekap ($filled menu)'),
              )),
            ),
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 24), children: [
            PageHeader(
              'Rekap Harian',
              help: HelpTipButton(
                onTour: () => _tour.start(context, _steps),
                title: 'Panduan Rekap Harian',
                items: [
                  HelpItem(label: 'Isi menu yang dijual saja', text: 'Menu yang dibiarkan kosong tidak dihitung dan tidak disimpan.'),
                  HelpItem(label: 'Kosong ≠ 0', text: 'Kosongkan angka yang tidak diketahui agar tidak dianggap terjual nol.'),
                  HelpItem(label: 'Terbuang', text: 'Hanya porsi yang benar-benar dibuang. Sisa yang masih layak bukan terbuang.'),
                  HelpItem(label: 'Stok habis', text: 'Aktifkan jika stok menu habis di hari itu.'),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _tour.mark('tanggal', Row(children: [
              _DateChip(
                date: _date,
                today: today,
                onPicked: (d) {
                  setState(() => _date = d);
                  _load();
                },
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Hari sebelumnya',
                onPressed: () {
                  setState(() => _date = addDays(_date, -1));
                  _load();
                },
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              IconButton(
                tooltip: 'Hari berikutnya',
                onPressed: _date.compareTo(today) >= 0
                    ? null
                    : () {
                        setState(() => _date = addDays(_date, 1));
                        _load();
                      },
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ])),
            const SizedBox(height: 12),
            if (_rows.isNotEmpty) ...[
              _tour.mark('progres', Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: AppColors.brand50, borderRadius: BorderRadius.circular(16)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text('$filled menu diisi', style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.brand700, fontSize: 13.5))),
                    Text('dari ${_rows.length} menu', style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.brand, fontSize: 12.5)),
                  ]),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(value: filled / _rows.length, minHeight: 8, backgroundColor: AppColors.brand100, color: AppColors.brand),
                  ),
                ]),
              )),
              const SizedBox(height: 12),
              _tour.mark('filter', SearchFilterBar(
                controller: _search,
                query: _q,
                onQueryChanged: (v) => setState(() => _q = v),
                onClearQuery: () {
                  _search.clear();
                  setState(() => _q = '');
                },
                hintText: 'Cari menu...',
                categories: catOpts,
                selectedCategory: activeCat,
                onCategoryChanged: (c) => setState(() => _cat = c),
              )),
              const SizedBox(height: 14),
            ],
            if (_loading)
              const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
            else if (_error != null)
              ErrorView(message: _error!, onRetry: _load)
            else if (_rows.isEmpty)
              const Panel(child: EmptyView(icon: Icons.restaurant_menu, title: 'Belum ada menu', text: 'Tambahkan menu di Lainnya → Menu.'))
            else if (shown.isEmpty)
              Panel(
                child: EmptyView(
                  icon: Icons.search_off_rounded,
                  title: 'Menu tidak ditemukan',
                  text: _q.isNotEmpty ? 'Tidak ada menu yang cocok dengan “$_q”.' : 'Belum ada menu di kategori ini.',
                ),
              )
            else ...[
              for (var k = 0; k < shown.length; k++) Padding(padding: const EdgeInsets.only(bottom: 12), child: _card(shown[k], k, session.menuPhoto(shown[k].input.menuId))),
            ],
          ]),
        ),
      ),
    );
  }

  Future<void> _editNote(RecordInput i) async {
    final c = TextEditingController(text: i.note ?? '');
    final v = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Catatan'),
        content: TextField(controller: c, autofocus: true, maxLength: 500, decoration: const InputDecoration(hintText: 'Catatan (opsional)')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('Simpan')),
        ],
      ),
    );
    if (v != null) setState(() => i.note = v.isEmpty ? null : v);
  }

  Widget _status(_Row r, Map<String, String> e) {
    if (e.isNotEmpty) return const Pill.red('Periksa', icon: Icons.warning_amber_rounded);
    if (r.input.isClosed) return const Pill('Tidak dijual');
    if (r.input.isBlank) return const Pill('Kosong');
    if (r.source != null) return const Pill.green('Tersimpan', icon: Icons.check_rounded);
    return const Pill.blue('Terisi', icon: Icons.check_rounded);
  }

  Widget _card(_Row r, int index, String? photoUrl) {
    final i = r.input;
    // Hanya kartu pertama yang ditandai untuk panduan.
    Widget m(String name, Widget w) => index == 0 ? _tour.mark(name, w) : w;
    final e = _err[i.menuId] ?? const {};
    final errText = e.values.join(' ');
    return Container(
      decoration: BoxDecoration(
        color: i.isClosed ? AppColors.surface2 : AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: e.isNotEmpty ? AppColors.danger : AppColors.line, width: e.isNotEmpty ? 1.5 : 1),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Row(children: [
            MenuAvatar(r.menuName, green: index.isOdd, size: 40, photoUrl: photoUrl),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.menuName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                Text(
                  r.plan != null ? 'Rencana ${r.plan} porsi' : 'Belum ada rencana',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              ]),
            ),
            const SizedBox(width: 8),
            _status(r, e),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            m('angka', Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                  child: PortionStepper(
                      label: 'Diproduksi', color: AppColors.produced, value: i.produced, enabled: !i.isClosed, error: e['produced'] != null, onChanged: (v) => setState(() => i.produced = v))),
              const SizedBox(width: 8),
              Expanded(
                  child: PortionStepper(
                      label: 'Terjual', color: AppColors.sold, value: i.sold, enabled: !i.isClosed, error: e['sold'] != null, onChanged: (v) => setState(() => i.sold = v))),
              const SizedBox(width: 8),
              Expanded(
                  child: PortionStepper(
                      label: 'Terbuang', color: AppColors.wasted, value: i.wasted, enabled: !i.isClosed, error: e['wasted'] != null, onChanged: (v) => setState(() => i.wasted = v))),
            ])),
            if (i.produced == null && r.plan != null && !i.isClosed)
              Align(
                alignment: Alignment.centerLeft,
                child: m('pakai', TextButton(
                  style: TextButton.styleFrom(padding: const EdgeInsets.only(top: 6), visualDensity: VisualDensity.compact),
                  onPressed: () => setState(() => i.produced = r.plan),
                  child: Text('Pakai rencana (${r.plan})', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                )),
              ),
            if (errText.isNotEmpty) ...[
              const SizedBox(height: 10),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.warning_amber_rounded, size: 16, color: AppColors.danger),
                const SizedBox(width: 6),
                Expanded(child: Text(errText, style: const TextStyle(color: AppColors.danger, fontSize: 12.5, fontWeight: FontWeight.w700))),
              ]),
            ],
            const SizedBox(height: 14),
            m('stok', Row(children: [
              const Expanded(child: Text('Stok habis di hari itu?', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: AppColors.ink2))),
              TriStateChips(value: i.stockout, enabled: !i.isClosed, onChanged: (v) => setState(() => i.stockout = v)),
            ])),
            const SizedBox(height: 6),
            Row(children: [
              TextButton.icon(
                style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact, foregroundColor: AppColors.muted),
                onPressed: () => _editNote(i),
                icon: Icon((i.note ?? '').isEmpty ? Icons.add_rounded : Icons.edit_note_rounded, size: 18),
                label: Text((i.note ?? '').isEmpty ? 'Catatan' : i.note!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
              ),
              const Spacer(),
              m('tutup', Row(mainAxisSize: MainAxisSize.min, children: [
                Text('Tidak dijual hari ini',
                    style: TextStyle(fontSize: 12.5, color: i.isClosed ? AppColors.ink : AppColors.muted, fontWeight: i.isClosed ? FontWeight.w700 : FontWeight.w500)),
                Transform.scale(scale: 0.8, child: Switch(value: i.isClosed, onChanged: (v) => setState(() => i.isClosed = v))),
              ])),
            ]),
            if (e['is_closed'] != null) Text(e['is_closed']!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
          ]),
        ),
      ]),
    );
  }
}

class _DateChip extends StatelessWidget {
  final String date, today;
  final ValueChanged<String> onPicked;
  const _DateChip({required this.date, required this.today, required this.onPicked});
  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.surface,
        shape: const StadiumBorder(side: BorderSide(color: AppColors.lineStrong)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () async {
            final picked = await showDatePicker(context: context, initialDate: parseDay(date), firstDate: DateTime(2023), lastDate: parseDay(today));
            if (picked != null) onPicked(isoDay(picked));
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.calendar_today_rounded, size: 16, color: AppColors.brand),
              const SizedBox(width: 8),
              Text('${weekday(date).substring(0, 3)}, ${dayShort(date)}${date == today ? ' · Hari ini' : ''}',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
              const SizedBox(width: 4),
              const Icon(Icons.expand_more_rounded, size: 18, color: AppColors.muted),
            ]),
          ),
        ),
      );
}
