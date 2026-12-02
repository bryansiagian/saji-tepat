import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/api.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../widgets/coach_tour.dart';
import '../../widgets/common.dart';
import 'live_camera.dart';
import 'scan_review_screen.dart';

final _tour = Tour('scan');
const _steps = [
  TourStep('menunggu', 'Hasil menunggu ditinjau', 'Ada hasil scan sebelumnya yang belum kamu periksa. Ketuk untuk meninjau dan menyimpannya.'),
  TourStep('kamera', 'Bingkai kamera', 'Arahkan kamera ke buku catatan. Usahakan satu halaman penuh masuk bingkai, terang, dan tidak miring.', radius: 26),
  TourStep('lampu', 'Lampu', 'Nyalakan lampu HP kalau ruangan kurang terang.'),
  TourStep('ambil', 'Ambil foto', 'Foto halaman ini. Bisa foto beberapa halaman dulu (sampai 10) sebelum diproses.'),
  TourStep('galeri', 'Dari galeri', 'Pilih foto buku catatan yang sudah ada di HP, bisa beberapa sekaligus.'),
  TourStep('kuota', 'Sisa kuota', 'Jumlah halaman yang masih bisa di-scan hari ini.'),
  TourStep('halaman', 'Halaman siap diproses', 'Foto yang sudah diambil. Ketuk × untuk membuang halaman yang salah.'),
  TourStep('proses', 'Proses dengan AI', 'AI membaca semua halaman jadi tabel. Hasilnya belum disimpan: kamu periksa dulu di halaman Tinjau.'),
];

/// Smart Ledger Scan: foto beberapa halaman buku → Proses → AI membaca semua halaman (draft)
/// → penjual meninjau & mengonfirmasi sekali.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});
  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  Map<String, dynamic>? _config;
  List<LedgerScan> _recent = [];
  bool _consent = false;
  String? _phase; // uploading | processing
  String? _error;
  Timer? _poll;
  int _elapsed = 0;

  /// Foto halaman yang sudah diambil, belum dikirim. Dikirim bersama saat tombol Proses ditekan.
  final List<XFile> _pages = [];
  int _total = 0, _done = 0; // progres baca AI per halaman

  int get _maxPages => (_config?['max_pages'] as num?)?.toInt() ?? 10;
  int get _quotaLeft => ((_config?['daily_limit'] ?? 0) as num).toInt() - ((_config?['used_last_24h'] ?? 0) as num).toInt();
  int get _canAdd => [_maxPages, _quotaLeft].reduce((a, b) => a < b ? a : b) - _pages.length;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([Api.I.get('/api/v1/ledger-scans/config'), Api.I.get('/api/v1/ledger-scans')]);
      setState(() {
        _config = r[0];
        _recent = (r[1]['scans'] as List).map((e) => LedgerScan.fromJson(e)).toList();
      });
      // beri waktu kamera menyala dulu supaya tombol lampu ikut dijelaskan
      Future<void>.delayed(const Duration(milliseconds: 900), () {
        if (mounted) _tour.autoStart(context, _steps, stillValid: () => _phase == null);
      });
    } catch (e) {
      setState(() => _error = errMsg(e));
    }
  }

  /// Tambah foto halaman: kamera (1 foto) atau galeri (bisa pilih banyak sekaligus).
  Future<void> _add(ImageSource src) async {
    if (_canAdd <= 0) {
      return showSnack(
        context,
        _quotaLeft <= _pages.length ? 'Sisa kuota hari ini habis untuk ${_pages.length} halaman.' : 'Maksimal $_maxPages halaman per scan.',
        error: true,
      );
    }
    final picker = ImagePicker();
    List<XFile> got;
    if (src == ImageSource.gallery) {
      got = await picker.pickMultiImage(maxWidth: 2400, maxHeight: 2400, imageQuality: 85, limit: _canAdd > 1 ? _canAdd : null);
    } else {
      final x = await picker.pickImage(source: src, maxWidth: 2400, maxHeight: 2400, imageQuality: 85);
      got = x == null ? [] : [x];
    }
    if (got.isEmpty || !mounted) return;
    final take = got.take(_canAdd).toList();
    setState(() {
      _pages.addAll(take);
      _error = null;
    });
    if (take.length < got.length && mounted) showSnack(context, 'Hanya ${take.length} foto ditambahkan (batas halaman/kuota).');
  }

  /// Kirim semua halaman dalam SATU scan.
  Future<void> _process() async {
    if (_pages.isEmpty) return;
    setState(() {
      _phase = 'uploading';
      _error = null;
      _elapsed = 0;
      _total = _pages.length;
      _done = 0;
    });
    try {
      final form = FormData();
      form.fields.add(const MapEntry('consent', 'true'));
      for (final (i, x) in _pages.indexed) {
        form.files.add(MapEntry('image', await MultipartFile.fromFile(x.path, filename: 'halaman-${i + 1}.jpg', contentType: DioMediaType('image', 'jpeg'))));
      }
      final r = await Api.I.upload('/api/v1/ledger-scans', form);
      setState(() => _pages.clear());
      _watch(r['id']);
    } catch (e) {
      setState(() {
        _phase = null;
        _error = errMsg(e);
      });
    }
  }

  void _watch(String id) {
    setState(() => _phase = 'processing');
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 3), (t) async {
      if (!mounted) return t.cancel();
      setState(() => _elapsed += 3);
      try {
        final s = LedgerScan.fromJson(await Api.I.get('/api/v1/ledger-scans/$id'));
        if (s.status == 'processing') {
          setState(() {
            _total = s.pageCount;
            _done = s.pagesDone;
          });
          return;
        }
        t.cancel();
        setState(() => _phase = null);
        if (s.status == 'needs_review') {
          await _openReview(s);
        } else {
          setState(() => _error = s.errorMessage ?? 'Foto tidak dapat dibaca.');
        }
        _load();
      } catch (_) {
        // abaikan gangguan jaringan sesaat; polling dilanjutkan
      }
    });
  }

  Future<void> _openReview(LedgerScan s) async {
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => ScanReviewScreen(scan: s)));
    if (saved == true && mounted) {
      showSnack(context, 'Data hasil scan tersimpan ke riwayat.');
      _load();
    }
  }

  /// Persetujuan + tips ditampilkan sekali, tepat sebelum foto pertama.
  Future<bool> _askConsent() async {
    if (_consent) return true;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Sebelum memotret', style: AppText.sheetTitle),
            const SizedBox(height: 16),
            for (final t in const [
              (Icons.wb_sunny_outlined, 'Cahaya terang, tanpa bayangan'),
              (Icons.crop_free_rounded, 'Satu halaman penuh per foto, tegak dari atas'),
              (Icons.collections_outlined, 'Banyak halaman? Foto satu per satu, lalu tekan Proses'),
              (Icons.fact_check_outlined, 'Hasil AI kamu periksa dulu sebelum disimpan'),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    IconBox(t.$1, bg: AppColors.brand50, fg: AppColors.brand, size: 36, iconSize: 18, radius: 10),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(t.$2, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            Text(
              'Foto diproses layanan AI pihak ketiga, tidak dipublikasikan, dan dihapus otomatis setelah ${_config?['retention_days'] ?? 7} hari.',
              style: const TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.45),
            ),
            const SizedBox(height: 20),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Setuju & lanjut')),
          ],
        ),
      ),
    );
    if (ok == true) setState(() => _consent = true);
    return ok == true;
  }

  Future<void> _start(ImageSource src) async {
    if (!await _askConsent()) return;
    await _add(src);
  }

  final _cam = GlobalKey<LiveCameraState>();

  /// Potret dari kamera live di kotak bidik. Bila kamera live tidak tersedia, pakai kamera bawaan HP.
  Future<void> _shoot() async {
    if (!await _askConsent()) return;
    if (_canAdd <= 0) {
      if (mounted) showSnack(context, 'Maksimal $_maxPages halaman per scan, atau kuota hari ini habis.', error: true);
      return;
    }
    final cam = _cam.currentState;
    if (cam == null || !cam.ready) return _add(ImageSource.camera);
    final x = await cam.capture();
    if (x == null || !mounted) return;
    setState(() {
      _pages.add(x);
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final enabled = _config?['enabled'] == true;
    final pending = _recent.where((s) => s.status == 'needs_review').toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan buku catatan'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: HelpTipButton(
              onTour: () => _tour.start(context, _steps),
              title: 'Panduan Scan Buku',
              items: [
                HelpItem(label: 'Foto jelas', text: 'Pastikan cahaya cukup, tidak buram, dan tegak dari atas.'),
                HelpItem(label: 'Pembacaan AI', text: 'AI membaca menu, tanggal, jumlah porsi, serta menyarankan kategori untuk menu baru.'),
                HelpItem(label: 'Tinjau sebelum simpan', text: 'Semua hasil tetap bisa diperiksa dan dikoreksi sebelum disimpan ke riwayat.'),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: _phase == null
          ? SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                decoration: const BoxDecoration(
                  color: AppColors.surface,
                  border: Border(top: BorderSide(color: AppColors.line)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _tour.mark('galeri', OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(minimumSize: const Size(48, 54)),
                            onPressed: enabled && _canAdd > 0 ? () => _start(ImageSource.gallery) : null,
                            icon: const Icon(Icons.photo_library_outlined, size: 18),
                            label: const Text('Galeri'),
                          )),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: _tour.mark('ambil', FilledButton.icon(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(48, 54),
                              backgroundColor: _pages.isEmpty ? null : AppColors.surface,
                              foregroundColor: _pages.isEmpty ? null : AppColors.brand,
                              side: _pages.isEmpty ? null : const BorderSide(color: AppColors.brand, width: 1.5),
                            ),
                            onPressed: enabled && _canAdd > 0 ? _shoot : null,
                            icon: const Icon(Icons.photo_camera_rounded),
                            label: Text(_pages.isEmpty ? 'Ambil foto' : 'Foto hal. ${_pages.length + 1}'),
                          )),
                        ),
                      ],
                    ),
                    if (_pages.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: _tour.mark('proses', FilledButton.icon(
                          style: FilledButton.styleFrom(minimumSize: const Size(48, 54)),
                          onPressed: _process,
                          icon: const Icon(Icons.auto_awesome_rounded),
                          label: Text('Proses ${_pages.length} halaman'),
                        )),
                      ),
                    ],
                    if (enabled) ...[
                      const SizedBox(height: 8),
                      _tour.mark('kuota', Text(
                        'Sisa $_quotaLeft halaman hari ini',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.muted, fontSize: 12),
                      )),
                    ],
                  ],
                ),
              ),
            )
          : null,
      body: _phase != null
          ? _progress()
          : Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (pending.isNotEmpty) ...[
                    _tour.mark('menunggu', Material(
                      color: AppColors.accent50,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: const BorderSide(color: AppColors.accent100),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _openReview(pending.first),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          child: Row(
                            children: [
                              const Icon(Icons.pending_actions_rounded, color: AppColors.accent700, size: 20),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '${pending.length} hasil scan menunggu ditinjau',
                                  style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.accent700, fontSize: 13.5),
                                ),
                              ),
                              const Icon(Icons.chevron_right_rounded, color: AppColors.accent700),
                            ],
                          ),
                        ),
                      ),
                    )),
                    const SizedBox(height: 10),
                  ],
                  if (_config != null && !enabled) ...[
                    const AlertBox.warn('Scan sedang tidak aktif. Gunakan Rekap manual atau Impor Excel / CSV.'),
                    const SizedBox(height: 10),
                  ],
                  if (_error != null) ...[AlertBox.danger(_error!), const SizedBox(height: 10)],
                  // ---------- Kamera live menyesuaikan proporsi kamera tanpa bar hitam ----------
                  Expanded(
                    child: Center(
                      child: _tour.mark('kamera', AspectRatio(
                        aspectRatio: 0.78,
                        child: enabled
                            ? LiveCamera(key: _cam, badge: _canAdd > 0 ? '${_pages.length + 1}' : null, torchKey: _tour.key('lampu'))
                            : Container(
                                decoration: BoxDecoration(
                                  color: AppColors.surface,
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(color: AppColors.line),
                                ),
                                child: const Stack(
                                  children: [
                                    Positioned.fill(child: Padding(padding: EdgeInsets.all(28), child: CustomPaint(painter: _CornersPainter()))),
                                    Center(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.menu_book_rounded, color: AppColors.accent, size: 40),
                                          SizedBox(height: 12),
                                          Text('Scan sedang tidak aktif', style: TextStyle(fontWeight: FontWeight.w800)),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                      )),
                    ),
                  ),
                  // ---------- Halaman yang sudah difoto ----------
                  if (_pages.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${_pages.length} halaman siap diproses',
                            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, letterSpacing: -0.2),
                          ),
                        ),
                        TextButton(onPressed: () => setState(_pages.clear), child: const Text('Hapus semua')),
                      ],
                    ),
                    _tour.mark('halaman', SizedBox(
                      height: 88,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _pages.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (_, i) => ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: SizedBox(
                            width: 68,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.file(File(_pages[i].path), fit: BoxFit.cover, cacheWidth: 240),
                                Positioned(
                                  left: 4,
                                  bottom: 4,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(color: AppColors.brand, borderRadius: BorderRadius.circular(99)),
                                    child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                                  ),
                                ),
                                Positioned(
                                  right: 0,
                                  top: 0,
                                  child: IconButton.filled(
                                    tooltip: 'Hapus halaman ${i + 1}',
                                    style: IconButton.styleFrom(backgroundColor: Colors.black54, minimumSize: const Size(26, 26), padding: EdgeInsets.zero),
                                    iconSize: 14,
                                    onPressed: () => setState(() => _pages.removeAt(i)),
                                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    )),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _progress() => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 96,
            height: 96,
            decoration: const BoxDecoration(color: AppColors.accent50, shape: BoxShape.circle),
            child: const Padding(
              padding: EdgeInsets.all(22),
              child: CircularProgressIndicator(strokeWidth: 4, color: AppColors.accent),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            _phase == 'uploading'
                ? 'Mengunggah $_total foto…'
                : _total > 1
                ? 'AI membaca halaman ${(_done + 1).clamp(1, _total)} dari $_total…'
                : 'AI sedang membaca…',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            _phase == 'uploading' ? 'Sebentar saja' : 'Biasanya 30–60 detik per halaman${_elapsed > 0 ? ' · $_elapsed dtk' : ''}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted),
          ),
          if (_phase == 'processing' && _total > 1) ...[
            const SizedBox(height: 18),
            SizedBox(
              width: 220,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(value: _done / _total, minHeight: 8, backgroundColor: AppColors.accent50, color: AppColors.accent),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

/// Sudut bingkai bidik kamera.
class _CornersPainter extends CustomPainter {
  const _CornersPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = AppColors.accent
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
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
