import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

class MenusScreen extends ConsumerWidget {
  const MenusScreen({super.key});

  Future<void> _reload(WidgetRef ref) => ref.read(sessionProvider.notifier).loadMenus();

  Future<void> _edit(BuildContext context, WidgetRef ref, [Menu? m]) async {
    final saved = await showModalBottomSheet<bool>(context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => _MenuSheet(menu: m));
    if (saved == true) await _reload(ref);
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, Menu m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Hapus ${m.name}?'),
        content: Text(m.recordCount > 0
            ? 'Menu ini punya ${m.recordCount} rekap. Agar riwayat tetap utuh, menu akan dinonaktifkan, bukan dihapus.'
            : 'Menu belum punya rekap dan akan dihapus permanen.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(m.recordCount > 0 ? 'Nonaktifkan' : 'Hapus')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Api.I.delete('/api/v1/menus/${m.id}');
      await _reload(ref);
    } catch (e) {
      if (context.mounted) showSnack(context, errMsg(e), error: true);
    }
  }

  Future<void> _alias(BuildContext context, WidgetRef ref, Menu m) async {
    final c = TextEditingController();
    final v = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Alias untuk ${m.name}'),
        content: TextField(controller: c, autofocus: true, decoration: const InputDecoration(hintText: 'Mis. NG, Nasgor', helperText: 'Singkatan yang biasa ditulis di buku catatan')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('Tambah')),
        ],
      ),
    );
    if (v == null || v.isEmpty) return;
    try {
      await Api.I.post('/api/v1/menus/${m.id}/aliases', {'alias': v});
      await _reload(ref);
    } catch (e) {
      if (context.mounted) showSnack(context, e is ApiException && e.fields['alias'] != null ? e.fields['alias']! : errMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final menus = ref.watch(sessionProvider).menus;
    final active = menus.where((m) => m.active).toList();
    final margins = [
      for (final m in active)
        if (m.priceIdr != null && m.costIdr != null && m.priceIdr! > 0) (m.priceIdr! - m.costIdr!) / m.priceIdr! * 100
    ];
    final avgMargin = margins.isEmpty ? null : margins.reduce((a, b) => a + b) / margins.length;
    final missingCost = active.where((m) => m.costIdr == null).length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Menu'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 14)),
              onPressed: () => _edit(context, ref),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Tambah'),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _reload(ref),
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 32), children: [
          if (menus.isEmpty)
            const Panel(child: EmptyView(icon: Icons.restaurant_menu, title: 'Belum ada menu', text: 'Tambahkan menu yang kamu jual setiap hari.'))
          else ...[
            Row(children: [
              Expanded(
                child: _Stat(icon: Icons.restaurant_menu_rounded, bg: AppColors.brand50, fg: AppColors.brand, label: 'Menu aktif', value: '${active.length}', unit: '/ ${menus.length}'),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Stat(
                    icon: Icons.account_balance_wallet_outlined,
                    bg: AppColors.accent50,
                    fg: AppColors.accent700,
                    label: 'Margin bahan',
                    value: avgMargin == null ? '—' : '${avgMargin.round()}%',
                    unit: 'rata-rata'),
              ),
            ]),
            if (missingCost > 0) ...[
              const SizedBox(height: 10),
              AlertBox.warn('$missingCost menu belum punya biaya bahan. Isi agar nilai makanan terbuang bisa dihitung.'),
            ],
            const SizedBox(height: 16),
          ],
          for (final (i, m) in menus.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Opacity(
                opacity: m.active ? 1 : 0.65,
                child: Panel(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      MenuAvatar(m.name, green: i.isOdd),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                          const SizedBox(height: 3),
                          Row(children: [
                            m.active ? const Pill.green('Aktif') : const Pill('Nonaktif'),
                            Text('  ${m.recordCount} rekap', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                          ]),
                        ]),
                      ),
                      PopupMenuButton<String>(
                        icon: const Icon(Icons.more_vert_rounded, color: AppColors.muted),
                        onSelected: (v) async {
                          if (v == 'edit') await _edit(context, ref, m);
                          if (v == 'toggle') {
                            try {
                              await Api.I.patch('/api/v1/menus/${m.id}', {'active': !m.active});
                              await _reload(ref);
                            } catch (e) {
                              if (context.mounted) showSnack(context, errMsg(e), error: true);
                            }
                          }
                          if (v == 'delete' && context.mounted) await _delete(context, ref, m);
                        },
                        itemBuilder: (_) => [
                          const PopupMenuItem(value: 'edit', child: Text('Ubah')),
                          PopupMenuItem(value: 'toggle', child: Text(m.active ? 'Nonaktifkan' : 'Aktifkan')),
                          const PopupMenuItem(value: 'delete', child: Text('Hapus', style: TextStyle(color: AppColors.danger))),
                        ],
                      ),
                    ]),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(14)),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const Text('Harga jual', style: TextStyle(color: AppColors.muted, fontSize: 11.5)),
                            Text(idr(m.priceIdr), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 19, letterSpacing: -0.4)),
                          ]),
                        ),
                        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          const Text('Biaya bahan', style: TextStyle(color: AppColors.muted, fontSize: 11.5)),
                          Text(idr(m.costIdr), style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink2)),
                        ]),
                      ]),
                    ),
                    if (m.priceIdr != null && m.costIdr != null && m.priceIdr! > 0) ...[
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: (m.costIdr! / m.priceIdr!).clamp(0.0, 1.0),
                          minHeight: 8,
                          backgroundColor: AppColors.brand100,
                          color: AppColors.accent,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(children: [
                        const Dot(AppColors.accent, size: 7),
                        const SizedBox(width: 5),
                        const Text('Bahan', style: TextStyle(color: AppColors.muted, fontSize: 12)),
                        const Spacer(),
                        Text('Margin ${idr(m.priceIdr! - m.costIdr!)} · ${((m.priceIdr! - m.costIdr!) / m.priceIdr! * 100).round()}%',
                            style: const TextStyle(color: AppColors.brand, fontSize: 12, fontWeight: FontWeight.w800)),
                      ]),
                    ],
                    const SizedBox(height: 10),
                    Row(children: [
                      const Icon(Icons.speed_rounded, size: 16, color: AppColors.brand),
                      const SizedBox(width: 6),
                      const Text('Kapasitas ', style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
                      Text(m.capacity == null ? 'tidak dibatasi' : '${m.capacity} porsi/hari', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                    ]),
                    const SizedBox(height: 12),
                    const Divider(height: 1),
                    const SizedBox(height: 10),
                    Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      const Padding(
                        padding: EdgeInsets.only(right: 2),
                        child: Text('Alias di buku:', style: TextStyle(color: AppColors.muted, fontSize: 12, fontWeight: FontWeight.w600)),
                      ),
                      for (final a in m.aliases)
                        InputChip(
                          label: Text(a.alias, style: const TextStyle(color: AppColors.brand700, fontWeight: FontWeight.w700, fontSize: 12)),
                          visualDensity: VisualDensity.compact,
                          backgroundColor: AppColors.brand50,
                          side: BorderSide.none,
                          shape: const StadiumBorder(),
                          deleteIconColor: AppColors.brand700,
                          onDeleted: () async {
                            try {
                              await Api.I.delete('/api/v1/menu-aliases/${a.id}');
                              await _reload(ref);
                            } catch (e) {
                              if (context.mounted) showSnack(context, errMsg(e), error: true);
                            }
                          },
                        ),
                      ActionChip(
                        avatar: const Icon(Icons.add, size: 16, color: AppColors.brand),
                        label: const Text('Alias', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                        visualDensity: VisualDensity.compact,
                        shape: const StadiumBorder(side: BorderSide(color: AppColors.lineStrong)),
                        onPressed: () => _alias(context, ref, m),
                      ),
                    ]),
                  ]),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final IconData icon;
  final Color bg, fg;
  final String label, value, unit;
  const _Stat({required this.icon, required this.bg, required this.fg, required this.label, required this.value, required this.unit});
  @override
  Widget build(BuildContext context) => Panel(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          IconBox(icon, bg: bg, fg: fg, size: 38, iconSize: 18, radius: 11),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 11.5, fontWeight: FontWeight.w600)),
              Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
                const SizedBox(width: 4),
                Flexible(child: Text(unit, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 12))),
              ]),
            ]),
          ),
        ]),
      );
}

class _MenuSheet extends StatefulWidget {
  final Menu? menu;
  const _MenuSheet({this.menu});
  @override
  State<_MenuSheet> createState() => _MenuSheetState();
}

class _MenuSheetState extends State<_MenuSheet> {
  late final _name = TextEditingController(text: widget.menu?.name ?? '');
  late int? _price = widget.menu?.priceIdr, _cost = widget.menu?.costIdr, _cap = widget.menu?.capacity;
  Map<String, String> _f = {};
  bool _busy = false;

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _f = {};
    });
    final body = {
      'name': _name.text.trim(),
      'price_idr': _price,
      'cost_per_portion_idr': _cost,
      'capacity': _cap,
      'clear_price': _price == null,
      'clear_cost': _cost == null,
      'clear_capacity': _cap == null,
    };
    try {
      if (widget.menu == null) {
        await Api.I.post('/api/v1/menus', body);
      } else {
        await Api.I.patch('/api/v1/menus/${widget.menu!.id}', body);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (e is ApiException && e.fields.isNotEmpty) {
        setState(() => _f = e.fields);
      } else if (mounted) {
        showSnack(context, errMsg(e), error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.menu == null ? 'Tambah menu' : 'Ubah menu', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
          const SizedBox(height: 14),
          TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: InputDecoration(labelText: 'Nama menu', errorText: _f['name'])),
          const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: NumField(label: 'Harga jual (Rp)', value: _price, hint: 'opsional', onChanged: (v) => _price = v)),
            const SizedBox(width: 8),
            Expanded(child: NumField(label: 'Bahan/porsi (Rp)', value: _cost, hint: 'opsional', onChanged: (v) => _cost = v)),
          ]),
          const SizedBox(height: 12),
          NumField(label: 'Kapasitas produksi/hari (porsi)', value: _cap, hint: 'opsional', errorText: _f['capacity'], onChanged: (v) => _cap = v),
          const SizedBox(height: 6),
          const Text('Rekomendasi tidak akan melebihi kapasitas.', style: TextStyle(color: AppColors.muted, fontSize: 12)),
          const SizedBox(height: 18),
          FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Menyimpan…' : 'Simpan')),
        ]),
      );
}
