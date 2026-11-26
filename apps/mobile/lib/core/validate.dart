import 'models.dart';

/// Validasi sisi klien yang mencerminkan aturan server (server tetap otoritas akhir).
Map<String, String> validateRecord(RecordInput r, String today) {
  final f = <String, String>{};
  if (r.businessDate.isEmpty) {
    f['business_date'] = 'Tanggal wajib diisi.';
  } else if (r.businessDate.compareTo(today) > 0) {
    f['business_date'] = 'Tanggal tidak boleh di masa depan.';
  }
  final p = r.produced, s = r.sold, w = r.wasted;
  if (s != null && p != null && s > p) f['sold'] = 'Terjual ($s) melebihi diproduksi ($p).';
  if (w != null && p != null) {
    if (w > p) {
      f['wasted'] = 'Terbuang ($w) melebihi diproduksi ($p).';
    } else if (s != null && s <= p && w > p - s) {
      f['wasted'] = 'Terbuang ($w) melebihi sisa tidak terjual (${p - s}).';
    }
  }
  if (r.isClosed) {
    if ((p ?? 0) > 0 || (s ?? 0) > 0 || (w ?? 0) > 0) f['is_closed'] = 'Hari tutup tidak boleh ada produksi/penjualan.';
  } else if (p == null && s == null && w == null && r.stockout == null) {
    f['sold'] = 'Isi minimal jumlah terjual, atau tandai hari tutup.';
  }
  return f;
}

int? unsold(int? produced, int? sold) => produced != null && sold != null ? (produced - sold).clamp(0, 1 << 30) : null;
