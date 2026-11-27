# ADR 0006 — Koreksi tren (`stat-v2`) & hari tanpa input dianggap libur

**Konteks.** `stat-v1` memakai median ≤ 6 hari yang sama (mis. 6 Senin terakhir). Median sengaja tahan terhadap satu hari aneh, tetapi bila penjualan turun/naik **secara konsisten** (mis. turun 40% sejak minggu ke-10), median baru berubah setelah ±3–4 minggu. Selama itu penjual terus memasak berlebih (atau kurang).

**Keputusan 1 — koreksi tren (`stat-v2`).**
- Estimasi dasar tetap `stat-v1` (median hari yang sama / median agregat).
- Indeks hari: seberapa ramai tiap hari dibanding hari di sekitarnya (jendela ±3 hari, median ≤ 6 kemunculan). Karena relatif terhadap tetangga dekat, indeks tidak ikut bergeser saat level penjualan keseluruhan berubah.
- Faktor tren = median dari `terjual ÷ normal` pada **5 hari kerja terakhir** (dalam 14 hari kalender), dengan `normal = (estimasi dasar ÷ indeks target) × indeks hari itu`.
- Bila |faktor − 1| ≥ **15%**, estimasi = dasar × faktor (dibatasi 0,4–1,6 dengan peringatan); di bawah itu dianggap naik-turun biasa dan estimasi = `stat-v1` persis.
- Karena estimasi terkoreksi = indeks target × level terbaru, perubahan yang sama tidak dihitung dua kali saat median lama sedang "setengah berubah".
- Rationale menampilkan faktor, persen tren, dan 5 hari yang dibandingkan (`terjual/normal`).

**Bukti (simulasi backtest walk-forward, 30 seed × 56 hari, pola Jumat/Sabtu ramai):**

| Skenario | Noise 10%: v1 → v2 (MAE) | Noise 20%: v1 → v2 (MAE) |
|---|---|---|
| Stabil | 4,58 → 4,61 (+0,7%) | 9,14 → 9,69 (+6,0%) |
| Turun 40% mendadak | 10,69 → 4,48 (−58%) | 12,21 → 8,00 (−34%) |
| Naik 40% mendadak | 11,55 → 7,22 (−38%) | 15,14 → 13,24 (−13%) |
| Turun pelan | 8,27 → 5,39 (−35%) | 10,17 → 8,52 (−16%) |
| Sepi 1 minggu lalu pulih | 6,71 → 6,36 (−5%) | 10,76 → 10,68 (−1%) |

Ambang 15% dipilih dari sapuan 5/7 hari × 10/15/20%: rata-rata −19% error dengan kerugian terkecil pada data stabil. Pada data demo (stabil) v2 ≈ v1. Endpoint backtest kini menampilkan v2, v1, dan dua baseline.

**Keputusan 2 — hari tanpa input = libur.**
- Tanggal tanpa rekap sama sekali (sejak rekap pertama dalam jendela) dihitung sebagai libur (`no_input_days`, bagian dari `closed_days`) dan tidak dipakai — **bukan** dianggap 0 terjual (konsisten dengan ADR 0005).
- Status ini **tidak disimpan**: dihitung ulang setiap kali. Bila rekap kemarin baru diisi hari ini, kemarin otomatis menjadi hari kerja pada perhitungan berikutnya.
- Riwayat (mobile & web) menampilkan tanggal itu sebagai "Libur · tidak ada rekap" dengan tombol **Isi rekap**.

**Konsekuensi.** Tetap deterministik, dapat dijelaskan, tanpa ML. Tidak ada model yang bisa menebak penurunan yang belum terjadi: hari pertama-kedua setelah perubahan tetap meleset; koreksi berlaku setelah ±3 hari kerja konsisten. Penurunan yang bisa diantisipasi (libur sekolah, acara) tetap perlu input penjual (override dengan alasan).
