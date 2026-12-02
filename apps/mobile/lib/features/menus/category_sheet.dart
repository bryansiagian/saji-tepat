import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/models.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/coach_tour.dart';
import '../../widgets/common.dart';

/// Kelola kategori menu: tambah, ganti nama, hapus, dan atur urutan (seret).
class CategorySheet extends ConsumerStatefulWidget {
  const CategorySheet({super.key, this.focusAdd = false});
  final bool focusAdd;
  @override
  ConsumerState<CategorySheet> createState() => _CategorySheetState();
}

final _catTour = Tour('kategori');
const _catSteps = [
  TourStep('baru', 'Kategori baru', 'Ketik nama kategori, misalnya Makanan berat atau Minuman.'),
  TourStep('tambah', 'Tambah', 'Simpan kategori baru.'),
  TourStep('geser', 'Atur urutan', 'Tahan dan seret ikon ini untuk mengubah urutan kategori.'),
  TourStep('ubah', 'Ganti nama & hapus', 'Ganti nama kategori, atau hapus. Menunya tidak ikut terhapus.'),
  TourStep('selesai', 'Selesai', 'Tutup dan kembali ke daftar menu.'),
];

class _CategorySheetState extends ConsumerState<CategorySheet> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !widget.focusAdd) _catTour.autoStart(context, _catSteps);
    });
  }
  final _new = TextEditingController();
  String? _err;
  bool _busy = false;

  Future<void> _reload() => ref.read(sessionProvider.notifier).loadMenus();

  String _msg(Object e) => e is ApiException && e.fields['name'] != null ? e.fields['name']! : errMsg(e);

  Future<void> _run(Future<void> Function() fn) async {
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      await fn();
      await _reload();
    } catch (e) {
      if (mounted) setState(() => _err = _msg(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add() async {
    final name = _new.text.trim();
    if (name.isEmpty) return;
    await _run(() async {
      await Api.I.post('/api/v1/menu-categories', {'name': name});
      _new.clear();
    });
  }

  Future<void> _rename(MenuCategory c) async {
    final ctl = TextEditingController(text: c.name);
    final v = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Ganti nama kategori'),
        content: TextField(controller: ctl, autofocus: true, maxLength: 40, textCapitalization: TextCapitalization.words),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(d, ctl.text.trim()), child: const Text('Simpan')),
        ],
      ),
    );
    if (v == null || v.isEmpty || v == c.name) return;
    await _run(() => Api.I.patch('/api/v1/menu-categories/${c.id}', {'name': v}));
  }

  Future<void> _delete(MenuCategory c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Hapus kategori ${c.name}?'),
        content: Text(c.menuCount > 0
            ? '${c.menuCount} menu di kategori ini tidak ikut terhapus; menu tersebut menjadi tanpa kategori.'
            : 'Kategori ini belum dipakai menu mana pun.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Hapus')),
        ],
      ),
    );
    if (ok != true) return;
    await _run(() => Api.I.delete('/api/v1/menu-categories/${c.id}'));
  }

  Future<void> _reorder(List<MenuCategory> cats, int from, int to) async {
    if (to > from) to -= 1;
    if (from == to) return;
    final ids = cats.map((c) => c.id).toList();
    ids.insert(to, ids.removeAt(from));
    await _run(() => Api.I.put('/api/v1/menu-categories/order', {'ids': ids}));
  }

  @override
  Widget build(BuildContext context) {
    final cats = ref.watch(sessionProvider).categories;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Expanded(child: Text('Kelola kategori', style: AppText.sheetTitle)),
          HelpTipButton(
            small: true,
            onTour: () => _catTour.start(context, _catSteps),
            title: 'Kelola kategori',
            items: const [
              HelpItem(label: 'Urutan', text: 'Urutan kategori dipakai di daftar menu dan rencana produksi.'),
              HelpItem(label: 'Hapus', text: 'Menghapus kategori tidak menghapus menunya.'),
            ],
          ),
        ]),
        const SizedBox(height: 4),
        const Text('Seret untuk mengatur urutan. Urutan ini dipakai di daftar menu dan rencana produksi.', style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: TextField(
              key: _catTour.key('baru'),
              controller: _new,
              autofocus: widget.focusAdd,
              maxLength: 40,
              textCapitalization: TextCapitalization.words,
              onSubmitted: (_) => _add(),
              decoration: InputDecoration(hintText: 'Kategori baru, mis. Makanan berat', counterText: '', errorText: _err),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            key: _catTour.key('tambah'),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 52), padding: const EdgeInsets.symmetric(horizontal: 16)),
            onPressed: _busy ? null : _add,
            child: const Text('Tambah'),
          ),
        ]),
        const SizedBox(height: 12),
        if (cats.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Text('Belum ada kategori.', style: TextStyle(color: AppColors.muted)))
        else
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.45),
            child: ReorderableListView.builder(
              shrinkWrap: true,
              buildDefaultDragHandles: false,
              itemCount: cats.length,
              onReorder: (a, b) => _reorder(cats, a, b),
              itemBuilder: (context, i) {
                final c = cats[i];
                return Padding(
                  key: ValueKey(c.id),
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Panel(
                    padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
                    child: Row(children: [
                      ReorderableDragStartListener(
                        key: i == 0 ? _catTour.key('geser') : null,
                        index: i,
                        child: const Padding(padding: EdgeInsets.all(10), child: Icon(Icons.drag_indicator_rounded, color: AppColors.muted)),
                      ),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                          Text('${c.menuCount} menu', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                        ]),
                      ),
                      Row(key: i == 0 ? _catTour.key('ubah') : null, mainAxisSize: MainAxisSize.min, children: [
                        IconButton(tooltip: 'Ganti nama', icon: const Icon(Icons.edit_outlined, size: 20), onPressed: _busy ? null : () => _rename(c)),
                        IconButton(
                            tooltip: 'Hapus',
                            icon: const Icon(Icons.delete_outline_rounded, size: 20, color: AppColors.danger),
                            onPressed: _busy ? null : () => _delete(c)),
                      ]),
                    ]),
                  ),
                );
              },
            ),
          ),
        const SizedBox(height: 8),
        FilledButton(key: _catTour.key('selesai'), onPressed: () => Navigator.pop(context), child: const Text('Selesai')),
      ]),
    );
  }
}
