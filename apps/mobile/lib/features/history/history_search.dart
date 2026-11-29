import '../../core/models.dart';

/// Pencarian Riwayat yang memahami nama menu, angka, dan tanggal.
///
/// Contoh kata kunci:
///   "es teh"        → menu berisi "es teh"
///   "25"            → terjual/terbuang/sisa/diproduksi = 25, ATAU tanggal 25
///   "terjual 40"    → terjual tepat 40      ("laku 40", "jual 40")
///   "buang 3"       → terbuang tepat 3      ("terbuang 3")
///   "sisa 5"        → sisa (tidak terjual) 5
///   "produksi 50"   → diproduksi 50         ("masak 50", "dibuat 50")
///   "tgl 25"        → tanggal 25 setiap bulan
///   "25/11", "25-11-2026", "2026-11-25" → tanggal itu
///   "nov", "november" → bulan November
/// Semua syarat digabung dengan DAN, mis. "nasi goreng buang 2" atau "es teh 25/11".
class HistoryQuery {
  final List<String> words = [];
  final List<int> anyNumber = [];
  final Map<String, int> fieldNumber = {}; // sold | wasted | unsold | produced | day
  int? day, month, year;

  bool get isEmpty => words.isEmpty && anyNumber.isEmpty && fieldNumber.isEmpty && day == null && month == null;

  static const _field = {
    'terjual': 'sold', 'jual': 'sold', 'laku': 'sold', 'sold': 'sold',
    'buang': 'wasted', 'terbuang': 'wasted', 'dibuang': 'wasted', 'basi': 'wasted',
    'sisa': 'unsold',
    'produksi': 'produced', 'diproduksi': 'produced', 'masak': 'produced', 'dibuat': 'produced', 'prod': 'produced',
    'tgl': 'day', 'tanggal': 'day',
  };
  static const _months = ['jan', 'feb', 'mar', 'apr', 'mei', 'jun', 'jul', 'agu', 'sep', 'okt', 'nov', 'des'];
  static const _monthNames = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];

  HistoryQuery.parse(String raw) {
    final tokens = raw.toLowerCase().split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    String? pending; // kata kunci field yang menunggu angka
    for (final t in tokens) {
      // Tanggal lengkap / sebagian: 25/11, 25-11-2026, 2026-11-25
      final iso = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(t);
      final dmy = RegExp(r'^(\d{1,2})[/\-.](\d{1,2})(?:[/\-.](\d{2,4}))?$').firstMatch(t);
      if (iso != null) {
        year = int.parse(iso[1]!);
        month = int.parse(iso[2]!);
        day = int.parse(iso[3]!);
        pending = null;
        continue;
      }
      if (dmy != null) {
        day = int.parse(dmy[1]!);
        month = int.parse(dmy[2]!);
        if (dmy[3] != null) {
          final y = int.parse(dmy[3]!);
          year = y < 100 ? 2000 + y : y;
        }
        pending = null;
        continue;
      }
      final n = int.tryParse(t);
      if (n != null) {
        if (pending != null) {
          fieldNumber[pending] = n;
          pending = null;
        } else {
          anyNumber.add(n);
        }
        continue;
      }
      final f = _field[t];
      if (f != null) {
        pending = f;
        continue;
      }
      final mi = t.length >= 3 ? _months.indexWhere((m) => t.startsWith(m)) : -1;
      if (mi >= 0 && (t.length <= 3 || 'januari februari maret april mei juni juli agustus september oktober november desember'.contains(t))) {
        month = mi + 1;
        continue;
      }
      words.add(t);
    }
    // Kata kunci tanpa angka (mis. "terjual" saja) dianggap bagian nama menu.
    if (pending != null) words.add(_field.entries.firstWhere((e) => e.value == pending).key);
  }

  int? _value(DailyRecord r, String f) => switch (f) {
        'sold' => r.sold,
        'wasted' => r.wasted,
        'unsold' => r.unsold,
        'produced' => r.produced,
        'day' => int.tryParse(r.businessDate.substring(8, 10)),
        _ => null,
      };

  bool matches(DailyRecord r) {
    final name = r.menuName.toLowerCase();
    if (words.isNotEmpty && !name.contains(words.join(' ')) && !words.every(name.contains)) return false;
    final d = DateTime.tryParse(r.businessDate);
    if (d == null) return false;
    if (day != null && d.day != day) return false;
    if (month != null && d.month != month) return false;
    if (year != null && d.year != year) return false;
    for (final e in fieldNumber.entries) {
      if (_value(r, e.key) != e.value) return false;
    }
    for (final n in anyNumber) {
      final hit = [r.sold, r.wasted, r.unsold, r.produced, d.day].contains(n);
      if (!hit) return false;
    }
    return true;
  }

  /// Penjelasan singkat cara kata kunci dibaca (ditampilkan di bawah kolom cari).
  String describe() {
    const label = {'sold': 'terjual', 'wasted': 'terbuang', 'unsold': 'sisa', 'produced': 'diproduksi', 'day': 'tanggal'};
    final parts = <String>[
      if (words.isNotEmpty) 'menu "${words.join(' ')}"',
      for (final e in fieldNumber.entries) '${label[e.key]} ${e.value}',
      for (final n in anyNumber) 'angka $n (terjual/terbuang/sisa/diproduksi/tanggal)',
      if (day != null)
        'tanggal ${[day, if (month != null) month, if (year != null) year].join('/')}'
      else if (month != null)
        'bulan ${_monthNames[month! - 1]}${year != null ? ' $year' : ''}',
    ];
    return parts.join(' · ');
  }
}
