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
