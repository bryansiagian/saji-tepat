# Architecture Decision Records

| ADR | Keputusan | Status |
|---|---|---|
| [0001](0001-modular-monolith-go.md) | Go modular monolith + PostgreSQL, satu API `/api/v1` | Diterima |
| [0002](0002-statistical-recommendation.md) | Rekomendasi statistik deterministik (median) sebelum ML | Diterima |
| [0003](0003-agy-vision-provider.md) | Antigravity CLI (`agy`) sebagai provider Smart Ledger Scan | Diterima |
| [0004](0004-single-actor-no-preorder.md) | Satu aktor (penjual), tanpa pre-order/pelanggan | Diterima |
| [0005](0005-null-vs-zero.md) | `null` = tidak diketahui, `0` = nol; tidak ada zero-fill | Diterima |
| [0006](0006-trend-correction-and-no-input-days.md) | Koreksi tren `stat-v2`; hari tanpa input = libur | Diterima |
