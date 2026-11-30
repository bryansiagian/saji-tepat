import 'package:intl/intl.dart';

const dash = '—';
final _nf = NumberFormat.decimalPattern('id_ID');
final _rp = NumberFormat.currency(locale: 'id_ID', symbol: 'Rp', decimalDigits: 0);

String num0(num? v) => v == null ? dash : _nf.format(v);
String num1(num? v) => v == null ? dash : NumberFormat('#,##0.#', 'id_ID').format(v);
String idr(num? v) => v == null ? dash : _rp.format(v);
String pct(num? v) => v == null ? dash : '${NumberFormat('#,##0.#', 'id_ID').format(v)}%';

const _hari = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];
const _bulan = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
const _bulanPanjang = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];

DateTime parseDay(String s) {
  final p = s.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

String isoDay(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
String addDays(String s, int n) => isoDay(parseDay(s).add(Duration(days: n)));

/// Tanggal hari ini di zona toko (WIB = UTC+7 untuk Asia/Jakarta).
String todayStore() => isoDay(DateTime.now().toUtc().add(const Duration(hours: 7)));

String dayShort(String s) {
  final d = parseDay(s);
  return '${d.day} ${_bulan[d.month - 1]}';
}

String dayLong(String s) {
  final d = parseDay(s);
  return '${_hari[d.weekday - 1]}, ${d.day} ${_bulanPanjang[d.month - 1]} ${d.year}';
}

String weekday(String s) => _hari[parseDay(s).weekday - 1];

String dateTime(String iso) {
  final d = DateTime.parse(iso).toLocal();
  return '${d.day} ${_bulan[d.month - 1]}, ${d.hour.toString().padLeft(2, '0')}.${d.minute.toString().padLeft(2, '0')}';
}

const methodLabel = {
  'cold_start': 'Data belum cukup',
  'statistical_weekday_median': 'Pola hari yang sama',
  'statistical_median': 'Median penjualan terbaru',
};

const sourceLabel = {'manual': 'Manual', 'csv': 'CSV', 'vision_confirmed': 'Scan AI'};

const issueLabel = {
  'tanggal_kosong': 'Tanggal tidak terbaca',
  'tanggal_tidak_valid': 'Tanggal tidak valid',
  'tahun_diasumsikan': 'Tahun diasumsikan (tidak tertulis di catatan)',
  'menu_kosong': 'Menu tidak terbaca',
  'menu_tidak_dikenal': 'Menu belum terdaftar',
  'menu_baru': 'Menu baru (ditambahkan saat simpan)',
  'menu_perlu_konfirmasi': 'Menu perlu dicek',
  'menu_dari_alias': 'Dicocokkan dari alias',
  'terjual_kosong': 'Terjual tidak terbaca',
  'angka_di_luar_batas': 'Angka tidak wajar',
  'sudah_ada_rekap': 'Sudah ada rekap',
  'sisa_bukan_buang': '"Sisa" ≠ terbuang',
  'nominal_rupiah': 'Nominal rupiah, bukan porsi',
};
