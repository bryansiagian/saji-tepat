import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../core/validate.dart';
import '../../widgets/coach_tour.dart';
import '../../widgets/common.dart';

/// Buka lembar tambah/ubah rekap. Mengembalikan true bila tersimpan/terhapus.
Future<bool> openRecordSheet(BuildContext context, {DailyRecord? rec, String? date, String? menuId, required List<Menu> menus}) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => RecordSheet(rec: rec, date: date, menuId: menuId, menus: menus),
  );
  return saved == true;
}

/// Kolom pilih menu yang membuka daftar dengan pencarian (lebih cepat daripada dropdown panjang).
class MenuPickerField extends StatelessWidget {
  final List<Menu> menus;
  final String value;
  final ValueChanged<String> onChanged;
  const MenuPickerField({super.key, required this.menus, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final name = menus.where((m) => m.id == value).map((m) => m.name).firstOrNull ?? 'Pilih menu';
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        final picked = await showMenuSearch(context, menus);
        if (picked != null) onChanged(picked.id);
      },
      child: InputDecorator(
        decoration: const InputDecoration(labelText: 'Menu', suffixIcon: Icon(Icons.search_rounded)),
        child: Text(name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
      ),
    );
  }
}

/// Lembar pencarian menu. Mengembalikan menu yang dipilih (atau null).
Future<Menu?> showMenuSearch(BuildContext context, List<Menu> menus) => showModalBottomSheet<Menu>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _MenuSearchSheet(menus: menus),
    );

class _MenuSearchSheet extends StatefulWidget {
  final List<Menu> menus;
  const _MenuSearchSheet({required this.menus});
  @override
  State<_MenuSearchSheet> createState() => _MenuSearchSheetState();
}

class _MenuSearchSheetState extends State<_MenuSearchSheet> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final list = widget.menus.where((m) => q.isEmpty || m.name.toLowerCase().contains(q)).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.6,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: TextField(
              autofocus: true,
              decoration: const InputDecoration(hintText: 'Cari', prefixIcon: Icon(Icons.search_rounded)),
              onChanged: (v) => setState(() => _q = v),
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? const Center(child: Text('Menu tidak ditemukan', style: TextStyle(color: AppColors.muted)))
                : ListView.builder(
                    itemCount: list.length,
                    itemBuilder: (_, i) => ListTile(
                      leading: MenuAvatar(list[i].name, green: i.isOdd, size: 36, photoUrl: list[i].photoUrl),
                      title: Text(list[i].name, style: const TextStyle(fontWeight: FontWeight.w700)),
                      onTap: () => Navigator.pop(context, list[i]),
                    ),
                  ),
          ),
        ]),
      ),
    );
  }
}

/// Lembar tambah/ubah satu rekap.
class RecordSheet extends StatefulWidget {
  final DailyRecord? rec;
  final String? date, menuId;
  final List<Menu> menus;
  const RecordSheet({super.key, this.rec, this.date, this.menuId, required this.menus});
  @override
  State<RecordSheet> createState() => _RecordSheetState();
}

final _recTour = Tour('rekap_satu');
const _recSteps = [
  TourStep('menu', 'Pilih menu', 'Ketuk untuk mencari dan memilih menu yang mau dicatat.'),
  TourStep('tanggal', 'Tanggal', 'Tanggal penjualan yang dicatat.'),
  TourStep('tutup', 'Tidak dijual', 'Aktifkan kalau menu ini tidak dijual di hari itu.'),
  TourStep('angka', 'Angka penjualan', 'Diproduksi, terjual, dan terbuang. Kosongkan kalau tidak tahu (kosong ≠ 0).'),
  TourStep('stok', 'Stok habis?', 'Tandai kalau menu ini habis terjual.'),
  TourStep('catatan', 'Catatan', 'Opsional, misalnya "hujan" atau "ada pesanan katering".'),
  TourStep('simpan', 'Simpan', 'Simpan rekap ini ke riwayat.'),
];

class _RecordSheetState extends State<RecordSheet> {
  late final RecordInput _i = widget.rec != null
      ? RecordInput.from(widget.rec!)
      : RecordInput(menuId: widget.menuId ?? widget.menus.firstWhere((m) => m.active, orElse: () => widget.menus.first).id, businessDate: widget.date ?? addDays(todayStore(), -1));
  Map<String, String> _e = {};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _recTour.autoStart(context, _recSteps);
    });
  }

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
        content: Text('${widget.rec!.menuName}, ${dayShort(widget.rec!.businessDate)}. Data yang dihapus tidak bisa dikembalikan.'),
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
          Row(children: [
            Expanded(child: Text(editing ? 'Ubah rekap' : 'Tambah rekap', style: AppText.sheetTitle)),
            HelpTipButton(
              small: true,
              onTour: () => _recTour.start(context, _recSteps),
              title: 'Isi rekap',
              items: const [
                HelpItem(label: 'Kosong ≠ 0', text: 'Biarkan kosong kalau angkanya tidak diketahui.'),
                HelpItem(label: 'Terbuang', text: 'Hanya porsi yang benar-benar dibuang. Sisa yang masih layak bukan terbuang.'),
              ],
            ),
          ]),
          const SizedBox(height: 14),
          if (!editing) ...[
            MenuPickerField(
              key: _recTour.key('menu'),
              menus: widget.menus.where((m) => m.active).toList(),
              value: _i.menuId,
              onChanged: (v) => setState(() => _i.menuId = v),
            ),
            const SizedBox(height: 12),
            _recTour.mark('tanggal', DateBar(date: _i.businessDate, max: todayStore(), onChanged: (d) => setState(() => _i.businessDate = d))),
            if (_e['business_date'] != null) Text(_e['business_date']!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
            const SizedBox(height: 4),
          ] else
            Text('${widget.rec!.menuName} · ${dayLong(widget.rec!.businessDate)}', style: const TextStyle(color: AppColors.muted)),
          SwitchListTile(
            key: _recTour.key('tutup'),
            contentPadding: EdgeInsets.zero,
            value: _i.isClosed,
            title: const Text('Tidak dijual hari itu'),
            onChanged: (v) => setState(() => _i.isClosed = v),
          ),
          Row(key: _recTour.key('angka'), crossAxisAlignment: CrossAxisAlignment.start, children: [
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
          Row(key: _recTour.key('stok'), children: [
            const Expanded(child: Text('Stok habis di hari itu?', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
            TriStateChips(value: _i.stockout, enabled: !_i.isClosed, onChanged: (v) => setState(() => _i.stockout = v)),
          ]),
          const SizedBox(height: 10),
          TextFormField(key: _recTour.key('catatan'), initialValue: _i.note, decoration: const InputDecoration(labelText: 'Catatan (opsional)'), onChanged: (v) => _i.note = v),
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
            Expanded(child: FilledButton(key: _recTour.key('simpan'), onPressed: _busy ? null : _save, child: Text(_busy ? 'Menyimpan…' : 'Simpan'))),
          ]),
        ]),
      ),
    );
  }
}
