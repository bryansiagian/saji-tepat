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
  late final AnimationController _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));
  late final AnimationController _loop = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();

  Animation<double> _seg(double a, double b, [Curve c = Curves.easeOutCubic]) =>
      CurvedAnimation(parent: _intro, curve: Interval(a, b, curve: c));

  late final _blobs = _seg(0.0, 0.45);
  late final _logo = _seg(0.08, 0.5, Curves.elasticOut);
  late final _name = _seg(0.38, 0.65);
  late final _tag = _seg(0.55, 0.85);
  late final _dots = _seg(0.75, 1.0);

  @override
  void initState() {
    super.initState();
    // Mulai setelah frame pertama tampil (splash sistem sudah hilang), agar animasi tidak "terlewat".
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 250));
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
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.brand700,
        body: Stack(children: [
          // ---------- Lingkaran dekorasi (sama seperti halaman login) ----------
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
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.06), shape: BoxShape.circle),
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
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.04), shape: BoxShape.circle),
                    ),
                  ),
                ),
                Positioned(
                  right: -24 + (1 - t) * -100,
                  top: size.height * 0.62,
                  child: Container(
                    width: 92,
                    height: 92,
                    decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
                  ),
                ),
              ]);
            },
          ),
          // ---------- Isi tengah ----------
          Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(
                width: 200,
                height: 200,
                child: Stack(alignment: Alignment.center, children: [
                  // Gelombang cincin berdenyut di belakang logo
                  AnimatedBuilder(
                    animation: Listenable.merge([_loop, _logo]),
                    builder: (_, _) => CustomPaint(
                      size: const Size(200, 200),
                      painter: _RipplePainter(progress: _loop.value, strength: _logo.value.clamp(0.0, 1.0)),
                    ),
                  ),
                  AnimatedBuilder(
                    animation: _logo,
                    builder: (_, c) => Transform.rotate(
                      angle: (1 - _logo.value) * -0.5,
                      child: Transform.scale(scale: _logo.value, child: c),
                    ),
                    child: Container(
                      width: 104,
                      height: 104,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFBF6EC),
                        borderRadius: BorderRadius.circular(30),
                        boxShadow: [
                          BoxShadow(color: Colors.black.withValues(alpha: 0.22), blurRadius: 28, offset: const Offset(0, 12)),
                        ],
                      ),
                      child: Image.asset('assets/images/logo.png', fit: BoxFit.contain, filterQuality: FilterQuality.medium),
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: 8),
              _fadeUp(
                _name,
                const Text.rich(
                  TextSpan(children: [
                    TextSpan(text: 'Saji', style: TextStyle(fontWeight: FontWeight.w600, color: Colors.white)),
                    TextSpan(text: 'Tepat', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.accent100)),
                  ]),
                  style: TextStyle(fontSize: 34, letterSpacing: -1),
                ),
              ),
              const SizedBox(height: 10),
              _fadeUp(
                _tag,
                Text(
                  'Masak secukupnya, laku semuanya.',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 14.5, height: 1.4),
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
                        color: Color.lerp(Colors.white24, AppColors.accent, s),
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

class _RipplePainter extends CustomPainter {
  final double progress, strength;
  _RipplePainter({required this.progress, required this.strength});

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    for (var i = 0; i < 2; i++) {
      final p = (progress + i * 0.5) % 1.0;
      final r = 56 + p * 44;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = AppColors.accent.withValues(alpha: (1 - p) * 0.55 * strength);
      canvas.drawCircle(c, r, paint);
    }
  }

  @override
  bool shouldRepaint(_RipplePainter old) => old.progress != progress || old.strength != strength;
}
