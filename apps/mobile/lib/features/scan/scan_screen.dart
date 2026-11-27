import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/api.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'scan_review_screen.dart';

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
            const Text('Sebelum memotret', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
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

  @override
  Widget build(BuildContext context) {
    final enabled = _config?['enabled'] == true;
    final pending = _recent.where((s) => s.status == 'needs_review').toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Scan buku catatan')),
      body: _phase != null
          ? _progress()
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                children: [
                  if (pending.isNotEmpty) ...[
                    Material(
                      color: AppColors.accent50,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: const BorderSide(color: AppColors.accent100),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _openReview(pending.first),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (_config != null && !enabled) ...[
                    const AlertBox.warn('Scan sedang tidak aktif. Gunakan Rekap manual atau Impor CSV.'),
                    const SizedBox(height: 16),
                  ],
                  if (_error != null) ...[AlertBox.danger(_error!), const SizedBox(height: 16)],
                  if (_pages.isEmpty) ...[
                    // ---------- Bingkai foto ----------
                    GestureDetector(
                      onTap: enabled ? () => _start(ImageSource.camera) : null,
                      child: AspectRatio(
                        aspectRatio: 4 / 4.4,
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: AppColors.line),
                          ),
                          child: Stack(
                            children: [
                              const Positioned.fill(
                                child: Padding(
                                  padding: EdgeInsets.all(28),
                                  child: CustomPaint(painter: _CornersPainter()),
                                ),
                              ),
                              Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 72,
                                      height: 72,
                                      decoration: const BoxDecoration(color: AppColors.accent50, shape: BoxShape.circle),
                                      child: const Icon(Icons.menu_book_rounded, color: AppColors.accent, size: 34),
                                    ),
                                    const SizedBox(height: 16),
                                    const Text('Foto halaman buku', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
                                    const SizedBox(height: 4),
                                    const Text('Bisa beberapa halaman sekaligus', style: TextStyle(color: AppColors.muted, fontSize: 13.5)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(minimumSize: const Size(48, 54)),
                      onPressed: enabled ? () => _start(ImageSource.camera) : null,
                      icon: const Icon(Icons.photo_camera_rounded),
                      label: const Text('Ambil foto'),
                    ),
                    const SizedBox(height: 6),
                    TextButton(
                      onPressed: enabled ? () => _start(ImageSource.gallery) : null,
                      child: const Text('atau pilih dari galeri (bisa banyak)', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ] else ...[
                    // ---------- Halaman yang sudah difoto ----------
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${_pages.length} halaman siap diproses',
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -0.3),
                          ),
                        ),
                        TextButton(onPressed: () => setState(_pages.clear), child: const Text('Hapus semua')),
                      ],
                    ),
                    const SizedBox(height: 4),
                    const Text('Foto halaman berikutnya, atau tekan Proses bila sudah semua.', style: TextStyle(color: AppColors.muted, fontSize: 13)),
                    const SizedBox(height: 12),
                    GridView.count(
                      crossAxisCount: 3,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 3 / 4,
                      children: [
                        for (final (i, x) in _pages.indexed)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.file(File(x.path), fit: BoxFit.cover, cacheWidth: 300),
                                Positioned(
                                  left: 6,
                                  top: 6,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(color: AppColors.brand, borderRadius: BorderRadius.circular(99)),
                                    child: Text(
                                      'Hal. ${i + 1}',
                                      style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  right: 2,
                                  top: 2,
                                  child: IconButton.filled(
                                    tooltip: 'Hapus halaman ${i + 1}',
                                    style: IconButton.styleFrom(backgroundColor: Colors.black54, minimumSize: const Size(30, 30), padding: EdgeInsets.zero),
                                    iconSize: 16,
                                    onPressed: () => setState(() => _pages.removeAt(i)),
                                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (_canAdd > 0)
                          Material(
                            color: AppColors.accent50,
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => _add(ImageSource.camera),
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: AppColors.accent100, width: 1.5),
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(Icons.add_a_photo_outlined, color: AppColors.accent700),
                                    const SizedBox(height: 6),
                                    Text(
                                      'Hal. ${_pages.length + 1}',
                                      style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.accent700, fontSize: 12.5),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _canAdd > 0 ? () => _add(ImageSource.camera) : null,
                            icon: const Icon(Icons.photo_camera_outlined, size: 18),
                            label: const Text('Foto lagi'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _canAdd > 0 ? () => _add(ImageSource.gallery) : null,
                            icon: const Icon(Icons.photo_library_outlined, size: 18),
                            label: const Text('Galeri'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(minimumSize: const Size(48, 54)),
                      onPressed: _process,
                      icon: const Icon(Icons.auto_awesome_rounded),
                      label: Text('Proses ${_pages.length} halaman'),
                    ),
                  ],
                  const SizedBox(height: 6),
                  if (enabled)
                    Text(
                      'Sisa $_quotaLeft halaman hari ini · maks. $_maxPages per scan',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.muted, fontSize: 12),
                    ),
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
