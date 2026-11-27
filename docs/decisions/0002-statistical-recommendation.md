# ADR 0002 — Rekomendasi statistik sebelum ML

**Konteks.** Penjual kecil biasanya punya 30–60 baris per menu; data bias karena stok habis, libur, dan catatan tak lengkap.

**Keputusan.** Mesin `stat-v1` (Go, deterministik):
- `cold_start` bila < 7 hari valid dalam 56 hari → tidak ada angka; penjual mengisi rencana manual.
- `statistical_weekday_median` bila ≥ 3 data hari-dalam-pekan yang sama (pakai ≤ 6 terbaru).
- `statistical_median` (≤ 14 data terbaru) sebagai fallback agregat.
- Hari tutup & `sold = null` dikeluarkan. Hari stok habis = batas bawah permintaan → dikeluarkan bila data lain cukup; bila tidak, dipakai dengan peringatan.
- `rekomendasi = clamp(round(median × (1 + buffer%)), 0, kapasitas)`.
- Snapshot (`method`, `model_version`, `rationale`) disimpan; keputusan penjual (setuju/ubah + alasan) tidak mengubah histori.
- Backtest walk-forward dibandingkan baseline "hari terakhir" dan "rata-rata 7 hari" (MAE, WAPE, bias).

**Lanjutan.** Diperluas oleh [ADR 0006](0006-trend-correction-and-no-input-days.md) (`stat-v2`: koreksi tren + hari tanpa input = libur).

**Konsekuensi.** Dapat dijelaskan, tanpa GPU/Python. ML (CatBoost) baru dipertimbangkan pasca-lomba dan hanya bila mengalahkan baseline pada data unseen.
