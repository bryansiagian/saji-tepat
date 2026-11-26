# ADR 0004 — Satu aktor, tanpa pre-order

**Konteks.** Draft PRD v1.0 memuat pre-order pelanggan; tim menyatakan itu kekeliruan.

**Keputusan.** Hanya penjual/pengelola yang memakai sistem. Tidak ada akun pelanggan, katalog publik, checkout,
pesanan, maupun pre-order (FR-09). Penjual mencatat rekap **total harian per menu**, bukan transaksi.
Web Vue memiliki fitur CRUD yang sama dengan mobile, kecuali pengambilan foto scan (khusus Android).

**Konsekuensi.** Tidak ada tabel `orders`; rekomendasi tidak perlu memisahkan pre-order vs walk-in.
