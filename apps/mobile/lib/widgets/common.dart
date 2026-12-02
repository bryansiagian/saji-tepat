import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'photo.dart';
import '../core/theme.dart';

/// Logo SajiTepat (tangan menjaga piring) — aset `assets/images/logo.png`.
class Logo extends StatelessWidget {
  final double size;
  final bool light;
  final bool showText;
  const Logo({super.key, this.size = 34, this.light = false, this.showText = true});
  @override
  Widget build(BuildContext context) {
    Widget mark = Image.asset('assets/images/logo.png', width: size, height: size, fit: BoxFit.contain, filterQuality: FilterQuality.medium);
    if (light) {
      // Di atas latar hijau, logo diberi alas krem agar tangan hijaunya tetap terlihat.
      mark = Container(
        padding: EdgeInsets.all(size * 0.12),
        decoration: BoxDecoration(color: const Color(0xFFFBF6EC), borderRadius: BorderRadius.circular(size * 0.32)),
        child: mark,
      );
    }
    return Row(mainAxisSize: MainAxisSize.min, children: [
      mark,
      if (showText) ...[
        SizedBox(width: size * 0.28),
        Text.rich(TextSpan(children: [
          TextSpan(text: 'Saji', style: TextStyle(fontWeight: FontWeight.w600, color: light ? Colors.white : AppColors.ink)),
          TextSpan(text: 'Tepat', style: TextStyle(fontWeight: FontWeight.w800, color: light ? AppColors.accent100 : AppColors.brand)),
        ]), style: TextStyle(fontSize: size * 0.55, letterSpacing: -0.5)),
      ],
    ]);
  }
}

/// Kotak ikon berwarna lembut (dipakai di kartu & daftar).
class IconBox extends StatelessWidget {
  final IconData icon;
  final Color bg, fg;
  final double size, iconSize, radius;
  const IconBox(this.icon, {super.key, required this.bg, required this.fg, this.size = 40, this.iconSize = 20, this.radius = 12});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(radius)),
        child: Icon(icon, size: iconSize, color: fg),
      );
}

/// Judul bagian + tautan aksi opsional.
class SectionHeader extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onAction;
  const SectionHeader(this.title, {super.key, this.action, this.onAction});
  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -0.2))),
        if (action != null)
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onAction,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(action!, style: const TextStyle(color: AppColors.brand, fontWeight: FontWeight.w700, fontSize: 13)),
                const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.brand),
              ]),
            ),
          ),
      ]);
}

/// Titik warna kecil untuk legenda.
class Dot extends StatelessWidget {
  final Color color;
  final double size;
  const Dot(this.color, {super.key, this.size = 8});
  @override
  Widget build(BuildContext context) => Container(width: size, height: size, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
}

/// Input angka porsi. Kosong = null (tidak diketahui), bukan 0.
class NumField extends StatefulWidget {
  final String label;
  final int? value;
  final ValueChanged<int?> onChanged;
  final bool enabled;
  final String? errorText;
  final String? hint;
  final bool dense;
  const NumField({super.key, required this.label, required this.value, required this.onChanged, this.enabled = true, this.errorText, this.hint, this.dense = false});
  @override
  State<NumField> createState() => _NumFieldState();
}

class _NumFieldState extends State<NumField> {
  late final TextEditingController _c = TextEditingController(text: widget.value?.toString() ?? '');
  @override
  void didUpdateWidget(NumField old) {
    super.didUpdateWidget(old);
    final t = widget.value?.toString() ?? '';
    if (t != _c.text) _c.text = t;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _c,
      enabled: widget.enabled,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
      textAlign: TextAlign.right,
      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.hint ?? '—',
        errorText: widget.errorText,
        errorMaxLines: 2,
        isDense: widget.dense,
        floatingLabelBehavior: FloatingLabelBehavior.always,
      ),
      onChanged: (v) => widget.onChanged(v.isEmpty ? null : int.tryParse(v)),
    );
  }
}

/// Format angka dengan titik ribuan saat diketik (120000 → 120.000), kursor tetap di posisi yang benar.
class ThousandsFormatter extends TextInputFormatter {
  static String format(int n) {
    final s = n.toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
      b.write(s[i]);
    }
    return b.toString();
  }

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp(r'^0+(?=\d)'), '');
    if (digits.isEmpty) return const TextEditingValue();
    final text = format(int.parse(digits));
    // Pertahankan jumlah digit di kiri kursor.
    final caret = newValue.selection.end.clamp(0, newValue.text.length);
    final digitsLeft = newValue.text.substring(0, caret).replaceAll(RegExp(r'\D'), '').length;
    var pos = 0, seen = 0;
    while (pos < text.length && seen < digitsLeft) {
      if (text[pos] != '.') seen++;
      pos++;
    }
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: pos));
  }
}

/// Input Rupiah dengan titik ribuan otomatis. Kosong = null.
class MoneyField extends StatefulWidget {
  final String label;
  final int? value;
  final ValueChanged<int?> onChanged;
  final String? errorText;
  final String? hint;
  const MoneyField({super.key, required this.label, required this.value, required this.onChanged, this.errorText, this.hint});
  @override
  State<MoneyField> createState() => _MoneyFieldState();
}

class _MoneyFieldState extends State<MoneyField> {
  late final TextEditingController _c = TextEditingController(text: widget.value == null ? '' : ThousandsFormatter.format(widget.value!));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: _c,
        keyboardType: TextInputType.number,
        // Maks. 10 digit (≈ Rp 9,9 miliar) termasuk titik pemisah.
        inputFormatters: [ThousandsFormatter(), LengthLimitingTextInputFormatter(13)],
        textAlign: TextAlign.right,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
        decoration: InputDecoration(
          labelText: widget.label,
          prefixText: 'Rp ',
          hintText: widget.hint ?? '—',
          errorText: widget.errorText,
          errorMaxLines: 2,
          floatingLabelBehavior: FloatingLabelBehavior.always,
        ),
        onChanged: (v) {
          final d = v.replaceAll('.', '');
          widget.onChanged(d.isEmpty ? null : int.tryParse(d));
        },
      );
}

/// Stok habis: Habis / Tidak / ? (tidak diketahui = null) — segmen kecil.
class TriStateChips extends StatelessWidget {
  final bool? value;
  final ValueChanged<bool?> onChanged;
  final bool enabled;
  const TriStateChips({super.key, required this.value, required this.onChanged, this.enabled = true});
  @override
  Widget build(BuildContext context) {
    Widget seg(String label, bool? v) {
      final on = value == v;
      final yes = v == true;
      return GestureDetector(
        onTap: enabled ? () => onChanged(v) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: on ? (yes ? AppColors.stockout : AppColors.surface) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            boxShadow: on && !yes ? const [BoxShadow(color: Color(0x14000000), blurRadius: 3, offset: Offset(0, 1))] : null,
          ),
          child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: on ? (yes ? Colors.white : AppColors.ink) : AppColors.muted)),
        ),
      );
    }

    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: AppColors.line, borderRadius: BorderRadius.circular(10)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [seg('Habis', true), seg('Tidak', false), seg('?', null)]),
      ),
    );
  }
}

class Pill extends StatelessWidget {
  final String text;
  final Color bg;
  final Color fg;
  final IconData? icon;
  const Pill(this.text, {super.key, this.bg = AppColors.line2, this.fg = AppColors.ink2, this.icon});
  const Pill.green(this.text, {super.key, this.icon})
      : bg = AppColors.brand50,
        fg = AppColors.brand700;
  const Pill.amber(this.text, {super.key, this.icon})
      : bg = AppColors.warn50,
        fg = const Color(0xFF8F5D0F);
  const Pill.blue(this.text, {super.key, this.icon})
      : bg = AppColors.info50,
        fg = AppColors.infoInk;
  const Pill.red(this.text, {super.key, this.icon})
      : bg = AppColors.danger50,
        fg = AppColors.danger;
  const Pill.purple(this.text, {super.key, this.icon})
      : bg = AppColors.stockout50,
        fg = const Color(0xFF6B42A6);
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 12, color: fg), const SizedBox(width: 4)],
        Flexible(child: Text(text, overflow: TextOverflow.ellipsis, style: TextStyle(color: fg, fontSize: 11.5, fontWeight: FontWeight.w700))),
      ]),
    );
  }
}

class SimulasiBadge extends StatelessWidget {
  const SimulasiBadge({super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: AppColors.warn50,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFE7C27A)),
        ),
        child: const Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.science_outlined, size: 13, color: Color(0xFF8F5D0F)),
          SizedBox(width: 4),
          Text('Data simulasi', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF8F5D0F))),
        ]),
      );
}

class AlertBox extends StatelessWidget {
  final String text;
  final Color bg, fg;
  final IconData icon;
  const AlertBox.info(this.text, {super.key})
      : bg = AppColors.info50,
        fg = AppColors.infoInk,
        icon = Icons.info_outline;
  const AlertBox.warn(this.text, {super.key})
      : bg = AppColors.warn50,
        fg = const Color(0xFF7A520F),
        icon = Icons.warning_amber_rounded;
  const AlertBox.danger(this.text, {super.key})
      : bg = AppColors.danger50,
        fg = const Color(0xFF8F2A20),
        icon = Icons.error_outline;
  const AlertBox.ok(this.text, {super.key})
      : bg = AppColors.brand50,
        fg = AppColors.brand700,
        icon = Icons.check_circle_outline;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 18, color: fg),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: TextStyle(color: fg, fontSize: 13, height: 1.4, fontWeight: FontWeight.w500))),
        ]),
      );
}

class EmptyView extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? text;
  final Widget? action;
  const EmptyView({super.key, required this.icon, required this.title, this.text, this.action});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(color: AppColors.brand50, borderRadius: BorderRadius.circular(20)),
            child: Icon(icon, color: AppColors.brand, size: 28),
          ),
          const SizedBox(height: 14),
          Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
          if (text != null) ...[
            const SizedBox(height: 6),
            Text(text!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted)),
          ],
          if (action != null) ...[const SizedBox(height: 16), action!],
        ]),
      );
}

class ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const ErrorView({super.key, required this.message, required this.onRetry});
  @override
  Widget build(BuildContext context) => EmptyView(
        icon: Icons.cloud_off_rounded,
        title: 'Gagal memuat data',
        text: message,
        action: OutlinedButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh), label: const Text('Coba lagi')),
      );
}

/// Kartu dengan padding standar.
class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  final Color? borderColor;
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.color, this.borderColor});
  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: color ?? AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: borderColor ?? AppColors.line),
          boxShadow: const [BoxShadow(color: Color(0x0F17211D), blurRadius: 18, offset: Offset(0, 6), spreadRadius: -10)],
        ),
        child: child,
      );
}

class StatTile extends StatelessWidget {
  final String label, value;
  final String? hint;
  final Color color;
  final IconData icon;
  const StatTile({super.key, required this.label, required this.value, this.hint, required this.color, required this.icon});
  @override
  Widget build(BuildContext context) => Panel(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 12.5, fontWeight: FontWeight.w600))),
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(9)),
              child: Icon(icon, size: 16, color: color),
            ),
          ]),
          const SizedBox(height: 6),
          Text(value, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: color, letterSpacing: -0.5)),
          if (hint != null) Text(hint!, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 11.5)),
        ]),
      );
}

void showSnack(BuildContext context, String msg, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg), backgroundColor: error ? const Color(0xFF7D1F16) : AppColors.ink));
}

/// Navigasi tanggal (sebelumnya / berikutnya / pilih).
class DateBar extends StatelessWidget {
  final String date;
  final String? max;
  final ValueChanged<String> onChanged;
  final String? badge;
  const DateBar({super.key, required this.date, required this.onChanged, this.max, this.badge});

  @override
  Widget build(BuildContext context) {
    String fmt(String s) {
      final p = s.split('-');
      return '${p[2]}/${p[1]}/${p[0]}';
    }

    final canNext = max == null || date.compareTo(max!) < 0;
    return Panel(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: Row(children: [
        IconButton(
          tooltip: 'Sebelumnya',
          onPressed: () => onChanged(_add(date, -1)),
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () async {
              final d = DateTime.parse(date);
              final picked = await showDatePicker(
                context: context,
                initialDate: d,
                firstDate: DateTime(2023),
                lastDate: max != null ? DateTime.parse(max!) : DateTime(2100),
              );
              if (picked != null) onChanged('${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}');
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(children: [
                Text(_long(date), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(fmt(date), style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                  if (badge != null) ...[const SizedBox(width: 6), Pill.green(badge!)],
                ]),
              ]),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Berikutnya',
          onPressed: canNext ? () => onChanged(_add(date, 1)) : null,
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ]),
    );
  }

  static String _add(String s, int n) {
    final d = DateTime.parse(s).add(Duration(days: n));
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  static String _long(String s) {
    const hari = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];
    const bulan = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
    final d = DateTime.parse(s);
    return '${hari[d.weekday - 1]}, ${d.day} ${bulan[d.month - 1]} ${d.year}';
  }
}

/// Input porsi dengan tombol −/+. Kosong = null (tidak diketahui), BUKAN 0.
class PortionStepper extends StatefulWidget {
  final int? value;
  final ValueChanged<int?> onChanged;
  final String? label;
  final Color? color;
  final bool error, enabled, big;
  const PortionStepper({super.key, required this.value, required this.onChanged, this.label, this.color, this.error = false, this.enabled = true, this.big = false});
  @override
  State<PortionStepper> createState() => _PortionStepperState();
}

class _PortionStepperState extends State<PortionStepper> {
  late final TextEditingController _c = TextEditingController(text: widget.value?.toString() ?? '');
  @override
  void didUpdateWidget(PortionStepper old) {
    super.didUpdateWidget(old);
    final t = widget.value?.toString() ?? '';
    if (t != _c.text) _c.text = t;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _step(int d) => widget.onChanged(((widget.value ?? 0) + d).clamp(0, 100000));

  @override
  Widget build(BuildContext context) {
    final big = widget.big;
    final btnSize = big ? 46.0 : 30.0;
    Widget btn(IconData icon, VoidCallback? onTap, {bool primary = false}) => Material(
          color: primary ? AppColors.brand : (big ? AppColors.surface : AppColors.surface2),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(big ? 12 : 8), side: big && !primary ? const BorderSide(color: AppColors.lineStrong) : BorderSide.none),
          child: InkWell(
            borderRadius: BorderRadius.circular(big ? 12 : 8),
            onTap: widget.enabled ? onTap : null,
            child: SizedBox(width: btnSize, height: btnSize, child: Icon(icon, size: big ? 22 : 16, color: primary ? Colors.white : AppColors.ink2)),
          ),
        );
    final box = Container(
      height: big ? 62 : 48,
      padding: EdgeInsets.symmetric(horizontal: big ? 8 : 5),
      decoration: BoxDecoration(
        color: widget.error ? AppColors.danger50 : (big ? AppColors.surface2 : (widget.enabled ? AppColors.surface : AppColors.surface2)),
        borderRadius: BorderRadius.circular(big ? 16 : 12),
        border: Border.all(color: widget.error ? AppColors.danger : AppColors.lineStrong, width: widget.error ? 1.5 : 1),
      ),
      child: Row(children: [
        btn(Icons.remove_rounded, (widget.value ?? 0) > 0 ? () => _step(-1) : null),
        Expanded(
          child: TextField(
            controller: _c,
            enabled: widget.enabled,
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
            style: TextStyle(fontFamily: kFont, fontSize: big ? 26 : 17, fontWeight: FontWeight.w800, letterSpacing: big ? -0.8 : -0.2, color: widget.error ? AppColors.danger : AppColors.ink),
            decoration: const InputDecoration(
              hintText: '—',
              filled: false,
              isDense: true,
              contentPadding: EdgeInsets.zero,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
            ),
            onChanged: (v) => widget.onChanged(v.isEmpty ? null : int.tryParse(v)),
          ),
        ),
        btn(Icons.add_rounded, () => _step(1), primary: big),
      ]),
    );
    if (widget.label == null) return box;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        if (widget.color != null) ...[Dot(widget.color!), const SizedBox(width: 6)],
        Flexible(child: Text(widget.label!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.ink2))),
      ]),
      const SizedBox(height: 6),
      box,
    ]);
  }
}

/// Inisial menu (2 huruf) dalam kotak berwarna.
class MenuAvatar extends StatelessWidget {
  final String name;
  final bool green;
  final double size;
  final String? photoUrl;
  const MenuAvatar(this.name, {super.key, this.green = false, this.size = 42, this.photoUrl});
  @override
  Widget build(BuildContext context) {
    if (photoUrl != null) {
      return PhotoBox(url: photoUrl, size: size, radius: size * 0.29, fallback: MenuAvatar(name, green: green, size: size), semanticLabel: 'Foto $name');
    }
    final w = name.split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    final ini = w.isEmpty ? '?' : (w.length >= 2 ? '${w[0][0]}${w[1][0]}' : w[0].substring(0, w[0].length >= 2 ? 2 : 1)).toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: green ? AppColors.brand50 : AppColors.accent50, borderRadius: BorderRadius.circular(size * 0.29)),
      child: Text(ini, style: TextStyle(color: green ? AppColors.brand : AppColors.accent700, fontWeight: FontWeight.w800, fontSize: size * 0.31)),
    );
  }
}


/// Kepala halaman tab: judul (gaya sama di semua halaman) + ikon bantuan opsional + aksi di kanan.
class PageHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? help;
  final Widget? trailing;
  const PageHeader(this.title, {super.key, this.subtitle, this.help, this.trailing});

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(child: Semantics(header: true, child: Text(title, style: AppText.pageTitle, maxLines: 1, overflow: TextOverflow.ellipsis))),
              if (help != null) ...[const SizedBox(width: 8), help!],
            ]),
            if (subtitle != null) ...[
              const SizedBox(height: 3),
              Text(subtitle!, style: AppText.pageSubtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
            ],
          ]),
        ),
        if (trailing != null) ...[const SizedBox(width: 12), trailing!],
      ]);
}

/// Satu poin penjelasan pada pop-up bantuan.
class HelpItem {
  final String? label;
  final String text;
  const HelpItem({this.label, required this.text});
}

/// Tombol tanda tanya (?) yang membuka pop-up informasi penjelasan.
class HelpTipButton extends StatelessWidget {
  final String title;
  final List<HelpItem> items;
  final bool small;
  final Widget? extra;

  /// Memutar ulang panduan sorotan (coach mark) halaman ini.
  final VoidCallback? onTour;
  const HelpTipButton({super.key, required this.title, required this.items, this.small = false, this.extra, this.onTour});

  void _show(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: AppText.sheetTitle),
              const SizedBox(height: 14),
              for (final it in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: Icon(Icons.circle, size: 6, color: AppColors.brand),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text.rich(
                          TextSpan(children: [
                            if (it.label != null) TextSpan(text: '${it.label}: ', style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink)),
                            TextSpan(text: it.text, style: const TextStyle(color: AppColors.ink2)),
                          ]),
                          style: const TextStyle(fontSize: 13.5, height: 1.45),
                        ),
                      ),
                    ],
                  ),
                ),
              if (extra != null) ...[
                const SizedBox(height: 4),
                extra!,
                const SizedBox(height: 12),
              ],
              const SizedBox(height: 8),
              if (onTour != null) ...[
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(c);
                    // tunggu sheet tertutup dulu, baru tampilkan panduan
                    Future<void>.delayed(const Duration(milliseconds: 280), onTour);
                  },
                  icon: const Icon(Icons.tour_outlined, size: 18),
                  label: const Text('Lihat panduan halaman ini'),
                ),
                const SizedBox(height: 8),
              ],
              FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Mengerti')),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final boxSize = small ? 24.0 : 30.0;
    final iconSize = small ? 16.0 : 19.0;
    return Semantics(
      button: true,
      label: 'Informasi: $title',
      child: InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: () => _show(context),
        child: Container(
          width: boxSize,
          height: boxSize,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.surface,
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.lineStrong),
          ),
          child: Icon(Icons.help_outline_rounded, size: iconSize, color: AppColors.muted),
        ),
      ),
    );
  }
}
