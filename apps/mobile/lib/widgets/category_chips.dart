import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Satu pilihan filter kategori. id '' = semua, 'none' = tanpa kategori.
class CategoryOption {
  final String id, label;
  final int count;
  const CategoryOption(this.id, this.label, this.count);
}

/// Bangun opsi filter dari daftar item yang sudah urut per kategori.
/// [cats] berisi pasangan (id, nama) kategori sesuai urutan tampil.
List<CategoryOption> categoryOptions<T>(List<(String, String)> cats, List<T> items, String? Function(T) catOf) {
  if (cats.isEmpty) return const [];
  final none = items.where((i) => catOf(i) == null).length;
  return [
    CategoryOption('', 'Semua', items.length),
    for (final (id, name) in cats) CategoryOption(id, name, items.where((i) => catOf(i) == id).length),
    if (none > 0) CategoryOption('none', 'Tanpa kategori', none),
  ];
}

bool matchesCategory(String filter, String? categoryId) =>
    filter.isEmpty || (filter == 'none' ? categoryId == null : categoryId == filter);

class CategoryChips extends StatelessWidget {
  final List<CategoryOption> options;
  final String selected;
  final ValueChanged<String> onPick;
  const CategoryChips({super.key, required this.options, required this.selected, required this.onPick});

  @override
  Widget build(BuildContext context) {
    if (options.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: options.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final o = options[i];
          final on = o.id == selected;
          return Material(
            color: on ? AppColors.brand : AppColors.surface,
            shape: StadiumBorder(side: on ? BorderSide.none : const BorderSide(color: AppColors.line)),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: () => onPick(o.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(o.label, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: on ? Colors.white : AppColors.ink2)),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                    decoration: BoxDecoration(color: on ? Colors.white.withValues(alpha: 0.2) : AppColors.surface2, borderRadius: BorderRadius.circular(99)),
                    child: Text('${o.count}', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: on ? Colors.white : AppColors.muted)),
                  ),
                ]),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Tombol dropdown ringkas setinggi kolom cari untuk dipakai dalam 1 baris.
class FilterMenuButton<T> extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool active;
  final bool darkActive;
  final double maxLabelWidth;
  final List<PopupMenuEntry<T>> items;
  final ValueChanged<T> onSelected;
  final String tooltip;

  const FilterMenuButton({
    super.key,
    required this.label,
    required this.icon,
    required this.items,
    required this.onSelected,
    this.active = false,
    this.darkActive = false,
    this.maxLabelWidth = 88,
    this.tooltip = 'Filter',
  });

  @override
  Widget build(BuildContext context) {
    final bg = active ? (darkActive ? AppColors.ink : AppColors.brand50) : AppColors.surface;
    final fg = active ? (darkActive ? Colors.white : AppColors.brand700) : AppColors.ink2;
    final side = active
        ? (darkActive ? BorderSide.none : const BorderSide(color: AppColors.brand100))
        : const BorderSide(color: AppColors.lineStrong);

    return PopupMenuButton<T>(
      tooltip: tooltip,
      onSelected: onSelected,
      position: PopupMenuPosition.under,
      color: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: AppColors.line)),
      itemBuilder: (_) => items,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: side),
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 15, color: active ? fg : AppColors.muted),
            const SizedBox(width: 5),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxLabelWidth),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: fg),
              ),
            ),
            const SizedBox(width: 2),
            Icon(Icons.keyboard_arrow_down_rounded, size: 17, color: active ? fg : AppColors.muted),
          ]),
        ),
      ),
    );
  }
}

/// Baris tunggal pencarian (kiri) + filter kategori/tambahan (kanan).
class SearchFilterBar extends StatelessWidget {
  final TextEditingController controller;
  final String query;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onClearQuery;
  final String hintText;
  final List<CategoryOption> categories;
  final String selectedCategory;
  final ValueChanged<String> onCategoryChanged;
  final Widget? trailing;

  const SearchFilterBar({
    super.key,
    required this.controller,
    required this.query,
    required this.onQueryChanged,
    required this.onClearQuery,
    this.hintText = 'Cari menu...',
    this.categories = const [],
    this.selectedCategory = '',
    required this.onCategoryChanged,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final activeCat = categories.where((c) => c.id == selectedCategory).firstOrNull;
    final catLabel = selectedCategory.isEmpty ? 'Kategori' : (activeCat?.label ?? 'Kategori');

    return Row(children: [
      Expanded(
        child: SizedBox(
          height: 44,
          child: TextField(
            controller: controller,
            onChanged: onQueryChanged,
            textInputAction: TextInputAction.search,
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
            decoration: InputDecoration(
              hintText: hintText,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              prefixIcon: const Icon(Icons.search_rounded, size: 19, color: AppColors.muted),
              prefixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Hapus pencarian',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                      icon: const Icon(Icons.close_rounded, size: 17, color: AppColors.muted),
                      onPressed: onClearQuery,
                    ),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: AppColors.lineStrong)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: AppColors.lineStrong)),
            ),
          ),
        ),
      ),
      if (categories.isNotEmpty) ...[
        const SizedBox(width: 8),
        FilterMenuButton<String>(
          tooltip: 'Filter kategori',
          icon: Icons.sell_outlined,
          label: catLabel,
          active: selectedCategory.isNotEmpty,
          maxLabelWidth: trailing != null ? 68 : 96,
          onSelected: onCategoryChanged,
          items: [
            for (final o in categories)
              PopupMenuItem<String>(
                value: o.id,
                child: Row(children: [
                  Icon(
                    o.id == selectedCategory ? Icons.check_rounded : Icons.circle_outlined,
                    size: 16,
                    color: o.id == selectedCategory ? AppColors.brand : Colors.transparent,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      o.label,
                      style: TextStyle(fontWeight: o.id == selectedCategory ? FontWeight.w700 : FontWeight.w500, fontSize: 13.5),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text('${o.count}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.muted)),
                ]),
              ),
          ],
        ),
      ],
      if (trailing != null) ...[
        const SizedBox(width: 6),
        trailing!,
      ],
    ]);
  }
}
