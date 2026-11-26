// Validasi sisi klien yang mencerminkan aturan server (server tetap otoritas akhir).
import type { RecordInput } from '../api/types'

export function validateRecord(r: RecordInput, today: string): Record<string, string> {
  const f: Record<string, string> = {}
  if (!r.business_date) f.business_date = 'Tanggal wajib diisi.'
  else if (r.business_date > today) f.business_date = 'Tanggal tidak boleh di masa depan.'
  const { produced: p, sold: s, wasted: w } = r
  if (s !== null && p !== null && s > p) f.sold = `Terjual (${s}) melebihi diproduksi (${p}).`
  if (w !== null && p !== null) {
    if (w > p) f.wasted = `Terbuang (${w}) melebihi diproduksi (${p}).`
    else if (s !== null && s <= p && w > p - s) f.wasted = `Terbuang (${w}) melebihi sisa tidak terjual (${p - s}).`
  }
  if (r.is_closed) {
    if ((p ?? 0) > 0 || (s ?? 0) > 0 || (w ?? 0) > 0) f.is_closed = 'Hari tutup tidak boleh ada produksi/penjualan.'
  } else if (p === null && s === null && w === null && r.stockout === null) {
    f.sold = 'Isi minimal jumlah terjual, atau tandai hari tutup.'
  }
  return f
}

export function isBlank(r: Pick<RecordInput, 'produced' | 'sold' | 'wasted' | 'stockout' | 'is_closed' | 'note'>) {
  return r.produced === null && r.sold === null && r.wasted === null && r.stockout === null && !r.is_closed && !r.note
}
