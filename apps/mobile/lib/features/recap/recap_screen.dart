import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../core/validate.dart';
import '../../widgets/common.dart';

class RecapScreen extends ConsumerStatefulWidget {
  const RecapScreen({super.key});
  @override
  ConsumerState<RecapScreen> createState() => _RecapScreenState();
}

class _Row {
  final String menuName;
  final RecordInput input;
  final String? source;
  final int? plan;
  _Row(this.menuName, this.input, this.source, this.plan);
}

class _RecapScreenState extends ConsumerState<RecapScreen> {
  String _date = todayStore();
  List<_Row> _rows = [];
  Map<String, Map<String, String>> _err = {};
  bool _loading = true, _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _err = {};
    });
    try {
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
    final today = todayStore();
    final filled = _rows.where((r) => !r.input.isBlank).length;
    return Scaffold(
      bottomNavigationBar: _rows.isEmpty
          ? null
          : Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              decoration: const BoxDecoration(color: AppColors.surface, border: Border(top: BorderSide(color: AppColors.line))),
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text('Simpan rekap ($filled menu)'),
              ),
            ),
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 24), children: [
            const Text('Rekap Harian', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
            const SizedBox(height: 2),
            const Text('Catat total per menu saat warung tutup', style: TextStyle(color: AppColors.muted, fontSize: 13)),
            const SizedBox(height: 14),
            Row(children: [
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
            ]),
            const SizedBox(height: 12),
            if (_rows.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: AppColors.brand50, borderRadius: BorderRadius.circular(16)),
                child: Column(children: [
                  Row(children: [
                    Expanded(child: Text('$filled dari ${_rows.length} menu terisi', style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.brand700, fontSize: 13.5))),
                    Text(filled == _rows.length ? 'Lengkap' : 'Sisa ${_rows.length - filled}', style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.brand, fontSize: 12.5)),
                  ]),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(value: filled / _rows.length, minHeight: 8, backgroundColor: AppColors.brand100, color: AppColors.brand),
                  ),
                ]),
              ),
              const SizedBox(height: 16),
            ],
            if (_loading)
              const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
            else if (_error != null)
              ErrorView(message: _error!, onRetry: _load)
            else if (_rows.isEmpty)
              const Panel(child: EmptyView(icon: Icons.restaurant_menu, title: 'Belum ada menu', text: 'Tambahkan menu di Lainnya → Menu.'))
            else ...[
              for (var k = 0; k < _rows.length; k++) Padding(padding: const EdgeInsets.only(bottom: 12), child: _card(_rows[k], k)),
              const SizedBox(height: 4),
              Material(
                color: AppColors.accent50,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: AppColors.accent100)),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => context.push('/scan'),
                  child: const Padding(
                    padding: EdgeInsets.all(14),
                    child: Row(children: [
                      IconBox(Icons.photo_camera_outlined, bg: AppColors.accent100, fg: AppColors.accent700, size: 36, iconSize: 18, radius: 10),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Masih di buku catatan?', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                          Text('Foto halamannya, kami isi otomatis', style: TextStyle(color: AppColors.ink2, fontSize: 12)),
                        ]),
                      ),
                      Icon(Icons.chevron_right_rounded, color: AppColors.accent700),
                    ]),
                  ),
                ),
              ),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _status(_Row r, Map<String, String> e) {
    if (e.isNotEmpty) return const Pill.red('Periksa', icon: Icons.warning_amber_rounded);
    if (r.input.isClosed) return const Pill('Tutup');
    if (r.input.isBlank) return const Pill.amber('Belum diisi');
    if (r.source != null) return const Pill.green('Tersimpan', icon: Icons.check_rounded);
    return const Pill.blue('Terisi', icon: Icons.check_rounded);
  }

  Widget _card(_Row r, int index) {
    final i = r.input;
    final e = _err[i.menuId] ?? const {};
    final u = unsold(i.produced, i.sold);
    final rem = u != null && i.wasted != null ? u - i.wasted! : null;
    String? summary;
    if (e.isEmpty && u != null) {
      if (u == 0) {
        summary = i.stockout == true ? 'Semua terjual. Rekomendasi berikutnya akan memperhitungkan stok habis.' : 'Semua porsi terjual.';
      } else if (rem == null) {
        summary = 'Tidak terjual $u porsi. Isi “terbuang” agar sisa layak bisa dihitung.';
      } else {
        summary = 'Tidak terjual $u porsi · ${rem < 0 ? 0 : rem} masih layak, ${i.wasted} terbuang.';
      }
    }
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
            MenuAvatar(r.menuName, green: index.isOdd, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.menuName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                Text(
                  '${r.plan != null ? 'Rencana ${r.plan} porsi' : 'Belum ada rencana'}${r.source != null ? ' · ${sourceLabel[r.source] ?? r.source}' : ''}',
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
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
            ]),
            if (i.produced == null && r.plan != null && !i.isClosed)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  style: TextButton.styleFrom(padding: const EdgeInsets.only(top: 6), visualDensity: VisualDensity.compact),
                  onPressed: () => setState(() => i.produced = r.plan),
                  child: Text('Isi “diproduksi” dari rencana (${r.plan})', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                ),
              ),
            if (errText.isNotEmpty) ...[
              const SizedBox(height: 10),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.warning_amber_rounded, size: 16, color: AppColors.danger),
                const SizedBox(width: 6),
                Expanded(child: Text(errText, style: const TextStyle(color: AppColors.danger, fontSize: 12.5, fontWeight: FontWeight.w700))),
              ]),
            ],
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
              decoration: BoxDecoration(color: i.stockout == true ? AppColors.stockout50 : AppColors.surface2, borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Stok habis sebelum tutup?', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                    Text(
                      i.stockout == true ? 'Ya, habis lebih awal' : i.stockout == false ? 'Tidak, masih ada sisa' : 'Belum diketahui',
                      style: TextStyle(fontSize: 12, color: i.stockout == true ? AppColors.stockout : AppColors.muted),
                    ),
                  ]),
                ),
                TriStateChips(value: i.stockout, enabled: !i.isClosed, onChanged: (v) => setState(() => i.stockout = v)),
              ]),
            ),
            if (summary != null) ...[
              const SizedBox(height: 10),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.eco_outlined, size: 16, color: AppColors.brand),
                const SizedBox(width: 6),
                Expanded(child: Text(summary, style: const TextStyle(color: AppColors.ink2, fontSize: 12.5, height: 1.4))),
              ]),
            ],
            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(
                child: TextFormField(
                  key: ValueKey('note-${i.menuId}-$_date'),
                  initialValue: i.note,
                  maxLength: 500,
                  style: const TextStyle(fontSize: 13.5),
                  decoration: const InputDecoration(
                    hintText: 'Catatan (opsional)',
                    hintStyle: TextStyle(fontSize: 13.5, color: AppColors.muted),
                    isDense: true,
                    counterText: '',
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    prefixIcon: Icon(Icons.edit_note_rounded, size: 20),
                  ),
                  onChanged: (v) => i.note = v,
                ),
              ),
              const Text('Tutup', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.ink2)),
              Switch(value: i.isClosed, onChanged: (v) => setState(() => i.isClosed = v)),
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
