# Product Requirements Document (PRD) — SajiTepat

> **Status:** v1.2 — disepakati & diimplementasikan (MVP P0 + Smart Ledger Scan P1)  
> **Tanggal:** 25 November 2026 (revisi 26 November 2026)  
> **Kompetisi:** SEVENT X 2026 — Software Development  
> **Subtema utama:** SDG 12 — Responsible Consumption and Production  
> **Subtema pendukung:** SDG 2 — Zero Hunger (dampak potensial, bukan klaim hasil)  
> **Aktor sistem:** Penjual/pengelola usaha saja; tanpa pelanggan atau pre-order  
> **Kategori submission yang direkomendasikan:** **Mobile** (Flutter Android/APK); web Vue adalah aplikasi pendamping (CRUD penuh tanpa kamera), bukan karya kategori kedua  
> **Tim:** 4 orang — nama dan pembagian final ditetapkan kemudian

## 1. Ringkasan produk

**SajiTepat** membantu pengelola kantin dan katering kecil memutuskan *berapa porsi makanan perlu disiapkan*, mencatat hasil produksi dan penjualan, serta mengukur makanan yang terbuang. Pengguna dapat memasukkan riwayat melalui CSV, tabel manual, atau **Smart Ledger Scan** (foto buku catatan → ekstraksi Vision AI → koreksi manual → simpan). Seluruh fitur operasional hanya digunakan oleh penjual/pengelola; tidak ada akun, pemesanan, atau antarmuka pelanggan.

**Proposisi nilai:** mengubah catatan operasional yang tersebar menjadi rekomendasi produksi yang transparan, bisa dikoreksi, dan dievaluasi. Produk ini **bukan** kasir/POS penuh, marketplace surplus, atau chatbot generik.

**Hipotesis utama (belum terbukti):** bagi penjual yang saat ini mengandalkan perkiraan manual, pencatatan sederhana + rekomendasi berbasis riwayat penjualan dapat mengurangi selisih antara produksi dan permintaan tanpa meningkatkan kejadian kehabisan stok.

## 2. Masalah dan validasi

### 2.1 Masalah yang ditangani
1. Penjual menyiapkan makanan sebelum mengetahui permintaan aktual.
2. Pencatatan historis sering berada pada buku, bukan file terstruktur.
3. Mengetik ulang 30–60 hari penjualan per menu terlalu membebani pengguna.
4. Data penjualan tanpa konteks stok habis tidak sama dengan permintaan sebenarnya.
5. Penjual sulit membedakan porsi **tidak terjual**, **masih layak digunakan**, dan **benar-benar terbuang**.

### 2.2 Bukti yang diperlukan sebelum klaim dampak
- Wawancara 3–5 penjual; catat cara mereka merencanakan produksi, format pencatatan, serta keberatan memakai aplikasi.
- Validasi setidaknya satu buku/rekap nyata **dengan izin**, atau gunakan data sintetis yang ditandai jelas saat demo.
- Catat baseline manual dan rekomendasi pada periode yang sebanding; **jangan** mengklaim pengurangan waste tanpa pengamatan aktual.
- Ukur waktu input satu halaman: manual vs AI + koreksi.

### 2.3 Bukan bagian dari klaim awal
- Tidak menjamin penurunan pemborosan dengan persentase tertentu.
- Tidak mengklaim model ML lebih akurat daripada penjual sebelum pengujian.
- Tidak menganggap makanan tidak terjual otomatis dibuang.
- Tidak menganggap OCR dapat membaca semua tulisan tangan dengan benar.

## 3. Tujuan dan indikator

| ID | Tujuan | Metrik | Target kerja internal (bukan hasil) |
|---|---|---|---|
| O1 | Mempercepat digitalisasi buku | Median durasi per halaman: foto → data terverifikasi | Lebih cepat dari input manual pada set uji, jika memungkinkan |
| O2 | Menjaga keandalan data | Proporsi baris tersimpan yang sudah diverifikasi; jumlah duplikat | 100% baris scan harus disetujui; tidak ada duplikasi tak disengaja |
| O3 | Memberi saran produksi | MAE/WAPE pada backtest kronologis dibanding baseline | Model terpilih **tidak lebih buruk** dari baseline pada data validasi |
| O4 | Menjelaskan hasil operasional | Kelengkapan rekap produksi/terjual/terbuang | Seluruh nilai dilabeli benar dan konsisten |
| O5 | Membuktikan MVP fungsional | E2E: daftar → impor → rekomendasi → rekap → laporan | Alur demo berhasil tanpa intervensi database manual |
| O6 | Aksesibilitas operasional | Pengujian tampilan mobile, label input, pesan error | Alur inti dapat dijalankan di ponsel Android uji |

**Metrik prediksi:** MAE (porsi), WAPE bila denominator penjualan aktual > 0, bias (mean error), tingkat stockout, dan estimasi porsi waste aktual. MAPE dihindari jika terdapat penjualan nol. Perubahan waste wajib dibedakan dari perubahan sisa stok dan stockout.

## 4. Persona dan akses

**Keputusan produk:** hanya aktor penjual/pengelola. Sistem ini bukan aplikasi pemesanan makanan dan tidak membutuhkan pelanggan sebagai pengguna. Tidak ada pre-order pada MVP maupun roadmap produk yang disepakati saat ini.


| Persona | Kebutuhan utama | Hak akses |
|---|---|---|
| Pemilik/penjual | Input menu, data histori, rekomendasi, rekap | Hanya data `seller_id` miliknya |
| Staf penjual *(pasca-MVP)* | Catat rekap tanpa akses pengaturan sensitif | Hak terbatas pada toko tertentu |
| Admin operasional *(pasca-MVP)* | Bantuan dukungan & audit | Tidak melihat data penjual tanpa kewenangan eksplisit |

**Keputusan tenancy:** setiap akun penjual mempunyai satu toko pada MVP; setiap tabel bisnis memiliki `seller_id`/`store_id` dan API menerapkan isolasi di server (bukan sekadar filter frontend).

## 5. Ruang lingkup: prioritas yang tidak ambigu

### P0 — wajib untuk submission
- Autentikasi penjual dan isolasi data antar toko.
- CRUD menu, harga opsional, biaya bahan per porsi opsional.
- Input histori **manual** berbentuk tabel dan **CSV** dengan preview, mapping kolom, validasi, serta deteksi duplikat.
- Input rekap harian `produced`, `sold`, `wasted`, `stockout` dan catatan (angka yang tidak diketahui boleh `null`).
- Rekomendasi produksi deterministik berbasis histori valid; fallback saat cold-start; pengguna dapat override dengan alasan.
- Dashboard tren sederhana dan laporan selisih produksi/penjualan/waste, berlabel jelas.
- Flutter Android sebagai alur penjual utama dan Vue web dengan CRUD yang sama (menu, rekap, riwayat, impor CSV, rencana, laporan) kecuali foto scan, memakai API yang sama.
- API Go, PostgreSQL, error handling, tes alur kritis, deployment dan build APK.

### P1 — fitur unggulan jika P0 telah stabil
- **Smart Ledger Scan:** foto satu halaman → vision/OCR → ekstraksi terstruktur → layar review/edit → konfirmasi eksplisit → simpan.
- Ekspor CSV laporan dan perbandingan backtest prediksi dengan baseline sederhana.
- Template impor sederhana dan penyimpanan alias nama menu dari buku catatan.
- Evaluasi kualitas Smart Ledger Scan (akurasi field dan waktu koreksi) dengan sampel berizin.

### P2 — sesudah lomba
- Integrasi POS, Excel lanjutan, paste massal, multi-toko, staff roles, notifikasi, foto multi-halaman/batch OCR.
- Model CatBoost/LightGBM yang dilatih dari data nyata jika memiliki jumlah observasi dan variabilitas cukup.
- Perkiraan interval prediksi/ketidakpastian yang terkalibrasi.
- Offline-first, multi-platform iOS, inventori bahan dan resep, serta integrasi sistem kasir penjual yang telah ada.

**Aturan scope:** jika waktu sempit, kurangi cakupan Vue (kembali ke dashboard minimal) lebih dahulu daripada mengorbankan kualitas input, akuntansi porsi, validasi, dan fungsi rekomendasi. Vision AI boleh dipertahankan sebagai demonstrasi P1 terbatas; jangan mengunci operasi inti pada layanan AI.

## 6. User journey

### UJ-01 — Onboarding penjual baru
1. Daftar/login, buat toko (nama dan zona waktu `Asia/Jakarta`).
2. Tambah 1–3 menu aktif beserta satuan `porsi`.
3. Pilih `Saya punya CSV`, `Saya punya buku catatan`, `Isi manual`, atau `Mulai tanpa histori`.
4. Lakukan input atau lewati. Dashboard menunjukkan status kelengkapan data.
5. Buat rencana produksi pertama berdasarkan rekomendasi atau input manual jika cold-start.

### UJ-02 — CSV dan input manual
1. Penjual memilih menu/periode, unggah CSV atau mengisi grid tanggal/terjual/produksi/waste/stockout.
2. Pratinjau memetakan nama kolom dan menampilkan error per baris.
3. Baris duplikat menawarkan *skip/replace* dengan konfirmasi dan audit; tidak ada overwrite diam-diam.
4. Simpan hanya baris valid; nilai kosong tetap `null`, bukan `0`.

### UJ-03 — Smart Ledger Scan
1. Pilih toko dan foto halaman buku; aplikasi menyarankan pencahayaan & posisi kamera.
2. Backend mengirim file kepada adapter Vision AI; respons harus berbentuk struktur tervalidasi.
3. Review menampilkan gambar referensi, tiap baris hasil, lokasi/teks asli bila tersedia, serta status `needs_review`.
4. Penjual memperbaiki tanggal/menu/jumlah, memilih entri yang layak disimpan.
5. Konfirmasi eksplisit menyimpan draft menjadi riwayat. Jika AI gagal, gunakan manual/CSV.

### UJ-04 — Rencana produksi
1. Pilih tanggal produksi dan menu.
2. Mesin rekomendasi mengestimasi jumlah porsi untuk periode berikutnya dari riwayat penjualan yang valid, dengan penanda stok habis serta hari tutup.
3. Tampilkan rekomendasi, metode statistik, jumlah hari historis yang dipakai, kondisi stockout, dan peringatan kualitas data.
4. Penjual mengubah angka bila diperlukan; simpan rencana dan alasan override.
5. Saat tutup, penjual mencatat realisasi.

### UJ-05 — Rekap operasional
1. Input total jumlah diproduksi, terjual, dan terbuang untuk tiap menu per hari (tanpa input transaksi satu per satu).
2. Sistem menghitung `unsold = max(produced - sold, 0)` hanya bila keduanya tersedia, dan `remaining_non_wasted = produced - sold - wasted` untuk konsistensi porsi.
3. `wasted` tidak boleh melebihi sisa tidak terjual untuk model MVP, kecuali nanti ada model waste saat produksi yang dipisahkan.
4. Laporan menunjukkan tren, bukan klaim dampak kausal otomatis.

## 7. Functional requirements dan acceptance criteria

| ID | Requirement | Prioritas | Acceptance criteria |
|---|---|---|---|
| FR-01 | Registrasi, login, logout | P0 | Token/sesi aman; endpoint bisnis memvalidasi tenant |
| FR-02 | CRUD menu | P0 | Tidak dapat membaca/mengubah menu toko lain |
| FR-03 | Manual history grid | P0 | Input banyak hari; tanggal kosong dan negatif ditolak sesuai aturan; `null` didukung |
| FR-04 | Import CSV | P0 | Preview, mapping, row-level errors, duplikat, tidak menulis sebelum konfirmasi |
| FR-05 | Rekap produksi | P0 | Menolak `sold > produced` bila keduanya diketahui; error dapat dipahami |
| FR-06 | Rekomendasi | P0 | Menunjukkan metode, jumlah data, formula/rationale dan fallback; override tersimpan |
| FR-07 | Laporan | P0 | Terjual ≠ terbuang; tanggal & timezone konsisten; angka dapat direkonsiliasi |
| FR-08 | Vision scan | P1 | Output menjadi draft; tidak auto-commit; field ambigu `null`/ditandai |
| FR-09 | Tanpa aktor pelanggan | P0 | Tidak terdapat registrasi pelanggan, katalog publik, checkout, order, maupun alur pre-order |
| FR-10 | Audit/log | P0 | Catat actor dan waktu pada perubahan histori penting; rahasia tidak masuk log |
| FR-11 | Mobile APK | P0 | APK release dapat dipasang, login dan menjalankan alur inti |
| FR-12 | Web penjual | P0 | URL web aktif; login, dashboard, CRUD menu/rekap/riwayat, impor CSV, rencana memakai API yang sama; scan foto hanya di Android |

## 8. Aturan bisnis dan definisi data

- **Unit analisis utama:** `store_id + menu_id + business_date` (tanggal lokal toko).
- `produced`: porsi makanan selesai disiapkan untuk dijual hari itu.
- `sold`: porsi benar-benar terjual/terpenuhi (bukan hanya dipesan).
- `wasted`: porsi yang benar-benar dibuang; **bukan semua porsi tidak terjual**.
- `stockout`: penjualan dibatasi karena stok habis sebelum akhir jam jual (boolean/unknown).
- `unsold`: `produced - sold`, jika kedua nilai diketahui dan konsisten.
- Catatan kosong (`null`) = tidak diketahui; `0` = diketahui tidak ada.
- Impor historis yang hanya punya `sold` boleh diterima; fitur waste/stockout dan akurasi rekomendasi diberi tanda keterbatasan.
- Jangan mengubah nilai data historis saat pengguna melakukan override rekomendasi.
- Satu menu hanya memiliki satu rekap final per tanggal lokal toko (unique index); input rinci setiap transaksi tidak diwajibkan.
- Simpan mata uang dalam satuan integer IDR; jangan gunakan float untuk uang.
- Tidak ada akun atau data pribadi pelanggan dalam sistem; data operasional hanya milik penjual.

## 9. Mesin rekomendasi dan ML (keputusan arsitektur)

### 9.1 Prinsip
**Jangan memaksa model ML dari 30–60 baris per menu.** Data tersebut sering tidak cukup untuk model kompleks, dan berpotensi berat sebelah karena libur, stok habis, dan catatan tidak lengkap. Fokus fase awal adalah rekomendasi yang teruji, dapat dijelaskan, dan berjalan tanpa GPU.

### 9.2 Tiga mode model

| Mode | Kondisi | Implementasi | Cara ditampilkan |
|---|---|---|---|
| `cold_start` | Histori tidak memadai | Penjual mengisi rencana produksi manual; **jangan** menciptakan prediksi presisi dari histori kosong | "Butuh lebih banyak data; gunakan rencana manual" |
| `statistical` | Ada histori valid | Median/weighted moving average per menu dan, jika cukup sampel, per hari-dalam-pekan; fallback ke agregat | Tampilkan jendela data dan peringatan stockout |
| `ml` *(P2)* | Dataset memadai dan menang pada backtest | CatBoost/LightGBM regressor dengan lag dan fitur kalender; inference via Python internal service/worker | Aktif hanya jika lolos evaluasi; tetap tampilkan fallback |

### 9.3 Aturan estimasi awal
- Simpan history per menu dan tanggal yang benar; jangan membuat zero-fill untuk tanggal yang hilang.
- Exclude hari tutup; hari stockout adalah **lower bound** demand dan perlu ditandai; tidak otomatis diinterpretasikan sebagai permintaan aktual.
- Prediksi berbasis **total porsi terjual per menu/hari**, bukan transaksi pelanggan. Ketika terjadi stockout, jumlah terjual adalah batas bawah permintaan, bukan nilai permintaan pasti.
- `suggested_production = clamp(round(statistical_estimate + optional_configured_buffer), 0, production_capacity)` bila estimasi cukup andal dan kapasitas tersedia. Buffer bersifat eksplisit, bukan klaim optimal.
- Kunci output pada integer non-negatif dan kapasitas produksi jika tersedia; jelaskan jika dibatasi kapasitas.
- Aturan minimum observasi adalah **konfigurasi**, bukan janji akurasi (contoh awal: 7 hari valid untuk statistik total, 3 observasi per weekday untuk pola weekday). Jika tak tercapai, fallback.

### 9.4 Evaluasi ML setelah lomba
- Split kronologis train/validation/test atau walk-forward, **tidak random shuffle**.
- Baseline: last observed comparable day; moving median/mean; seasonal naive (weekday sejenis jika cukup data).
- Kandidat ML: CatBoost berbasis tabular, fitur `day_of_week`, `is_holiday` bila data libur tersedia, `lag_1/7/14`, rolling statistics, promo/event jika tercatat. Semua fitur harus tersedia saat prediksi untuk menghindari leakage.
- Metrik: MAE porsi, WAPE jika sah, bias, perbandingan jumlah stockout, dan waste.
- Rollout model ML hanya bila memperbaiki hasil pada data unseen dan tidak menaikkan stockout melampaui batas yang disepakati.
- Simpan `method`, `model_version`, `training_window`, `features_version`, `generated_at`, `suggested`, `override`, `actual` untuk audit.
- Jika Python ML service gagal, Go recommendation engine menggunakan statistik; **tidak** gagal total.

### 9.5 Arsitektur deployment ML
- **P0:** logika statistik di Go (`internal/recommendation`); tidak perlu Python runtime.
- **P1:** Vision AI adapter di Go (`internal/ledger/vision`), dijalankan di server saja. Provider utama **Antigravity CLI (`agy`) mode headless** (`-p --output-format json --json-schema --sandbox`) di folder sementara terisolasi; cadangan Gemini API; `mock` untuk tes. Bukan model prediksi permintaan. Lihat `docs/decisions/0003-agy-vision-provider.md`.
- **P2:** `services/ml` Python (FastAPI + pandas + CatBoost), hanya komponen internal dan opsional; API Go tetap satu-satunya pintu untuk klien.

## 10. AI pembacaan buku (Smart Ledger Scan)

### Input
- Gambar JPEG/PNG maksimal 1 halaman per request; ukuran maksimum dikonfigurasi (contoh 10 MB).
- Penjual memilih menu/toko jika buku tidak memuat nama menu atau menulis singkatan yang ambigu.
- Foto buku merupakan data sensitif bisnis: kirim via TLS, jangan log gambar/base64, terapkan kebijakan retensi.

### Output kontrak (konseptual)
```json
{
  "scan_id": "uuid",
  "status": "needs_review",
  "rows": [
    {
      "business_date": "2026-11-01",
      "raw_text": "1/11 NG 45",
      "menu_name": "Nasi Goreng",
      "sold": 45,
      "produced": null,
      "wasted": null,
      "needs_review": true,
      "issues": ["menu_alias_requires_confirmation"]
    }
  ]
}
```

### Kendala mutlak
- AI **tidak boleh** mengarang angka, tanggal, atau menafsirkan omzet sebagai porsi tanpa aturan/verifikasi yang jelas.
- Field ambigu menjadi `null` dan `needs_review`.
- Schema JSON divalidasi ulang di backend; model-generated JSON bukan trusted input.
- Periksa ID toko, tanggal, numeric bounds, menu alias, duplikasi sebelum menulis.
- Pengguna melihat dan menyetujui baris yang akan disimpan; simpan log koreksi untuk evaluasi kualitas.
- Provider AI dapat diganti dan dinonaktifkan lewat feature flag; manual/CSV selalu tersedia.

### Evaluasi Smart Ledger Scan
- Buat set evaluasi dengan variasi catatan yang memang diizinkan untuk diuji.
- Ukur character/field accuracy, exact-match tanggal/menu/jumlah, tingkat baris butuh koreksi, waktu end-to-end manual vs scan.
- Laporkan jumlah sampel dan keterbatasannya; jangan menyimpulkan akurasi populasi dari beberapa foto demo.

## 11. Arsitektur sistem

```mermaid
flowchart LR
  F[Flutter Android - Penjual] --> G[Go REST API]
  V[Vue Web - Penjual] --> G
  G --> P[(PostgreSQL)]
  G --> R[Go Recommendation Engine]
  G --> O[Vision Adapter P1]
  O --> X[agy CLI / Gemini]
  G -. P2 only .-> M[Python ML Service]
```

**Pilihan utama:** modular monolith Go, PostgreSQL, satu API versioned `/api/v1`, satu sumber otoritas business rules. Tidak menggunakan microservices/queue kompleks untuk MVP.

### Paket dan komponen teknis
- Backend: Go (modular monolith), Gin atau `net/http` + router; `pgx`/`sqlc` atau query eksplisit; migrasi SQL.
- Database: PostgreSQL; unique constraints, indeks `store_id/menu_id/business_date`, transaksi untuk import commit.
- Mobile: Flutter + Dart, state management sederhana (Riverpod), HTTP client, camera/image picker, secure storage.
- Web: Vue 3 + TypeScript + Vite, Vue Router, Pinia, form validation.
- ML pasca-MVP: Python + pandas + scikit-learn metrics + CatBoost.
- Deployment: satu layanan API dan Postgres; web statis; Android APK release; provider vision lewat env server.

## 12. Desain data konseptual

| Entity | Kolom inti | Catatan |
|---|---|---|
| `users` | id, email, password_hash, created_at | Tidak simpan plain password |
| `stores` | id, owner_user_id, name, timezone | Tenant |
| `menus` | id, store_id, name, price_idr, cost_per_portion_idr, active | Unik nama dalam toko sesuai aturan |
| `daily_records` | id, store_id, menu_id, business_date, produced, sold, wasted, stockout, note, source | Unique(store, menu, date), nullable counts |
| `imports` | id, store_id, type, status, created_by, created_at | Staging + audit |
| `import_rows` | id, import_id, row_number, parsed_json, errors_json, reviewed | Tidak langsung menjadi records |
| `ledger_scans` | id, store_id, image_object_key, provider, status, created_at, expires_at | Retensi foto terbatas |
| `recommendations` | id, store_id, menu_id, target_date, method, predicted, recommended, overridden, rationale_json | Snapshot reproducible |
| `audit_events` | id, store_id, actor_user_id, type, metadata, created_at | Hindari PII/secret dalam metadata |

Catatan: `sold` adalah agregat harian per menu; tidak ada tabel pesanan pelanggan. Identitas sumber (`manual`, `csv`, `vision_confirmed`) disimpan untuk audit.

## 13. API kontrak awal (usulan, belum terimplementasi)

| Method | Endpoint | Kegunaan |
|---|---|---|
| POST | `/api/v1/auth/register` | Daftar |
| POST | `/api/v1/auth/login` | Login |
| GET/POST | `/api/v1/menus` | List/tambah menu |
| PATCH/DELETE | `/api/v1/menus/:id` | Edit/nonaktifkan menu |
| GET/PUT | `/api/v1/daily-records` | Query/upsert rekap dengan validasi |
| POST | `/api/v1/imports/csv/preview` | Validasi & staging CSV |
| POST | `/api/v1/imports/:id/commit` | Simpan baris disetujui |
| POST | `/api/v1/ledger-scans` | Upload & proses satu foto (P1) |
| GET | `/api/v1/ledger-scans/:id` | Hasil scan untuk review (P1) |
| POST | `/api/v1/ledger-scans/:id/confirm` | Simpan hasil review (P1) |
| GET | `/api/v1/recommendations?date=...` | Daftar rekomendasi menu |
| POST | `/api/v1/recommendations/:id/override` | Simpan keputusan penjual |
| GET | `/api/v1/reports/summary?from=...&to=...` | Ringkasan dashboard |
| GET | `/healthz` | Liveness |

Gunakan HTTP status konsisten (400/401/403/404/409/422/429/500) dan struktur error `{ "code": "VALIDATION_ERROR", "message": "...", "fields": {...} }`. Kontrak rinci didefinisikan dengan OpenAPI ketika implementasi dimulai.

## 14. Non-functional requirements

- **Keamanan:** password Argon2id/bcrypt, TLS, JWT/session yang aman, rate limit login dan OCR, server-side authorization tiap record, CORS allowlist, sanitasi upload, ukuran file terbatas, secret di env, tidak commit `.env`.
- **Privasi:** penjual menyetujui unggahan foto ke provider pihak ketiga; batasi retensi dan akses file; hapus foto sesuai kebijakan; jangan gunakan data nyata tanpa izin.
- **Kinerja:** target internal p95 endpoint CRUD < 500 ms pada dataset demo lokal, tidak termasuk provider Vision AI. Belum merupakan hasil benchmark.
- **Reliabilitas:** retry terkontrol untuk provider, idempotent import commit; graceful fallback manual ketika vision tidak tersedia.
- **Aksesibilitas:** ukuran tombol ramah sentuh, label jelas, error inline, warna bukan satu-satunya indikator, teks dapat diperbesar, kontras cukup.
- **Observabilitas:** structured logs dengan request ID, metrics error dan latency; tanpa gambar/PII.
- **Backup:** dump database reguler di lingkungan demo dan prosedur restore diuji.

## 15. Test plan

| Lapisan | Pengujian minimal |
|---|---|
| Unit Go | Validasi porsi, `null` vs nol, formula rekomendasi, stockout, rounding, timezone |
| Integration API | Login, isolasi tenant, CSV preview/commit, duplikat, race/idempotency |
| Vision | Tidak valid JSON, baris ambigu, tanggal salah, duplikat, provider timeout, koreksi manual |
| Flutter | Input historis, capture/upload, review, empty state, error network |
| Vue | Login, dashboard, navigasi dan responsive layout |
| E2E | Registrasi → menu → input histori → rekomendasi → override → rekap → laporan |
| ML offline *(P2)* | Walk-forward, no leakage, baseline comparison, laporan metrik per menu |
| Release | Install APK, environment URL production, HTTPS, link web aktif dan GitHub publik |

## 16. Risiko dan mitigasi

| Risiko | Dampak | Mitigasi |
|---|---|---|
| Data sejarah tidak tersedia | Rekomendasi tidak andal | Mode cold start, input sedikit demi sedikit |
| Banyak data manual/OCR salah | Prediksi bias | Preview + koreksi + validasi + provenance |
| Penjual selalu stockout | Penjualan underestimate demand | Flag stockout, peringatan, hindari klaim demand tepat |
| ML overfit 30–60 hari | Rekomendasi buruk | Baseline statistik dulu; evaluasi kronologis |
| Provider vision mahal/tidak tersedia | Scan gagal | Feature flag + fallback manual/CSV + limit request |
| Dua frontend terlalu luas | MVP tidak selesai | Prioritaskan Flutter, Vue dashboard minimal |
| Input rekap harian terlalu membebani penjual | Histori tidak bertambah | Sediakan input ringkas per menu/hari, opsi CSV, dan scan yang diverifikasi |
| Data lintas penjual bocor | Masalah keamanan | Server-side tenant-scoped queries dan tes otorisasi |
| Karya dianggap pernah dipublikasikan | Risiko diskualifikasi | Repo dan implementasi baru; dokumentasikan orisinalitas |

## 17. Timeline implementasi berdasarkan deadline lomba

> **Per 25 November 2026, submission 30 November 2026.** Ini adalah timebox agresif untuk 4 orang; P1 hanya dipertahankan jika P0 sudah berjalan.

| Tanggal | Target |
|---|---|
| 25 Nov | Finalkan PRD, wireframe, schema, repo, owner tugas, data demo yang ditandai sintetis |
| 26 Nov | Go auth/menu/records/import, PostgreSQL migrations; Flutter onboarding & basic forms |
| 27 Nov | Recommendation engine dan laporan; Vue login/dashboard minimal; integrasi Flutter |
| 28 Nov | End-to-end test, deploy API/web, build APK; **P1 Vision scan** hanya jika P0 stabil |
| 29 Nov | Uji dengan pengguna bila mungkin, hardening, proposal sesuai template, video demo < 5 menit |
| 30 Nov | Submission dan verifikasi file/link (jangan merencanakan feature baru) |

**Pembagian paralel (4 orang):** A backend + DB; B Flutter; C Vue + UX; D rekomendasi + integrasi + AI adapter/test. Semua wajib meninjau PR dan memberi masukan proposal. Peran dapat disesuaikan skill tim.

## 18. Aturan SEVENT X yang memengaruhi keputusan produk

Berdasarkan *SEVENT X — Software Development Rulebook*, hlm. 3–4, 6, 9, 12–16:
- Tim 3–5 orang dari institusi yang sama, termasuk D3 aktif.
- Pilih **satu kategori kompetisi**. Usulan ini dikirim di kategori **Mobile** dengan APK Flutter; dashboard Vue adalah komponen pendukung dari satu produk, bukan submission kategori Website terpisah. Jika panitia menafsirkan lain, konfirmasi sebelum submission.
- Karya orisinal, belum pernah dibuat dan dipublikasikan sebelumnya; jangan gunakan ulang proyek lama sebagai karya ini.
- Persyaratan kategori mobile: APK, repo GitHub publik dan aktif, proposal dengan template resmi maks. 25 halaman (di luar cover/daftar pustaka/lampiran), surat orisinalitas, video YouTube maks. 5 menit; `.ipa` opsional.
- Penyisihan: kesesuaian tema 25%, fungsionalitas/kode/deployment 30%, inovasi 20%, urgensi 15%, UI/UX 10%.
- Jadwal tercantum: pendaftaran/submission 1–30 November; penilaian 1–4 Desember; final 10 Desember.

## 19. Definition of Done — MVP

- [ ] Seorang penjual dapat daftar, tambah menu, dan mengisi data tanpa bantuan developer.
- [ ] Dua toko tidak bisa mengakses atau mengubah data satu sama lain.
- [ ] CSV dan input manual memvalidasi data sebelum tersimpan.
- [ ] Riwayat yang hilang tidak diubah menjadi nol.
- [ ] Rekomendasi mempunyai dasar/peringatan; cold start tidak menghasilkan angka palsu.
- [ ] Penjual dapat menyimpan override dan rekap produksi aktual.
- [ ] Dashboard membedakan tidak terjual vs terbuang.
- [ ] Alur kritis mempunyai tes otomatis dan demo live.
- [ ] APK release terpasang di perangkat uji; backend reachable dan web pendamping aktif.
- [ ] Proposal, surat orisinalitas, repositori publik, video demo, dan data demo siap.

## 20. Pertanyaan terbuka untuk disepakati tim

1. Apakah ada mitra kantin/katering yang bersedia berbagi data dengan persetujuan? *(Belum; demo memakai data simulasi berlabel.)*
2. Apakah penjual lebih mudah merekap per menu di akhir hari atau mengimpor data dari catatan yang sudah tersedia? *(Keduanya disediakan; perlu uji pengguna.)*
3. Model akun: satu toko/satu pemilik untuk lomba, kemudian multi-staff? *(Diputuskan: satu toko/satu pemilik untuk lomba.)*
4. Provider Vision AI apa yang tersedia? *(Diputuskan: Antigravity CLI `agy`; uji awal ±35–45 detik/halaman, sampel kecil.)*
5. Apakah timeline memungkinkan Flutter dan Vue? *(Diputuskan: keduanya; Vue CRUD penuh tanpa kamera.)*
6. Siapa pemilik deployment, validasi data, dan verifikasi submission? *(Deployment: server Ubuntu tim + Vercel; lihat `docs/deployment.md`.)*

---

### Rujukan
- SEVENT X 2026, *Software Development Rulebook*, hlm. 3–4, 6, 9, 12–16 (file kompetisi yang disediakan tim).
- Go + Gin: https://go.dev/doc/tutorial/web-service-gin
- Flutter Android release: https://docs.flutter.dev/deployment/android
- Vue quick start: https://vuejs.org/guide/quick-start.html
- CatBoost documentation: https://catboost.ai/docs/

> Dokumen ini adalah spesifikasi **target**, bukan klaim bahwa sistem telah dibangun atau diuji.
