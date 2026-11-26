// Format angka & tanggal Indonesia. null ditampilkan sebagai "—" (tidak diketahui), bukan 0.

const nf = new Intl.NumberFormat('id-ID')
const rupiah = new Intl.NumberFormat('id-ID', { style: 'currency', currency: 'IDR', maximumFractionDigits: 0 })

export const DASH = '—'

export function num(v: number | null | undefined, digits = 0): string {
  if (v === null || v === undefined || Number.isNaN(v)) return DASH
  return digits ? v.toLocaleString('id-ID', { minimumFractionDigits: digits, maximumFractionDigits: digits }) : nf.format(v)
}

export function idr(v: number | null | undefined): string {
  if (v === null || v === undefined) return DASH
  return rupiah.format(v)
}

export function pct(v: number | null | undefined): string {
  if (v === null || v === undefined) return DASH
  return `${v.toLocaleString('id-ID', { maximumFractionDigits: 1 })}%`
}

const HARI = ['Minggu', 'Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu']
const BULAN = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des']
const BULAN_PANJANG = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember']

/** Parse "YYYY-MM-DD" sebagai tanggal lokal (tanpa geser zona waktu). */
export function parseDay(s: string): Date {
  const [y, m, d] = s.split('-').map(Number)
  return new Date(y, m - 1, d)
}

export function isoDay(d: Date): string {
  const y = d.getFullYear()
  const m = String(d.getMonth() + 1).padStart(2, '0')
  const dd = String(d.getDate()).padStart(2, '0')
  return `${y}-${m}-${dd}`
}

export function addDays(s: string, n: number): string {
  const d = parseDay(s)
  d.setDate(d.getDate() + n)
  return isoDay(d)
}

/** Tanggal hari ini di zona Asia/Jakarta (zona default toko). */
export function todayJakarta(tz = 'Asia/Jakarta'): string {
  return new Intl.DateTimeFormat('en-CA', { timeZone: tz, year: 'numeric', month: '2-digit', day: '2-digit' }).format(new Date())
}

export function dayShort(s: string): string {
  const d = parseDay(s)
  return `${d.getDate()} ${BULAN[d.getMonth()]}`
}

export function dayLong(s: string): string {
  const d = parseDay(s)
  return `${HARI[d.getDay()]}, ${d.getDate()} ${BULAN_PANJANG[d.getMonth()]} ${d.getFullYear()}`
}

export function weekdayName(s: string): string {
  return HARI[parseDay(s).getDay()]
}

export function dateTime(iso: string): string {
  const d = new Date(iso)
  return `${d.getDate()} ${BULAN[d.getMonth()]} ${d.getFullYear()}, ${String(d.getHours()).padStart(2, '0')}.${String(d.getMinutes()).padStart(2, '0')}`
}

export const SOURCE_LABEL: Record<string, string> = {
  manual: 'Manual',
  csv: 'CSV',
  vision_confirmed: 'Scan AI (dikonfirmasi)',
}

export const METHOD_LABEL: Record<string, string> = {
  cold_start: 'Data belum cukup',
  statistical_weekday_median: 'Pola hari yang sama',
  statistical_median: 'Median penjualan terbaru',
}

/** Ubah isian teks menjadi angka atau null (kosong = tidak diketahui). */
export function toNullableInt(v: string | number | null | undefined): number | null {
  if (v === null || v === undefined) return null
  const s = String(v).trim()
  if (s === '') return null
  const n = Number(s)
  return Number.isFinite(n) ? Math.trunc(n) : null
}
