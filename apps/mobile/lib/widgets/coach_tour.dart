import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/theme.dart';

/// Panduan fitur (coach mark) untuk pengguna baru.
///
/// Seluruh layar dibuat abu-abu dan redup, kecuali satu bagian yang sedang dijelaskan
/// (tetap terang seperti biasa), lalu muncul kartu penjelasan dengan tombol Lanjut / Lewati.
/// Tiap halaman punya satu [Tour]; panduan otomatis tampil sekali saat halaman pertama kali
/// dibuka dan bisa diputar ulang dari tombol bantuan (?) di halaman itu.
///
/// Pemakaian:
/// ```dart
/// final _tour = Tour('beranda');
/// _tour.mark('hero', HeroCard(...));             // tandai bagian yang mau disorot
/// _tour.autoStart(context, _steps);                // panggil setelah isi halaman siap
/// HelpTipButton(..., onTour: () => _tour.start(context, _steps));
/// ```
class TourStep {
  /// Nama bagian yang ditandai dengan [Tour.mark], atau [GlobalKey] langsung.
  final Object target;
  final String title;
  final String body;

  /// Jarak sorotan dari tepi bagian yang disorot.
  final double pad;

  /// Sudut sorotan; null = mengikuti ukuran (bulat untuk ikon kecil).
  final double? radius;
  const TourStep(this.target, this.title, this.body, {this.pad = 6, this.radius});
}

class Tour {
  final String id;
  final Map<String, GlobalKey> _keys = {};
  Tour(this.id);

  static const _store = FlutterSecureStorage();
  static bool _running = false;
  static String _storeKey(String id) => 'tour_v1_$id';

  /// Apakah panduan sedang tampil (dipakai agar dua panduan tidak tumpang tindih).
  static bool get running => _running;

  GlobalKey key(String name) => _keys.putIfAbsent(name, () => GlobalKey(debugLabel: 'tour.$id.$name'));

  /// Tandai widget sebagai target sorotan.
  Widget mark(String name, Widget child) => KeyedSubtree(key: key(name), child: child);

  /// Tampilkan panduan sekali saja (pertama kali halaman dibuka).
  /// [stillValid] dicek lagi tepat sebelum tampil (mis. tab masih aktif).
  Future<void> autoStart(BuildContext context, List<TourStep> steps, {bool Function()? stillValid}) async {
    if (_running) return;
    try {
      if (await _store.read(key: _storeKey(id)) == '1') return;
    } catch (_) {
      return;
    }
    // Tunggu transisi halaman & animasi isi selesai.
    await Future<void>.delayed(const Duration(milliseconds: 650));
    if (!context.mounted || _running) return;
    if (stillValid != null && !stillValid()) return;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return; // ada sheet/dialog/halaman lain di atasnya
    await start(context, steps);
  }

  /// Tampilkan panduan sekarang (juga dari tombol bantuan).
  Future<void> start(BuildContext context, List<TourStep> steps) async {
    if (_running) return;
    final resolved = [
      for (final s in steps)
        if (_keyOf(s).currentContext != null) s,
    ];
    if (resolved.isEmpty) return;
    _running = true;
    try {
      unawaited(_store.write(key: _storeKey(id), value: '1').catchError((_) {}));
      await Navigator.of(context, rootNavigator: true).push(
        PageRouteBuilder<void>(
          opaque: false,
          barrierDismissible: false,
          transitionDuration: const Duration(milliseconds: 260),
          reverseTransitionDuration: const Duration(milliseconds: 200),
          pageBuilder: (_, _, _) => _TourView(steps: resolved, keyOf: _keyOf),
          transitionsBuilder: (_, a, _, c) => FadeTransition(opacity: a, child: c),
        ),
      );
    } finally {
      _running = false;
    }
  }

  GlobalKey _keyOf(TourStep s) => s.target is GlobalKey ? s.target as GlobalKey : key(s.target as String);

  /// Hapus tanda "sudah dilihat" untuk semua panduan (dipakai dari Pengaturan).
  static Future<void> resetAll() async {
    try {
      final all = await _store.readAll();
      for (final k in all.keys.where((k) => k.startsWith('tour_v1_'))) {
        await _store.delete(key: k);
      }
    } catch (_) {}
  }
}

/// Pembungkus untuk lembar bawah (bottom sheet) / layar tanpa State sendiri:
/// menampilkan panduan sekali saat pertama kali dibuka.
class TourAutoStart extends StatefulWidget {
  final Tour tour;
  final List<TourStep> steps;
  final Widget child;
  const TourAutoStart({super.key, required this.tour, required this.steps, required this.child});
  @override
  State<TourAutoStart> createState() => _TourAutoStartState();
}

class _TourAutoStartState extends State<TourAutoStart> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.tour.autoStart(context, widget.steps);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _TourView extends StatefulWidget {
  final List<TourStep> steps;
  final GlobalKey Function(TourStep) keyOf;
  const _TourView({required this.steps, required this.keyOf});
  @override
  State<_TourView> createState() => _TourViewState();
}

class _TourViewState extends State<_TourView> with SingleTickerProviderStateMixin {
  int _i = 0;
  Rect? _rect;
  bool _busy = false;
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _go(0));
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  /// Gulirkan bagian ke layar lalu ukur posisinya.
  Future<void> _go(int i) async {
    if (_busy) return;
    _busy = true;
    try {
      var idx = i;
      while (idx >= 0 && idx < widget.steps.length) {
        final ctx = widget.keyOf(widget.steps[idx]).currentContext;
        if (ctx != null && ctx.mounted) {
          final scrollable = Scrollable.maybeOf(ctx);
          if (scrollable != null) {
            await Scrollable.ensureVisible(ctx, alignment: 0.35, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
            // ensureVisible bisa memicu build ulang; ukur setelah frame berikutnya.
            await WidgetsBinding.instance.endOfFrame;
          }
          final r = _measure(widget.keyOf(widget.steps[idx]).currentContext);
          if (r != null) {
            if (!mounted) return;
            setState(() {
              _i = idx;
              _rect = r;
            });
            return;
          }
        }
        idx += i >= _i ? 1 : -1; // target hilang → lompati
      }
      if (mounted) Navigator.of(context).pop();
    } finally {
      _busy = false;
    }
  }

  Rect? _measure(BuildContext? ctx) {
    final box = ctx?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    if (box.size.width < 4 || box.size.height < 4) return null; // bagian kosong/tersembunyi → lompati
    final o = box.localToGlobal(Offset.zero);
    final size = MediaQuery.sizeOf(context);
    final r = o & box.size;
    // Bagian yang lebih besar dari layar dipotong ke area yang terlihat.
    return Rect.fromLTRB(r.left.clamp(0, size.width), r.top.clamp(0, size.height), r.right.clamp(0, size.width), r.bottom.clamp(0, size.height));
  }

  void _next() {
    HapticFeedback.selectionClick();
    if (_i >= widget.steps.length - 1) {
      Navigator.of(context).pop();
    } else {
      _go(_i + 1);
    }
  }

  void _back() {
    if (_i > 0) _go(_i - 1);
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final step = widget.steps[_i];
    final rect = _rect;
    return PopScope(
      canPop: true,
      child: Material(
        type: MaterialType.transparency,
        child: rect == null
            ? const SizedBox.expand()
            : TweenAnimationBuilder<Rect?>(
                tween: RectTween(end: rect.inflate(step.pad)),
                duration: const Duration(milliseconds: 320),
                curve: Curves.easeOutCubic,
                builder: (context, hole, _) {
                  final h = hole ?? rect.inflate(step.pad);
                  final radius = step.radius ?? (h.shortestSide <= 72 ? h.shortestSide / 2 : 18.0);
                  return Stack(children: [
                    // Lapisan abu-abu: semua tampilan diredupkan & dibuat hitam-putih, kecuali bagian yang disorot.
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _next,
                        child: ClipPath(
                          clipper: _HoleClipper(h, radius),
                          child: BackdropFilter(
                            filter: const ColorFilter.matrix(_grey),
                            child: const ColoredBox(color: Color(0xA6262A28)),
                          ),
                        ),
                      ),
                    ),
                    // Cincin berdenyut di sekeliling bagian yang disorot.
                    Positioned.fromRect(
                      rect: h,
                      child: IgnorePointer(
                        child: AnimatedBuilder(
                          animation: _pulse,
                          builder: (_, _) {
                            final t = _pulse.value;
                            return Stack(clipBehavior: Clip.none, children: [
                              Positioned.fill(
                                child: Container(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(radius),
                                    border: Border.all(color: Colors.white, width: 2.5),
                                  ),
                                ),
                              ),
                              Positioned(
                                left: -10 * t,
                                top: -10 * t,
                                right: -10 * t,
                                bottom: -10 * t,
                                child: Container(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(radius + 10 * t),
                                    border: Border.all(color: AppColors.accent.withValues(alpha: (1 - t) * 0.9), width: 3),
                                  ),
                                ),
                              ),
                            ]);
                          },
                        ),
                      ),
                    ),
                    _card(context, mq, h, step),
                  ]);
                },
              ),
      ),
    );
  }

  Widget _card(BuildContext context, MediaQueryData mq, Rect hole, TourStep step) {
    final screen = mq.size;
    const gap = 16.0, estH = 210.0;
    final spaceBelow = screen.height - mq.padding.bottom - hole.bottom;
    final spaceAbove = hole.top - mq.padding.top;
    final below = spaceBelow >= estH + gap || spaceBelow >= spaceAbove;
    final last = _i == widget.steps.length - 1;
    final card = Container(
      key: ValueKey(_i),
      constraints: const BoxConstraints(maxWidth: 420),
      padding: const EdgeInsets.fromLTRB(18, 14, 14, 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 24, offset: Offset(0, 10))],
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(color: AppColors.brand50, borderRadius: BorderRadius.circular(99)),
            child: Text('${_i + 1} dari ${widget.steps.length}', style: const TextStyle(color: AppColors.brand, fontWeight: FontWeight.w800, fontSize: 11.5)),
          ),
          const Spacer(),
          if (!last)
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              style: TextButton.styleFrom(foregroundColor: AppColors.muted, visualDensity: VisualDensity.compact),
              child: const Text('Lewati'),
            ),
        ]),
        const SizedBox(height: 6),
        Text(step.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -0.2, color: AppColors.ink)),
        const SizedBox(height: 4),
        Text(step.body, style: const TextStyle(fontSize: 13.5, height: 1.45, color: AppColors.ink2)),
        const SizedBox(height: 12),
        Row(children: [
          // titik penanda langkah
          Expanded(
            child: Wrap(spacing: 5, runSpacing: 5, children: [
              for (var k = 0; k < widget.steps.length; k++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: k == _i ? 18 : 7,
                  height: 7,
                  decoration: BoxDecoration(color: k == _i ? AppColors.brand : AppColors.lineStrong, borderRadius: BorderRadius.circular(99)),
                ),
            ]),
          ),
          if (_i > 0)
            TextButton(onPressed: _back, style: TextButton.styleFrom(visualDensity: VisualDensity.compact), child: const Text('Kembali')),
          const SizedBox(width: 4),
          FilledButton(
            onPressed: _next,
            style: FilledButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 18)),
            child: Text(last ? 'Selesai' : 'Lanjut'),
          ),
        ]),
      ]),
    );
    final switcher = AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: Offset(0, below ? 0.06 : -0.06), end: Offset.zero).animate(a), child: c)),
      child: card,
    );
    return Positioned(
      left: 16,
      right: 16,
      top: below ? (hole.bottom + gap).clamp(mq.padding.top + 8, screen.height) : null,
      bottom: below ? null : (screen.height - hole.top + gap).clamp(mq.padding.bottom + 8, screen.height),
      child: Center(child: switcher),
    );
  }
}

/// Matriks warna hitam-putih (luminance).
const List<double> _grey = [
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0, //
  0, 0, 0, 1, 0,
];

/// Seluruh layar dikurangi lubang sorotan.
class _HoleClipper extends CustomClipper<Path> {
  final Rect hole;
  final double radius;
  _HoleClipper(this.hole, this.radius);
  @override
  Path getClip(Size size) => Path()
    ..fillType = PathFillType.evenOdd
    ..addRect(Offset.zero & size)
    ..addRRect(RRect.fromRectAndRadius(hole, Radius.circular(radius)));
  @override
  bool shouldReclip(_HoleClipper old) => old.hole != hole || old.radius != radius;
}
