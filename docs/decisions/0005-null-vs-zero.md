# ADR 0005 — `null` ≠ `0`

**Keputusan.** Kolom porsi (`produced`, `sold`, `wasted`) dan `stockout` nullable. Kosong di form/CSV/hasil AI
disimpan `null` (tidak diketahui). Tanggal tanpa catatan tidak dibuatkan baris (tidak ada zero-fill).
Laporan menjumlahkan hanya nilai yang diketahui dan menyertakan jumlah datanya (`*_known`); grafik menampilkan
celah, bukan nol. `unsold` hanya dihitung bila `produced` dan `sold` diketahui; `unsold` tidak pernah dianggap `wasted`.

**Aturan konsistensi** (DB constraint + validasi API + validasi klien):
`sold ≤ produced`, `wasted ≤ produced − sold`, hari tutup tanpa penjualan, angka ≥ 0, tanggal tidak di masa depan.
