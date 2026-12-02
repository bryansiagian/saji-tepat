import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/category_chips.dart';
import '../../widgets/photo.dart';
import '../../widgets/coach_tour.dart';
import '../../widgets/common.dart';
import 'category_sheet.dart';

class MenusScreen extends ConsumerStatefulWidget {
  const MenusScreen({super.key});
  @override
  ConsumerState<MenusScreen> createState() => _MenusScreenState();
}

final _tour = Tour('menu');
final _formTour = Tour('menu_form');
const _steps = [
  TourStep('tambah', 'Tambah', 'Tambah menu baru atau kategori baru.'),
  TourStep('kategori', 'Kelola kategori', 'Buat, ganti nama, atau hapus kategori seperti Makanan dan Minuman.'),
  TourStep('statistik', 'Ringkasan menu', 'Jumlah menu aktif dan rata-rata margin bahan dari harga jual.'),
  TourStep('filter', 'Cari & saring', 'Cari menu atau saring per kategori.'),
  TourStep('opsi', 'Ubah menu', 'Ubah nama, harga, foto, dan kapasitas. Menu yang sudah tidak dijual bisa dinonaktifkan tanpa menghapus riwayatnya.'),
  TourStep('harga', 'Harga & biaya bahan', 'Dipakai untuk menghitung margin dan nilai kerugian makanan yang terbuang.'),
  TourStep('alias', 'Alias di buku', 'Singkatan yang kamu tulis di buku catatan (mis. NG untuk Nasi Goreng) supaya Scan dan Impor langsung mengenali menunya.'),
];
const _formSteps = [
  TourStep('foto', 'Foto makanan', 'Opsional. Foto membantu menu lebih mudah dikenali di semua halaman.'),
  TourStep('nama', 'Nama menu', 'Nama menu seperti yang dijual, misalnya Nasi Goreng.'),
  TourStep('kategori', 'Kategori', 'Kelompokkan menu supaya mudah disaring.'),
  TourStep('harga', 'Harga & biaya', 'Harga jual dan biaya bahan per porsi. Boleh dikosongkan.'),
  TourStep('kapasitas', 'Kapasitas per hari', 'Batas porsi yang sanggup dimasak sehari. Rekomendasi tidak akan melebihi angka ini.'),
  TourStep('simpan', 'Simpan', 'Simpan menu. Menu langsung muncul di Rencana dan Rekap.'),
];

class _MenusScreenState extends ConsumerState<MenusScreen> {
  String _q = '';
  String _cat = '';
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _tour.autoStart(context, _steps);
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _reload(WidgetRef ref) => ref.read(sessionProvider.notifier).loadMenus();

  Future<void> _edit(BuildContext context, WidgetRef ref, [Menu? m]) async {
    final cats = ref.read(sessionProvider).categories;
    await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => _MenuSheet(menu: m, categories: cats, initialCategory: m == null && _cat.isNotEmpty && _cat != 'none' ? _cat : null));
    // Muat ulang juga saat lembar ditutup tanpa Simpan: foto bisa sudah diganti/dihapus.
    await _reload(ref);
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

  Future<void> _categories(BuildContext context, {bool focusAdd = false}) async {
    await showModalBottomSheet<void>(
        context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => CategorySheet(focusAdd: focusAdd));
    final cats = ref.read(sessionProvider).categories;
    if (_cat.isNotEmpty && _cat != 'none' && !cats.any((c) => c.id == _cat)) setState(() => _cat = '');
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final all = session.menus;
    final q = _q.trim().toLowerCase();
    final menus = all
        .where((m) => matchesCategory(_cat, m.categoryId) && (q.isEmpty || m.name.toLowerCase().contains(q) || m.aliases.any((a) => a.alias.toLowerCase().contains(q))))
        .toList();
    final catOpts = categoryOptions([for (final c in session.categories) (c.id, c.name)], all, (Menu m) => m.categoryId);
    final active = all.where((m) => m.active).toList();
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
            padding: const EdgeInsets.only(right: 4),
            child: HelpTipButton(
              onTour: () => _tour.start(context, _steps),
              title: 'Panduan Menu',
              items: [
                HelpItem(label: 'Satuan porsi', text: 'Semua menu dihitung per porsi.'),
                HelpItem(label: 'Biaya bahan', text: 'Dipakai untuk menghitung margin kotor dan nilai kerugian makanan terbuang.'),
                HelpItem(label: 'Alias', text: 'Singkatan di buku catatan (mis. NG) agar Scan AI & Impor CSV otomatis mengenali menu.'),
              ],
            ),
          ),
          _tour.mark('kategori', IconButton(tooltip: 'Kelola kategori', icon: const Icon(Icons.category_outlined), onPressed: () => _categories(context))),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: PopupMenuButton<String>(
              key: _tour.key('tambah'),
              tooltip: 'Tambah menu atau kategori',
              position: PopupMenuPosition.under,
              color: AppColors.surface,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: AppColors.line)),
              onSelected: (v) {
                if (v == 'menu') {
                  _edit(context, ref);
                } else if (v == 'category') {
                  _categories(context, focusAdd: true);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'menu',
                  child: Row(children: [
                    Icon(Icons.restaurant_menu_rounded, size: 18, color: AppColors.brand),
                    SizedBox(width: 10),
                    Text('Tambah menu', style: TextStyle(fontWeight: FontWeight.w600)),
                  ]),
                ),
                PopupMenuItem(
                  value: 'category',
                  child: Row(children: [
                    Icon(Icons.category_outlined, size: 18, color: AppColors.accent700),
                    SizedBox(width: 10),
                    Text('Tambah kategori', style: TextStyle(fontWeight: FontWeight.w600)),
                  ]),
                ),
              ],
              child: Material(
                color: AppColors.brand,
                borderRadius: BorderRadius.circular(999),
                clipBehavior: Clip.antiAlias,
                child: const SizedBox(
                  height: 40,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 14),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.add_rounded, size: 18, color: Colors.white),
                      SizedBox(width: 6),
                      Text('Tambah', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _reload(ref),
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 32), children: [
          if (all.isEmpty)
            const Panel(child: EmptyView(icon: Icons.restaurant_menu, title: 'Belum ada menu', text: 'Tambahkan menu yang kamu jual setiap hari.'))
          else ...[
            _tour.mark('statistik', Row(children: [
              Expanded(
                child: _Stat(icon: Icons.restaurant_menu_rounded, bg: AppColors.brand50, fg: AppColors.brand, label: 'Menu aktif', value: '${active.length}', unit: '/ ${all.length}'),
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
            ])),
            if (missingCost > 0) ...[
              const SizedBox(height: 10),
              AlertBox.warn('$missingCost menu belum punya biaya bahan. Isi agar nilai makanan terbuang bisa dihitung.'),
            ],
            const SizedBox(height: 14),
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
              selectedCategory: _cat,
              onCategoryChanged: (c) => setState(() => _cat = c),
            )),
            const SizedBox(height: 14),
            if (menus.isEmpty)
              Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(_q.isNotEmpty ? 'Tidak ada menu yang cocok dengan “$_q”.' : 'Belum ada menu di kategori ini.', style: const TextStyle(color: AppColors.muted))),
          ],
          for (final (i, m) in menus.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Opacity(
                opacity: m.active ? 1 : 0.65,
                child: Panel(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      MenuAvatar(m.name, green: i.isOdd, size: 48, photoUrl: m.photoUrl),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                          const SizedBox(height: 3),
                          Row(children: [
                            if (m.categoryName != null) ...[
                              Flexible(child: Pill(m.categoryName!, bg: AppColors.accent50, fg: AppColors.accent700)),
                              const SizedBox(width: 6),
                            ],
                            if (!m.active) ...[const Pill('Nonaktif'), const SizedBox(width: 6)],
                            Text('${m.recordCount} rekap', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                          ]),
                        ]),
                      ),
                      PopupMenuButton<String>(
                        key: i == 0 ? _tour.key('opsi') : null,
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
                      key: i == 0 ? _tour.key('harga') : null,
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
                    const SizedBox(height: 8),
                    Row(children: [
                      if (m.priceIdr != null && m.costIdr != null && m.priceIdr! > 0)
                        Text('Margin ${((m.priceIdr! - m.costIdr!) / m.priceIdr! * 100).round()}%',
                            style: const TextStyle(color: AppColors.brand, fontSize: 12.5, fontWeight: FontWeight.w700)),
                      const Spacer(),
                      if (m.capacity != null) Text('Maks ${m.capacity} porsi/hari', style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
                    ]),
                    const SizedBox(height: 12),
                    const Divider(height: 1),
                    const SizedBox(height: 10),
                    Wrap(key: i == 0 ? _tour.key('alias') : null, spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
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
  final List<MenuCategory> categories;
  final String? initialCategory;
  const _MenuSheet({this.menu, required this.categories, this.initialCategory});
  @override
  State<_MenuSheet> createState() => _MenuSheetState();
}

class _MenuSheetState extends State<_MenuSheet> {
  late final _name = TextEditingController(text: widget.menu?.name ?? '');
  late int? _price = widget.menu?.priceIdr, _cost = widget.menu?.costIdr, _cap = widget.menu?.capacity;
  late String? _category = widget.menu != null ? widget.menu!.categoryId : widget.initialCategory;
  Map<String, String> _f = {};
  bool _busy = false;
  // Foto: URL tersimpan saat ini, file baru yang menunggu diunggah (menu baru), atau tanda hapus.
  late String? _photoUrl = widget.menu?.photoUrl;
  XFile? _pendingPhoto;
  bool _photoBusy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _formTour.autoStart(context, _formSteps);
    });
  }

  Future<void> _photo() async {
    final has = _photoUrl != null || _pendingPhoto != null;
    final choice = await pickPhoto(context, title: 'Foto menu', hasPhoto: has);
    if (choice == null || !mounted) return;
    final menu = widget.menu;
    if (menu == null) {
      // Menu baru: foto diunggah setelah menu disimpan.
      setState(() => _pendingPhoto = choice.delete ? null : choice.file);
      return;
    }
    setState(() => _photoBusy = true);
    try {
      final r = choice.delete ? await Api.I.delete('/api/v1/menus/${menu.id}/photo') : await uploadPhoto('/api/v1/menus/${menu.id}/photo', choice.file!);
      setState(() => _photoUrl = r['photo_url']);
    } catch (e) {
      if (mounted) showSnack(context, errMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  Widget _photoField() {
    final pending = _pendingPhoto;
    final placeholder = Container(
      color: AppColors.surface2,
      child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.add_a_photo_outlined, color: AppColors.brand),
        SizedBox(height: 4),
        Text('Foto', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.brand)),
      ]),
    );
    return Row(children: [
      pending != null
          ? GestureDetector(
              onTap: _photo,
              child: ClipRRect(borderRadius: BorderRadius.circular(18), child: Image.file(File(pending.path), width: 84, height: 84, fit: BoxFit.cover)),
            )
          : PhotoBox(url: _photoUrl, size: 84, radius: 18, busy: _photoBusy, onTap: _photo, semanticLabel: 'Foto menu', fallback: placeholder),
      const SizedBox(width: 14),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Foto makanan', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(
            _photoUrl != null || pending != null ? 'Ketuk foto untuk mengganti atau menghapus.' : 'Opsional. Ketuk untuk menambahkan.',
            style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
          ),
        ]),
      ),
    ]);
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _f = {};
    });
    final body = {
      'name': _name.text.trim(),
      'category_id': _category,
      'clear_category': _category == null,
      'price_idr': _price,
      'cost_per_portion_idr': _cost,
      'capacity': _cap,
      'clear_price': _price == null,
      'clear_cost': _cost == null,
      'clear_capacity': _cap == null,
    };
    try {
      if (widget.menu == null) {
        final created = await Api.I.post('/api/v1/menus', body);
        final pending = _pendingPhoto;
        if (pending != null) {
          try {
            await uploadPhoto('/api/v1/menus/${created['id']}/photo', pending);
          } catch (e) {
            if (mounted) showSnack(context, 'Menu tersimpan, tapi foto gagal diunggah: ${errMsg(e)}', error: true);
          }
        }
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
          Row(children: [
            Expanded(child: Text(widget.menu == null ? 'Tambah menu' : 'Ubah menu', style: AppText.sheetTitle)),
            HelpTipButton(
              small: true,
              onTour: () => _formTour.start(context, _formSteps),
              title: 'Isian menu',
              items: const [
                HelpItem(label: 'Wajib', text: 'Hanya nama menu yang wajib diisi.'),
                HelpItem(label: 'Biaya bahan', text: 'Dipakai untuk menghitung margin dan kerugian makanan terbuang.'),
              ],
            ),
          ]),
          const SizedBox(height: 14),
          _formTour.mark('foto', _photoField()),
          const SizedBox(height: 16),
          _formTour.mark('nama', TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: InputDecoration(labelText: 'Nama menu', errorText: _f['name']))),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            key: _formTour.key('kategori'),
            initialValue: widget.categories.any((c) => c.id == _category) ? _category : null,
            decoration: InputDecoration(
                labelText: 'Kategori',
                errorText: _f['category_id'],
                helperText: widget.categories.isEmpty ? 'Belum ada kategori. Buat lewat ikon kategori di atas.' : null),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text('Tanpa kategori')),
              for (final c in widget.categories) DropdownMenuItem<String?>(value: c.id, child: Text(c.name)),
            ],
            onChanged: (v) => setState(() => _category = v),
          ),
          const SizedBox(height: 12),
          _formTour.mark('harga', Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: MoneyField(label: 'Harga jual', value: _price, hint: 'opsional', errorText: _f['price_idr'], onChanged: (v) => _price = v)),
            const SizedBox(width: 8),
            Expanded(child: MoneyField(label: 'Bahan/porsi', value: _cost, hint: 'opsional', errorText: _f['cost_per_portion_idr'], onChanged: (v) => _cost = v)),
          ])),
          const SizedBox(height: 12),
          _formTour.mark('kapasitas', NumField(label: 'Kapasitas produksi/hari (porsi)', value: _cap, hint: 'opsional', errorText: _f['capacity'], onChanged: (v) => _cap = v)),
          const SizedBox(height: 6),
          const Text('Rekomendasi tidak akan melebihi kapasitas.', style: TextStyle(color: AppColors.muted, fontSize: 12)),
          const SizedBox(height: 18),
          _formTour.mark('simpan', FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Menyimpan…' : 'Simpan'))),
        ]),
      );
}
