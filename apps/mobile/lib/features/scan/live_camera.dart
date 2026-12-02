import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../../widgets/common.dart';

/// Kamera live di dalam kotak bidik layar Scan. Panggil [LiveCameraState.capture] lewat GlobalKey
/// untuk memotret. Kamera dilepas saat aplikasi ke latar belakang dan dinyalakan lagi saat kembali.
class LiveCamera extends StatefulWidget {
  /// Label kecil di pojok kiri atas, mis. "Hal. 2".
  final String? badge;

  /// Penanda tombol lampu untuk panduan sorotan.
  final GlobalKey? torchKey;
  const LiveCamera({super.key, this.badge, this.torchKey});
  @override
  State<LiveCamera> createState() => LiveCameraState();
}

class LiveCameraState extends State<LiveCamera> with WidgetsBindingObserver {
  CameraController? _c;
  String? _error;
  bool _busy = false, _torch = false, _flash = false;

  /// True bila kamera siap dipakai (bila false, layar Scan memakai kamera bawaan HP).
  bool get ready => _c?.value.isInitialized == true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _c?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final c = _c;
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      if (c == null) return;
      _c = null;
      c.dispose();
      if (mounted) setState(() => _torch = false);
    } else if (state == AppLifecycleState.resumed && _c == null) {
      _init();
    }
  }

  Future<void> _init() async {
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) throw CameraException('none', 'Tidak ada kamera');
      final back = cams.firstWhere((c) => c.lensDirection == CameraLensDirection.back, orElse: () => cams.first);
      final c = CameraController(back, ResolutionPreset.veryHigh, enableAudio: false, imageFormatGroup: ImageFormatGroup.jpeg);
      await c.initialize();
      await c.setFlashMode(FlashMode.off).catchError((_) {});
      if (!mounted) return c.dispose();
      setState(() {
        _c = c;
        _error = null;
      });
    } on CameraException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.code.contains('Denied') || e.code.contains('denied')
          ? 'Izin kamera ditolak. Izinkan di Pengaturan, atau pakai tombol Galeri.'
          : 'Kamera tidak tersedia di perangkat ini.');
    }
  }

  /// Memotret dari tampilan live. Null bila kamera belum siap.
  Future<XFile?> capture() async {
    final c = _c;
    if (c == null || !c.value.isInitialized || _busy || c.value.isTakingPicture) return null;
    setState(() {
      _busy = true;
      _flash = true;
    });
    HapticFeedback.mediumImpact();
    try {
      final shot = await c.takePicture();
      if (_torch) {
        await c.setFlashMode(FlashMode.torch).catchError((_) {});
      }
      return shot;
    } on CameraException {
      return null;
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        Future.delayed(const Duration(milliseconds: 120), () {
          if (mounted) setState(() => _flash = false);
        });
      }
    }
  }

  Future<void> _toggleTorch() async {
    final c = _c;
    if (c == null) return;
    try {
      await c.setFlashMode(_torch ? FlashMode.off : FlashMode.torch);
      if (mounted) setState(() => _torch = !_torch);
    } on CameraException {
      if (mounted) showSnack(context, 'Lampu senter tidak tersedia di kamera ini.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    Widget body;
    if (_error != null) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(color: AppColors.accent50, shape: BoxShape.circle),
              child: const Icon(Icons.no_photography_outlined, color: AppColors.accent, size: 30),
            ),
            const SizedBox(height: 12),
            Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
          ]),
        ),
      );
    } else if (c == null || !c.value.isInitialized) {
      body = const Center(child: CircularProgressIndicator(color: Colors.white70));
    } else {
      // Pratinjau memenuhi kotak (crop tengah), orientasi potret tanpa bar hitam.
      final size = c.value.previewSize;
      body = size == null
          ? CameraPreview(c)
          : ClipRect(
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(width: size.height, height: size.width, child: CameraPreview(c)),
              ),
            );
    }
    final dark = _error == null;
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        color: dark ? Colors.black : AppColors.surface,
        child: Stack(fit: StackFit.expand, children: [
          body,
          IgnorePointer(child: Padding(padding: const EdgeInsets.fromLTRB(22, 60, 22, 52), child: CustomPaint(painter: _Corners(dark ? Colors.white : AppColors.accent)))),
          if (widget.badge != null && dark)
            Positioned(
              left: 14,
              top: 14,
              child: Container(
                constraints: const BoxConstraints(minWidth: 28),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(99)),
                child: Text(widget.badge!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5)),
              ),
            ),
          if (ready)
            Positioned(
              right: 10,
              top: 10,
              child: IconButton.filled(
                key: widget.torchKey,
                tooltip: _torch ? 'Matikan lampu' : 'Nyalakan lampu',
                style: IconButton.styleFrom(backgroundColor: _torch ? AppColors.accent : Colors.black45),
                onPressed: _toggleTorch,
                icon: Icon(_torch ? Icons.flashlight_on_rounded : Icons.flashlight_off_rounded, color: Colors.white),
              ),
            ),
          if (ready)
            const Positioned(
              left: 0,
              right: 0,
              bottom: 14,
              child: Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(color: Colors.black45, borderRadius: BorderRadius.all(Radius.circular(99))),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    child: Text('Satu halaman penuh di dalam bingkai', style: TextStyle(color: Colors.white, fontSize: 12)),
                  ),
                ),
              ),
            ),
          // Kilatan putih singkat saat memotret.
          IgnorePointer(
            child: AnimatedOpacity(
              opacity: _flash ? 0.7 : 0,
              duration: const Duration(milliseconds: 120),
              child: const ColoredBox(color: Colors.white),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Corners extends CustomPainter {
  final Color color;
  const _Corners(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    const l = 28.0;
    final w = size.width, h = size.height;
    for (final (x, y, dx, dy) in [(0.0, 0.0, 1, 1), (w, 0.0, -1, 1), (0.0, h, 1, -1), (w, h, -1, -1)]) {
      canvas.drawLine(Offset(x, y), Offset(x + l * dx, y), p);
      canvas.drawLine(Offset(x, y), Offset(x, y + l * dy), p);
    }
  }

  @override
  bool shouldRepaint(covariant _Corners old) => old.color != color;
}
