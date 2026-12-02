import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api.dart';
import '../../core/google_auth.dart';
import '../../core/models.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/photo.dart';
import '../../widgets/coach_tour.dart';
import '../../widgets/common.dart';
import '../auth/login_screen.dart' show FieldLabel;

final _tour = Tour('pengaturan');
const _steps = [
  TourStep('foto', 'Foto toko', 'Ketuk foto untuk mengganti foto atau logo toko.'),
  TourStep('nama', 'Profil & toko', 'Nama pemilik dan nama usaha yang tampil di aplikasi.'),
  TourStep('buffer', 'Buffer produksi', 'Cadangan porsi di atas perkiraan supaya tidak cepat kehabisan. Geser untuk mengatur, contohnya langsung terlihat di bawahnya.'),
  TourStep('zona', 'Zona waktu', 'Menentukan kapan "hari ini" berganti: WIB, WITA, atau WIT.'),
  TourStep('simpan', 'Simpan', 'Simpan perubahan profil, buffer, dan zona waktu.'),
  TourStep('omzet', 'Perkiraan omzet', 'Aktifkan untuk melihat perkiraan omzet di Beranda dan Riwayat.'),
  TourStep('google', 'Akun Google', 'Tautkan akun Google supaya bisa masuk dengan sekali ketuk.'),
  TourStep('sandi', 'Kata sandi', 'Buat atau ubah kata sandi akun.'),
  TourStep('panduan', 'Putar ulang panduan', 'Tampilkan lagi panduan seperti ini di semua halaman.'),
  TourStep('keluar', 'Keluar', 'Keluar dari akun di HP ini.'),
];

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});
  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late final _ownerName = TextEditingController(text: ref.read(sessionProvider).user?.name ?? '');
  late final _name = TextEditingController(text: ref.read(sessionProvider).store?.name ?? '');
  late double _buffer = (ref.read(sessionProvider).store?.bufferPercent ?? 5).toDouble();
  late String _tz = ref.read(sessionProvider).store?.timezone ?? 'Asia/Jakarta';
  String? _ownerErr, _nameErr;
  bool _photoBusy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _tour.autoStart(context, _steps);
    });
  }

  @override
  void dispose() {
    _ownerName.dispose();
    _name.dispose();
    super.dispose();
  }

  /// Tambah / ganti / hapus foto profil toko.
  Future<void> _storePhoto() async {
    final has = ref.read(sessionProvider).store?.photoUrl != null;
    final choice = await pickPhoto(context, title: 'Foto profil toko', hasPhoto: has);
    if (choice == null || !mounted) return;
    setState(() => _photoBusy = true);
    try {
      final r = choice.delete ? await Api.I.delete('/api/v1/store/photo') : await uploadPhoto('/api/v1/store/photo', choice.file!);
      ref.read(sessionProvider.notifier).setStore(Store.fromJson(r));
      if (mounted) showSnack(context, choice.delete ? 'Foto toko dihapus.' : 'Foto toko diperbarui.');
    } catch (e) {
      if (mounted) showSnack(context, errMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  /// Zona waktu menentukan tanggal "hari ini" untuk rekap & rencana (bukan untuk menampilkan jam).
  static const _zones = {
    'Asia/Jakarta': 'WIB (Jawa, Sumatra, Kalbar, Kalteng)',
    'Asia/Makassar': 'WITA (Bali, Nusa Tenggara, Sulawesi, Kalsel/Kaltim/Kaltara)',
    'Asia/Jayapura': 'WIT (Maluku, Papua)',
  };
  bool _busy = false;
  bool _googleBusy = false;
  bool _revBusy = false;

  Future<void> _toggleRevenue(bool value) async {
    if (ref.read(sessionProvider).store == null) return;
    setState(() => _revBusy = true);
    try {
      await ref.read(sessionProvider.notifier).updateStore({'show_revenue': value});
      if (mounted) showSnack(context, value ? 'Perkiraan omzet ditampilkan.' : 'Perkiraan omzet disembunyikan.');
    } catch (e) {
      if (mounted) showSnack(context, errMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _revBusy = false);
    }
  }

  Future<void> _linkGoogle() async {
    setState(() => _googleBusy = true);
    try {
      final token = await pickGoogleIdToken();
      if (token == null) return;
      await ref.read(sessionProvider.notifier).linkGoogle(token);
      if (mounted) showSnack(context, 'Akun Google berhasil ditautkan.');
    } catch (e) {
      if (mounted) showSnack(context, errMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _googleBusy = false);
    }
  }

  Future<void> _save() async {
    final owner = _ownerName.text.trim();
    final storeName = _name.text.trim();
    setState(() {
      _ownerErr = owner.isEmpty ? 'Nama pemilik wajib diisi.' : null;
      _nameErr = storeName.isEmpty ? 'Nama usaha wajib diisi.' : null;
    });
    if (_ownerErr != null || _nameErr != null) return;

    setState(() => _busy = true);
    var updatingOwner = false;
    try {
      final session = ref.read(sessionProvider);
      if (owner != (session.user?.name ?? '')) {
        updatingOwner = true;
        await ref.read(sessionProvider.notifier).updateMe({'name': owner});
        updatingOwner = false;
      }
      await ref.read(sessionProvider.notifier).updateStore({'name': storeName, 'buffer_percent': _buffer.round(), 'timezone': _tz});
      _ownerName.text = owner;
      _name.text = storeName;
      if (mounted) showSnack(context, 'Pengaturan disimpan.');
    } catch (e) {
      if (e is ApiException && e.fields['name'] != null && mounted) {
        setState(() {
          if (updatingOwner) {
            _ownerErr = e.fields['name'];
          } else {
            _nameErr = e.fields['name'];
          }
        });
      }
      if (mounted) showSnack(context, errMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(sessionProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pengaturan'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: HelpTipButton(
              onTour: () => _tour.start(context, _steps),
              title: 'Tentang Pengaturan',
              items: [
                HelpItem(label: 'Profil & Toko', text: 'Ubah foto toko, nama pemilik, nama usaha, buffer produksi, dan zona waktu.'),
                HelpItem(
                  label: 'Buffer produksi',
                  text: 'Cadangan porsi di atas estimasi dasar agar tidak cepat kehabisan saat ramai (0% berarti tanpa cadangan; langsung berlaku untuk saran Rencana Produksi berikutnya).',
                ),
                HelpItem(
                  label: 'Zona waktu toko',
                  text: 'Menentukan batas pergantian tanggal "hari ini" sesuai lokasi operasional (WIB/WITA/WIT) untuk Rekap Harian, Beranda, dan Rencana Produksi.',
                ),
                HelpItem(
                  label: 'Tampilkan perkiraan omzet',
                  text: 'Secara default dimatikan. Jika diaktifkan, perkiraan omzet (terjual × harga jual) ditampilkan di Beranda, Riwayat, Detail Hari, dan Dashboard Web.',
                ),
                HelpItem(label: 'Keamanan', text: 'Tautkan akun Google atau ubah kata sandi akun kapan saja; sesi lain akan otomatis keluar saat sandi diganti.'),
              ],
            ),
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 32), children: [
        // ---------- Profil ----------
        _tour.mark('foto', Panel(
          child: Row(children: [
            PhotoBox(
              url: s.store?.photoUrl,
              size: 60,
              radius: 18,
              busy: _photoBusy,
              onTap: _storePhoto,
              semanticLabel: 'Foto profil toko',
              fallback: const IconBox(Icons.storefront_rounded, bg: AppColors.brand50, fg: AppColors.brand, size: 60, iconSize: 28, radius: 18),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.store?.name ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                Text(s.user?.name ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
              ]),
            ),
          ]),
        )),
        const SizedBox(height: 14),
        // ---------- Toko & Profil ----------
        Panel(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Profil & Toko', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 14),
            const FieldLabel('Nama pemilik'),
            TextField(
              key: _tour.key('nama'),
              controller: _ownerName,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(errorText: _ownerErr),
              onChanged: (_) {
                if (_ownerErr != null) setState(() => _ownerErr = null);
              },
            ),
            const SizedBox(height: 14),
            const FieldLabel('Nama usaha'),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(errorText: _nameErr),
              onChanged: (_) {
                if (_nameErr != null) setState(() => _nameErr = null);
              },
            ),
            const SizedBox(height: 16),
            Row(children: [
              const Text('Buffer produksi', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppColors.ink2)),
              const SizedBox(width: 6),
              const HelpTipButton(
                small: true,
                title: 'Tentang Buffer Produksi',
                items: [
                  HelpItem(label: 'Fungsi', text: 'Menambahkan cadangan porsi di atas estimasi dasar agar tidak cepat kehabisan saat ramai.'),
                  HelpItem(label: 'Nilai 0%', text: 'Berarti tanpa cadangan tambahan (rekomendasi sama persis dengan estimasi).'),
                  HelpItem(label: 'Dampak', text: 'Perubahan langsung memengaruhi rekomendasi baru di Rencana Produksi tanpa mengubah riwayat.'),
                ],
              ),
              const Spacer(),
              Pill.green('${_buffer.round()}%'),
            ]),
            _tour.mark('buffer', Slider(value: _buffer, min: 0, max: 30, divisions: 30, onChanged: (v) => setState(() => _buffer = v))),
            Text('Estimasi 40 porsi → disarankan ${(40 * (1 + _buffer / 100)).ceil()} porsi',
                style: const TextStyle(color: AppColors.accent700, fontSize: 12.5, fontWeight: FontWeight.w600)),
            const SizedBox(height: 16),
            const Row(children: [
              Text('Zona waktu toko', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppColors.ink2)),
              SizedBox(width: 6),
              HelpTipButton(
                small: true,
                title: 'Tentang Zona Waktu Toko',
                items: [
                  HelpItem(text: 'Menentukan batas pergantian tanggal untuk hari ini pada Rekap Harian, Beranda, dan Rencana Produksi.'),
                  HelpItem(text: 'Pilih WIB, WITA, atau WIT sesuai lokasi operasional tokomu.'),
                ],
              ),
            ]),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              key: _tour.key('zona'),
              initialValue: _tz,
              isExpanded: true,
              items: [
                for (final e in _zones.entries) DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis)),
                if (!_zones.containsKey(_tz)) DropdownMenuItem(value: _tz, child: Text(_tz)),
              ],
              onChanged: (v) => setState(() => _tz = v ?? _tz),
            ),
            const SizedBox(height: 14),
            _tour.mark('simpan', FilledButton(onPressed: _busy ? null : _save, child: const Text('Simpan'))),
          ]),
        ),
        const SizedBox(height: 14),
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: SwitchListTile.adaptive(
            key: _tour.key('omzet'),
            secondary: const IconBox(Icons.payments_outlined, bg: AppColors.brand50, fg: AppColors.brand, size: 36, iconSize: 18, radius: 10),
            title: const Text('Tampilkan perkiraan omzet', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
            subtitle: const Text(
              'Default nonaktif. Aktifkan untuk melihat estimasi omzet di Beranda dan Riwayat.',
              style: TextStyle(fontSize: 12, color: AppColors.muted),
            ),
            value: s.store?.showRevenue ?? false,
            onChanged: _revBusy ? null : _toggleRevenue,
          ),
        ),
        const SizedBox(height: 14),
        Panel(
          padding: EdgeInsets.zero,
          child: Column(children: [
            ListTile(
              key: _tour.key('google'),
              leading: IconBox(
                s.user?.googleEmail != null ? Icons.link_rounded : Icons.add_link_rounded,
                bg: s.user?.googleEmail != null ? AppColors.brand50 : AppColors.info50,
                fg: s.user?.googleEmail != null ? AppColors.brand : AppColors.infoInk,
                size: 36,
                iconSize: 18,
                radius: 10,
              ),
              title: const Text('Akun Google', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                s.user?.googleEmail != null ? 'Tertaut · ${s.user!.googleEmail}' : 'Belum tertaut — ketuk untuk menautkan',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: s.user?.googleEmail != null ? AppColors.brand700 : AppColors.muted),
              ),
              trailing: _googleBusy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : s.user?.googleEmail != null
                      ? const Pill.green('Tertaut')
                      : const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
              onTap: _googleBusy || s.user == null || s.user!.googleEmail != null ? null : _linkGoogle,
            ),
            const Divider(height: 1),
            ListTile(
              key: _tour.key('sandi'),
              leading: const IconBox(Icons.key_rounded, bg: AppColors.brand50, fg: AppColors.brand, size: 36, iconSize: 18, radius: 10),
              title: Text(s.user?.hasPassword == false ? 'Buat kata sandi' : 'Ubah kata sandi', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: s.user?.hasPassword == false
                  ? const Text('Opsional, untuk masuk pakai email & kata sandi', style: TextStyle(fontSize: 12, color: AppColors.muted))
                  : null,
              trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
              onTap: () => showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                showDragHandle: true,
                builder: (_) => _PasswordSheet(hasPassword: s.user?.hasPassword != false),
              ),
            ),
            const Divider(height: 1),
            ListTile(
              key: _tour.key('panduan'),
              leading: const IconBox(Icons.tour_outlined, bg: AppColors.accent50, fg: AppColors.accent700, size: 36, iconSize: 18, radius: 10),
              title: const Text('Putar ulang panduan', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text('Tampilkan lagi panduan di setiap halaman', style: TextStyle(fontSize: 12, color: AppColors.muted)),
              trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
              onTap: () async {
                await Tour.resetAll();
                if (context.mounted) showSnack(context, 'Panduan akan tampil lagi saat kamu membuka tiap halaman.');
              },
            ),
            const Divider(height: 1),
            ListTile(
              key: _tour.key('keluar'),
              leading: const IconBox(Icons.logout_rounded, bg: AppColors.danger50, fg: AppColors.danger, size: 36, iconSize: 18, radius: 10),
              title: const Text('Keluar', style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700)),
              onTap: () => ref.read(sessionProvider.notifier).logout(),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Lembar buat atau ubah kata sandi.
class _PasswordSheet extends ConsumerStatefulWidget {
  final bool hasPassword;
  const _PasswordSheet({required this.hasPassword});
  @override
  ConsumerState<_PasswordSheet> createState() => _PasswordSheetState();
}

final _pwTour = Tour('kata_sandi');
const _pwSteps = [
  TourStep('saat_ini', 'Kata sandi saat ini', 'Masukkan kata sandi yang sekarang dipakai.'),
  TourStep('baru', 'Kata sandi baru', 'Minimal 8 karakter, lalu ulangi sekali lagi di bawahnya.'),
  TourStep('lihat', 'Tampilkan', 'Lihat kata sandi yang kamu ketik supaya tidak salah.'),
  TourStep('simpan', 'Simpan', 'Simpan kata sandi baru. Perangkat lain akan otomatis keluar.'),
];

class _PasswordSheetState extends ConsumerState<_PasswordSheet> {
  final _cur = TextEditingController(), _new = TextEditingController(), _conf = TextEditingController();
  Map<String, String> _e = {};
  bool _busy = false, _hide = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _pwTour.autoStart(context, _pwSteps);
    });
  }

  @override
  void dispose() {
    _cur.dispose();
    _new.dispose();
    _conf.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final e = <String, String>{};
    if (widget.hasPassword && _cur.text.isEmpty) e['current_password'] = 'Isi kata sandi saat ini.';
    if (_new.text.length < 8) {
      e['new_password'] = 'Minimal 8 karakter.';
    } else if (_new.text != _conf.text) {
      e['confirm'] = 'Konfirmasi tidak sama.';
    }
    setState(() => _e = e);
    if (e.isNotEmpty) return;
    setState(() => _busy = true);
    try {
      await Api.I.post('/api/v1/auth/password', {'current_password': _cur.text, 'new_password': _new.text});
      await ref.read(sessionProvider.notifier).refreshMe();
      if (!mounted) return;
      Navigator.pop(context);
      showSnack(context, widget.hasPassword ? 'Kata sandi berhasil diubah.' : 'Kata sandi berhasil dibuat.');
    } catch (err) {
      if (err is ApiException && err.fields.isNotEmpty) {
        setState(() => _e = err.fields);
      } else if (mounted) {
        showSnack(context, errMsg(err), error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(String label, TextEditingController c, String key, {String? hint, String? tour}) => Padding(
        key: tour == null ? null : _pwTour.key(tour),
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FieldLabel(label),
          TextField(controller: c, obscureText: _hide, decoration: InputDecoration(hintText: hint, errorText: _e[key])),
        ]),
      );

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(24, 0, 24, MediaQuery.of(context).viewInsets.bottom + 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.hasPassword ? 'Ubah kata sandi' : 'Buat kata sandi', style: AppText.sheetTitle),
          const SizedBox(height: 18),
          if (widget.hasPassword) _field('Kata sandi saat ini', _cur, 'current_password', tour: 'saat_ini'),
          _field('Kata sandi baru', _new, 'new_password', hint: 'Minimal 8 karakter', tour: 'baru'),
          _field('Ulangi kata sandi baru', _conf, 'confirm'),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: _pwTour.key('lihat'),
              style: TextButton.styleFrom(padding: EdgeInsets.zero, foregroundColor: AppColors.muted),
              onPressed: () => setState(() => _hide = !_hide),
              icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 18),
              label: Text(_hide ? 'Tampilkan' : 'Sembunyikan'),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(
            key: _pwTour.key('simpan'),
            onPressed: _busy ? null : _submit,
            child: Text(_busy ? 'Menyimpan…' : (widget.hasPassword ? 'Ubah kata sandi' : 'Buat kata sandi')),
          ),
        ]),
      );
}
