import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';

/// True setelah animasi pembuka selesai; router menahan pengguna di /splash sampai ini true.
final introDoneProvider = StateProvider<bool>((_) => false);

/// Layar pembuka beranimasi sebelum masuk ke halaman login/beranda.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});
  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> with TickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 3000));
  static const double _logoSize = 150;
  late final AnimationController _loop = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();

  Animation<double> _seg(double a, double b, [Curve c = Curves.easeOutCubic]) =>
      CurvedAnimation(parent: _intro, curve: Interval(a, b, curve: c));

  // Urutan: piring muncul → tangan kiri → tangan kanan → tangan atas → logo utuh "berdenyut" sekali.
  late final _blobs = _seg(0.0, 0.35);
  late final _plate = _seg(0.02, 0.24, Curves.elasticOut);
  late final _handL = _seg(0.20, 0.40, Curves.easeOutBack);
  late final _handR = _seg(0.36, 0.56, Curves.easeOutBack);
  late final _handT = _seg(0.52, 0.72, Curves.easeOutBack);
  late final _settle = _seg(0.72, 0.84, Curves.easeInOut);
  late final _name = _seg(0.76, 0.90);
  late final _tag = _seg(0.84, 0.96);
  late final _dots = _seg(0.90, 1.0);

  @override
  void initState() {
    super.initState();
    // Mulai setelah frame pertama tampil (splash sistem sudah hilang), agar animasi tidak "terlewat".
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // Muat semua lapisan logo dulu agar tidak berkedip saat animasi.
      await Future.wait([
        for (final n in ['logo_plate', 'logo_hand_left', 'logo_hand_right', 'logo_hand_top', 'logo'])
          precacheImage(AssetImage('assets/images/$n.png'), context),
        Future<void>.delayed(const Duration(milliseconds: 250)),
      ]);
      if (!mounted) return;
      await _intro.forward();
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (mounted) ref.read(introDoneProvider.notifier).state = true;
    });
  }

  @override
  void dispose() {
    _intro.dispose();
    _loop.dispose();
    super.dispose();
  }

  Widget _fadeUp(Animation<double> a, Widget child, {double dy = 18}) => AnimatedBuilder(
        animation: a,
        builder: (_, c) => Opacity(
          opacity: a.value.clamp(0.0, 1.0),
          child: Transform.translate(offset: Offset(0, (1 - a.value) * dy), child: c),
        ),
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Stack(children: [
          // ---------- Lingkaran dekorasi lembut (tidak mendominasi) ----------
          AnimatedBuilder(
            animation: _blobs,
            builder: (_, _) {
              final t = _blobs.value;
              return Stack(children: [
                Positioned(
                  right: -70 - (1 - t) * 120,
                  top: -40 - (1 - t) * 120,
                  child: Opacity(
                    opacity: t,
                    child: Container(
                      width: 250,
                      height: 250,
                      decoration: const BoxDecoration(color: AppColors.brand50, shape: BoxShape.circle),
                    ),
                  ),
                ),
                Positioned(
                  left: -60,
                  bottom: size.height * 0.12,
                  child: Transform.scale(
                    scale: t,
                    child: Container(
                      width: 160,
                      height: 160,
                      decoration: const BoxDecoration(color: AppColors.accent50, shape: BoxShape.circle),
                    ),
                  ),
                ),
                Positioned(
                  right: -24 + (1 - t) * -100,
                  top: size.height * 0.62,
                  child: Container(
                    width: 92,
                    height: 92,
                    decoration: BoxDecoration(color: AppColors.accent.withValues(alpha: 0.18), shape: BoxShape.circle),
                  ),
                ),
              ]);
            },
          ),
          // ---------- Isi tengah ----------
          Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(
                width: _logoSize,
                height: _logoSize,
                child: AnimatedBuilder(
                  animation: _intro,
                  builder: (_, _) => _AssembledLogo(
                    size: _logoSize,
                    plate: _plate.value,
                    left: _handL.value,
                    right: _handR.value,
                    top: _handT.value,
                    settle: _settle.value,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              _fadeUp(
                _name,
                const Text.rich(
                  TextSpan(children: [
                    TextSpan(text: 'Saji', style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.brand700)),
                    TextSpan(text: 'Tepat', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.accent)),
                  ]),
                  style: TextStyle(fontSize: 34, letterSpacing: -1),
                ),
              ),
              const SizedBox(height: 10),
              _fadeUp(
                _tag,
                Text(
                  'Masak secukupnya, laku semuanya.',
                  style: const TextStyle(color: AppColors.muted, fontSize: 14.5, height: 1.4),
                ),
                dy: 12,
              ),
            ]),
          ),
          // ---------- Titik pemuatan ----------
          Positioned(
            left: 0,
            right: 0,
            bottom: MediaQuery.of(context).padding.bottom + 56,
            child: FadeTransition(
              opacity: _dots,
              child: AnimatedBuilder(
                animation: _loop,
                builder: (_, _) => Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(3, (i) {
                    final phase = (_loop.value - i * 0.18) % 1.0;
                    final s = 0.5 + 0.5 * math.sin(phase * math.pi).abs();
                    return Container(
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color.lerp(AppColors.brand100, AppColors.accent, s),
                      ),
                      transform: Matrix4.diagonal3Values(s, s, 1),
                      transformAlignment: Alignment.center,
                    );
                  }),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Logo yang dirakit dari lapisan: piring + 3 tangan (gambar 512×512 yang sama ukurannya sehingga
/// tumpukannya pas). Tiap tangan masuk dari arahnya masing-masing; di akhir diganti logo asli.
class _AssembledLogo extends StatelessWidget {
  final double size, plate, left, right, top, settle;
  const _AssembledLogo({required this.size, required this.plate, required this.left, required this.right, required this.top, required this.settle});

  Widget _layer(String name, double t, Offset from, {double turn = 0}) {
    final v = t.clamp(0.0, 1.0);
    return Opacity(
      opacity: v,
      child: Transform.translate(
        offset: from * (1 - t) * size,
        child: Transform.rotate(angle: turn * (1 - t), child: Image.asset('assets/images/$name.png', width: size, height: size, filterQuality: FilterQuality.medium)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // "Denyut" kecil saat logo lengkap: 1 → 1.06 → 1.
    final pulse = 1 + 0.06 * math.sin(settle * math.pi);
    return Transform.scale(
      scale: pulse,
      child: Stack(children: [
        // Piring: membesar dari tengah sambil berputar sedikit.
        Opacity(
          opacity: plate.clamp(0.0, 1.0),
          child: Transform.scale(
            scale: plate,
            child: Transform.rotate(
              angle: (1 - plate) * -0.6,
              child: Image.asset('assets/images/logo_plate.png', width: size, height: size, filterQuality: FilterQuality.medium),
            ),
          ),
        ),
        _layer('logo_hand_left', left, const Offset(-0.55, 0.35), turn: -0.35),
        _layer('logo_hand_right', right, const Offset(0.55, 0.35), turn: 0.35),
        _layer('logo_hand_top', top, const Offset(0.25, -0.5), turn: 0.25),
        // Logo asli menggantikan lapisan agar hasil akhirnya identik.
        Opacity(
          opacity: settle,
          child: Image.asset('assets/images/logo.png', width: size, height: size, filterQuality: FilterQuality.medium),
        ),
      ]),
    );
  }
}
