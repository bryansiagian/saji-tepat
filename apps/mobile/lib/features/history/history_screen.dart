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

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});
  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  int _days = 30;
  String? _menu;
  List<DailyRecord>? _records;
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
      final r = await Api.I.get('/api/v1/daily-records', query: {
        'from': addDays(today, -(_days - 1)),
        'to': today,
        if (_menu != null) 'menu_id': _menu,
      });
      setState(() => _records = (r['records'] as List).map((e) => DailyRecord.fromJson(e)).toList());
    } catch (e) {
      setState(() => _error = errMsg(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit({DailyRecord? rec}) async {
    final menus = ref.read(sessionProvider).activeMenus;
    if (rec == null && menus.isEmpty) return showSnack(context, 'Tambahkan menu terlebih dahulu.', error: true);
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _RecordSheet(rec: rec, menus: ref.read(sessionProvider).menus),
    );
    if (saved == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final menus = ref.watch(sessionProvider).menus;
    final menuIdx = {for (final (i, m) in menus.indexed) m.id: i};
    final groups = <String, List<DailyRecord>>{};
    for (final r in _records ?? <DailyRecord>[]) {
      (groups[r.businessDate] ??= []).add(r);
    }
    final open = (_records ?? []).where((r) => !r.isClosed).toList();
    final sold = open.fold<int>(0, (a, r) => a + (r.sold ?? 0));
    final wasted = open.fold<int>(0, (a, r) => a + (r.wasted ?? 0));
    final stockout = open.where((r) => r.stockout == true).length;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 28), children: [
            Row(children: [
              const Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Riwayat', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
                  SizedBox(height: 2),
                  Text('Rekap per menu per hari', style: TextStyle(color: AppColors.muted, fontSize: 13)),
                ]),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 42), padding: const EdgeInsets.symmetric(horizontal: 14)),
                onPressed: () => _edit(),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Tambah'),
              ),
            ]),
            const SizedBox(height: 14),
            // ---------- Cara menambah data ----------
            Row(children: [
              Expanded(
                child: _AddWay(Icons.photo_camera_outlined, 'Scan buku', AppColors.accent50, AppColors.accent700, () => context.push('/scan').then((_) => _load())),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _AddWay(Icons.upload_file_outlined, 'Impor CSV', AppColors.info50, AppColors.infoInk, () => context.push('/impor').then((_) => _load())),
              ),
            ]),
            const SizedBox(height: 14),
            // ---------- Ringkasan ----------
            Panel(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
              child: Row(children: [
                _sumCell('Hari tercatat', '${groups.values.where((g) => g.any((r) => !r.isClosed)).length}', '/ $_days hari', AppColors.brand),
                _divider(),
                _sumCell('Terjual', num0(sold), 'porsi', AppColors.sold),
                _divider(),
                _sumCell('Terbuang', num0(wasted), 'porsi', AppColors.wasted),
                _divider(),
                _sumCell('Habis', '$stockout', '× menu', AppColors.stockout),
              ]),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 38,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                _chip('Semua menu', _menu == null, () {
                  setState(() => _menu = null);
                  _load();
                }),
                for (final m in menus)
                  _chip(m.name, _menu == m.id, () {
                    setState(() => _menu = m.id);
                    _load();
                  }),
              ]),
            ),
            const SizedBox(height: 8),
            if (_loading && _records == null)
              const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
            else if (_error != null && _records == null)
              ErrorView(message: _error!, onRetry: _load)
            else if (groups.isEmpty)
              Panel(
                child: EmptyView(
                  icon: Icons.history,
                  title: 'Belum ada rekap $_days hari terakhir',
                  text: 'Scan buku catatan, impor CSV, atau tambah rekap manual.',
                  action: FilledButton.icon(onPressed: () => context.push('/scan').then((_) => _load()), icon: const Icon(Icons.photo_camera_outlined), label: const Text('Scan buku')),
                ),
              )
            else ...[
              for (final e in groups.entries) ...[
                _dayHeader(e.key, e.value),
                Panel(
                  padding: EdgeInsets.zero,
                  child: Column(children: [
                    for (final (idx, r) in e.value.indexed) ...[
                      if (idx > 0) const Divider(height: 1),
                      _tile(r, (menuIdx[r.menuId] ?? 0).isOdd),
                    ],
                  ]),
                ),
              ],
              const SizedBox(height: 16),
              if (_days < 365)
                Center(
                  child: OutlinedButton(
                    onPressed: () {
                      setState(() => _days += 30);
                      _load();
                    },
                    child: Text('Muat ${_days + 30} hari'),
                  ),
                ),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _sumCell(String label, String value, String unit, Color c) => Expanded(
        child: Column(children: [
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: AppColors.muted, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: c, letterSpacing: -0.3)),
          Text(unit, style: const TextStyle(fontSize: 10.5, color: AppColors.muted)),
        ]),
      );

  Widget _divider() => Container(width: 1, height: 36, color: AppColors.line);

  Widget _chip(String label, bool on, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Material(
          color: on ? AppColors.ink : AppColors.surface,
          shape: StadiumBorder(side: on ? BorderSide.none : const BorderSide(color: AppColors.lineStrong)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Center(child: Text(label, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: on ? Colors.white : AppColors.ink2))),
            ),
          ),
        ),
      );

  Widget _dayHeader(String date, List<DailyRecord> items) {
    final open = items.where((r) => !r.isClosed).toList();
    int? sum(int? Function(DailyRecord) f) {
      final v = open.map(f).whereType<int>().toList();
      return v.isEmpty ? null : v.fold<int>(0, (a, b) => a + b);
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
      child: Row(children: [
        Expanded(child: Text(dayLong(date), style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.ink, fontSize: 13.5))),
        if (open.isEmpty)
          const Pill('Tutup')
        else
          Text('Terjual ${num0(sum((r) => r.sold))} · Buang ${num0(sum((r) => r.wasted))}',
              style: const TextStyle(color: AppColors.muted, fontSize: 12, fontWeight: FontWeight.w600)),
      ]),
    );
  }

  Widget _tile(DailyRecord r, bool green) {
    return InkWell(
      onTap: () => _edit(rec: r),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(children: [
          MenuAvatar(r.menuName, green: green, size: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text(r.menuName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
                if (r.stockout == true) ...[const SizedBox(width: 6), const Pill.purple('Habis')],
              ]),
              const SizedBox(height: 3),
              if (r.isClosed)
                const Text('Tutup / tidak jual', style: TextStyle(color: AppColors.muted, fontSize: 12))
              else
                Wrap(spacing: 10, children: [
                  _mini(AppColors.produced, 'Prod ${num0(r.produced)}'),
                  _mini(AppColors.wasted, 'Buang ${num0(r.wasted)}'),
                  if (r.source != 'manual') Text(sourceLabel[r.source] ?? r.source, style: const TextStyle(color: AppColors.accent700, fontSize: 11.5, fontWeight: FontWeight.w700)),
                ]),
            ]),
          ),
          if (!r.isClosed)
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(num0(r.sold), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: -0.3)),
              const Text('terjual', style: TextStyle(fontSize: 11, color: AppColors.muted)),
            ]),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.lineStrong),
        ]),
      ),
    );
  }

  Widget _mini(Color c, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
        Dot(c, size: 6),
        const SizedBox(width: 4),
        Text(t, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
      ]);
}

class _AddWay extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color bg, fg;
  final VoidCallback onTap;
  const _AddWay(this.icon, this.label, this.bg, this.fg, this.onTap);
  @override
  Widget build(BuildContext context) => Material(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(children: [
              Icon(icon, size: 20, color: fg),
              const SizedBox(width: 8),
              Expanded(child: Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: fg, fontSize: 13.5))),
              Icon(Icons.chevron_right_rounded, size: 18, color: fg),
            ]),
          ),
        ),
      );
}

/// Lembar tambah/ubah satu rekap.
class _RecordSheet extends StatefulWidget {
  final DailyRecord? rec;
  final List<Menu> menus;
  const _RecordSheet({this.rec, required this.menus});
  @override
  State<_RecordSheet> createState() => _RecordSheetState();
}

class _RecordSheetState extends State<_RecordSheet> {
  late final RecordInput _i = widget.rec != null
      ? RecordInput.from(widget.rec!)
      : RecordInput(menuId: widget.menus.firstWhere((m) => m.active, orElse: () => widget.menus.first).id, businessDate: addDays(todayStore(), -1));
  Map<String, String> _e = {};
  bool _busy = false;

  Future<void> _save() async {
    _e = validateRecord(_i, todayStore());
    if (_e.isNotEmpty) return setState(() {});
    setState(() => _busy = true);
    try {
      await Api.I.put('/api/v1/daily-records', {'records': [_i.toJson()]});
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (e is ApiException) {
        setState(() => _e = {for (final x in e.fields.entries) x.key.replaceFirst('records[0].', ''): x.value});
      }
      if (mounted) showSnack(context, errMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Hapus rekap ini?'),
        content: Text('${widget.rec!.menuName}, ${dayShort(widget.rec!.businessDate)}. Tindakan dicatat di log audit.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: AppColors.danger), onPressed: () => Navigator.pop(c, true), child: const Text('Hapus')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Api.I.delete('/api/v1/daily-records/${widget.rec!.id}');
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showSnack(context, errMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.rec != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 24),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(editing ? 'Ubah rekap' : 'Tambah rekap', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
          const SizedBox(height: 14),
          if (!editing) ...[
            DropdownButtonFormField<String>(
              initialValue: _i.menuId,
              decoration: const InputDecoration(labelText: 'Menu'),
              items: [for (final m in widget.menus.where((m) => m.active)) DropdownMenuItem(value: m.id, child: Text(m.name))],
              onChanged: (v) => setState(() => _i.menuId = v!),
            ),
            const SizedBox(height: 12),
            DateBar(date: _i.businessDate, max: todayStore(), onChanged: (d) => setState(() => _i.businessDate = d)),
            if (_e['business_date'] != null) Text(_e['business_date']!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
            const SizedBox(height: 4),
          ] else
            Text('${widget.rec!.menuName} · ${dayLong(widget.rec!.businessDate)}', style: const TextStyle(color: AppColors.muted)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _i.isClosed,
            title: const Text('Tutup / tidak jual'),
            onChanged: (v) => setState(() => _i.isClosed = v),
          ),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
                child: PortionStepper(
                    label: 'Diproduksi', color: AppColors.produced, value: _i.produced, enabled: !_i.isClosed, error: _e['produced'] != null, onChanged: (v) => setState(() => _i.produced = v))),
            const SizedBox(width: 8),
            Expanded(
                child: PortionStepper(
                    label: 'Terjual', color: AppColors.sold, value: _i.sold, enabled: !_i.isClosed, error: _e['sold'] != null, onChanged: (v) => setState(() => _i.sold = v))),
            const SizedBox(width: 8),
            Expanded(
                child: PortionStepper(
                    label: 'Terbuang', color: AppColors.wasted, value: _i.wasted, enabled: !_i.isClosed, error: _e['wasted'] != null, onChanged: (v) => setState(() => _i.wasted = v))),
          ]),
          if (['produced', 'sold', 'wasted'].any((k) => _e[k] != null))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(['produced', 'sold', 'wasted'].map((k) => _e[k]).whereType<String>().join(' '),
                  style: const TextStyle(color: AppColors.danger, fontSize: 12.5, fontWeight: FontWeight.w700)),
            ),
          const SizedBox(height: 10),
          Row(children: [
            const Expanded(child: Text('Stok habis sebelum tutup?', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
            TriStateChips(value: _i.stockout, enabled: !_i.isClosed, onChanged: (v) => setState(() => _i.stockout = v)),
          ]),
          const SizedBox(height: 10),
          TextFormField(initialValue: _i.note, decoration: const InputDecoration(labelText: 'Catatan (opsional)'), onChanged: (v) => _i.note = v),
          if (_e['is_closed'] != null) Text(_e['is_closed']!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
          const SizedBox(height: 16),
          Row(children: [
            if (editing) ...[
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
                onPressed: _delete,
                icon: const Icon(Icons.delete_outline),
                label: const Text('Hapus'),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(child: FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Menyimpan…' : 'Simpan'))),
          ]),
        ]),
      ),
    );
  }
}
