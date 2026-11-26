import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'scan_review_screen.dart';

/// Smart Ledger Scan: foto 1 halaman buku → AI membaca (draft) → penjual meninjau & mengonfirmasi.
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

  Future<void> _pick(ImageSource src) async {
    if (!_consent) return showSnack(context, 'Centang persetujuan terlebih dahulu.', error: true);
    final x = await ImagePicker().pickImage(source: src, maxWidth: 2400, maxHeight: 2400, imageQuality: 85);
    if (x == null) return;
    setState(() {
      _phase = 'uploading';
      _error = null;
      _elapsed = 0;
    });
    try {
      final form = FormData.fromMap({
        'consent': 'true',
        'image': await MultipartFile.fromFile(x.path, filename: 'halaman.jpg', contentType: DioMediaType('image', 'jpeg')),
      });
      final r = await Api.I.upload('/api/v1/ledger-scans', form);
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
        if (s.status == 'processing') return;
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

  @override
  Widget build(BuildContext context) {
    final enabled = _config?['enabled'] == true;
    final limit = _config?['daily_limit'] ?? 0;
    final used = _config?['used_last_24h'] ?? 0;
    return Scaffold(
      appBar: AppBar(title: const Text('Scan Buku Catatan')),
      body: _phase != null
          ? _progress()
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFFFDF0E8), Color(0xFFFFF8F2)]),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFF6D6C2)),
                  ),
                  child: Row(children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(16)),
                      child: const Icon(Icons.document_scanner_rounded, color: Colors.white, size: 28),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Smart Ledger Scan', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                        SizedBox(height: 2),
                        Text('Foto 1 halaman buku → AI membaca tulisan → Anda periksa → simpan.', style: TextStyle(fontSize: 12.5, color: AppColors.ink2)),
                      ]),
                    ),
                  ]),
                ),
                const SizedBox(height: 14),
                if (_config != null && !enabled) const AlertBox.warn('Fitur scan sedang tidak aktif di server. Gunakan Rekap manual atau Impor CSV.'),
                if (_error != null) ...[AlertBox.danger(_error!), const SizedBox(height: 12)],
                Panel(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Tips foto yang mudah dibaca', style: TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    for (final t in const [
                      (Icons.wb_sunny_outlined, 'Cahaya cukup, hindari bayangan & pantulan lampu.'),
                      (Icons.crop_free, 'Satu halaman penuh, posisi tegak lurus dari atas.'),
                      (Icons.text_fields, 'Pastikan tanggal, nama menu, dan angka terlihat jelas.'),
                      (Icons.fact_check_outlined, 'Hasil AI selalu Anda periksa sebelum disimpan.'),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(children: [
                          Icon(t.$1, size: 18, color: AppColors.brand),
                          const SizedBox(width: 10),
                          Expanded(child: Text(t.$2, style: const TextStyle(fontSize: 13))),
                        ]),
                      ),
                  ]),
                ),
                const SizedBox(height: 12),
                CheckboxListTile(
                  value: _consent,
                  onChanged: (v) => setState(() => _consent = v ?? false),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text('Saya setuju foto diproses oleh layanan AI pihak ketiga', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                  subtitle: Text('Foto tidak dipublikasikan dan dihapus otomatis setelah ${_config?['retention_days'] ?? 7} hari.', style: const TextStyle(fontSize: 12)),
                ),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: enabled ? () => _pick(ImageSource.camera) : null,
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text('Ambil foto'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: enabled ? () => _pick(ImageSource.gallery) : null,
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('Dari galeri'),
                    ),
                  ),
                ]),
                if (enabled) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Kuota: $used/$limit scan per 24 jam', style: const TextStyle(color: AppColors.muted, fontSize: 12))),
                if (_recent.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text('Scan terakhir', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Panel(
                    padding: EdgeInsets.zero,
                    child: Column(children: [
                      for (final (i, s) in _recent.indexed) ...[
                        if (i > 0) const Divider(),
                        ListTile(
                          title: Text(dateTime(s.createdAt), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                          subtitle: Text(s.errorMessage ?? '${s.rows.length} baris terbaca${s.durationMs != null ? ' · ${(s.durationMs! / 1000).round()} dtk' : ''}',
                              maxLines: 2, style: const TextStyle(fontSize: 12.5)),
                          trailing: _status(s.status),
                          onTap: s.status == 'needs_review' ? () => _openReview(s) : null,
                        ),
                      ],
                    ]),
                  ),
                ],
              ]),
            ),
    );
  }

  Widget _status(String s) => switch (s) {
        'needs_review' => const Pill.amber('Tinjau'),
        'confirmed' => const Pill.green('Tersimpan'),
        'failed' => const Pill.red('Gagal'),
        'processing' => const Pill.blue('Diproses'),
        _ => const Pill('Dibuang'),
      };

  Widget _progress() => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(width: 64, height: 64, child: CircularProgressIndicator(strokeWidth: 5)),
            const SizedBox(height: 24),
            Text(_phase == 'uploading' ? 'Mengunggah foto…' : 'AI sedang membaca buku catatan…', style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(
              _phase == 'uploading' ? 'Mohon tunggu sebentar.' : 'Biasanya 30–60 detik. Anda bisa menunggu di sini.\n${_elapsed > 0 ? '$_elapsed detik' : ''}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted),
            ),
          ]),
        ),
      );
}
