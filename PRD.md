# Product Requirements Document (PRD) — SajiTepat

> **Status:** v1.3 — disepakati & diimplementasikan penuh (MVP P0 + P1 + penyempurnaan pra-submission)  
> **Tanggal:** 25 November 2026 (revisi akhir 30 November 2026)  
> **Kompetisi:** SEVENT X 2026 — Software Development  
> **Subtema utama:** SDG 12 — Responsible Consumption and Production  
> **Subtema pendukung:** SDG 2 — Zero Hunger (dampak potensial, bukan klaim hasil)  
> **Aktor sistem:** Penjual/pengelola usaha saja; tanpa pelanggan atau pre-order  
> **Kategori submission yang direkomendasikan:** **Mobile** (Flutter Android/APK); web Vue adalah aplikasi pendamping dengan fitur lengkap setara mobile, bukan karya kategori kedua  
> **Tim:** 4 orang — nama dan pembagian final ditetapkan kemudian

## 1. Ringkasan produk

**SajiTepat** membantu pengelola kantin dan katering kecil memutuskan *berapa porsi makanan perlu disiapkan*, mencatat hasil produksi dan penjualan, serta mengukur makanan yang terbuang. Pengguna dapat memasukkan riwayat melalui **Excel (`.xlsx`) / CSV** berbantuan AI, tabel manual, atau **Smart Ledger Scan** (foto buku catatan multi-halaman → ekstraksi **Gemini 4 Hydrogen** → koreksi manual → simpan). Seluruh fitur operasional hanya digunakan oleh penjual/pengelola; tidak ada akun, pemesanan, atau antarmuka pelanggan.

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
- Autentikasi penjual (email + kata sandi dengan verifikasi OTP Gmail, **Masuk/Daftar dengan Google**, serta **Tautkan/Putuskan akun Google** di Pengaturan) dan isolasi data antar toko.
- CRUD menu lengkap dengan **kategori menu** (bawaan *Makanan* & *Minuman*, dapat ditambah/ubah/hapus/urutkan), **foto menu & foto profil toko**, harga opsional, dan biaya bahan per porsi opsional.
- Input histori **manual** berbentuk tabel dan impor **Excel (`.xlsx`) / CSV** dengan template berbahasa Indonesia, pemetaan kolom otomatis berbantuan AI (**Gemini 4 Hydrogen**), preview, validasi per baris, pembuatan menu/kategori baru otomatis saat disetujui, serta deteksi duplikat.
- Input rekap harian `produced`, `sold`, `wasted`, `stockout` (*stok habis di hari itu*), hari libur (`is_closed`), dan catatan (angka yang tidak diketahui boleh `null`).
- Rekomendasi produksi statistik (`stat-v2`) berbasis histori valid, koreksi tren otomatis, fallback saat cold-start, buffer, kapasitas, uji mundur (*backtest*), dan override dengan alasan.
- Dashboard tren harian, donut chart **Komposisi** (*Produksi* & *Per menu*), daftar *Perlu perhatian* yang dapat digulir, dan rincian per menu (*Terjual*, *Masih layak*, *Terbuang*, *Biaya terbuang*).
- Flutter Android sebagai alur penjual utama dan Vue web dengan fitur penuh yang setara (termasuk *Smart Ledger Scan*, CRUD menu/kategori/foto, rekap, riwayat, impor Excel/CSV, rencana, laporan, dan halaman publik `/privasi`), memakai satu API `/api/v1` yang sama.
- API Go, PostgreSQL 17, error handling berbahasa Indonesia, tes alur kritis, deployment Docker + Nginx, dan build APK.

### P1 — fitur unggulan jika P0 telah stabil
- **Smart Ledger Scan:** unggah 1–10 foto halaman buku sekaligus → **Gemini 4 Hydrogen** membaca & memetakan baris + menyarankan menu/kategori baru → layar review/edit berdampingan dengan gambar → konfirmasi eksplisit → simpan.
- Ekspor laporan **Excel (`.xlsx`)** dan **CSV**, serta perbandingan backtest prediksi dengan baseline sederhana.
- Template impor `.xlsx` / `.csv` berbahasa Indonesia dan penyimpanan alias nama menu dari buku catatan.
- Evaluasi kualitas Smart Ledger Scan (akurasi field dan waktu koreksi) dengan sampel berizin.

### P2 — sesudah lomba
- Integrasi POS, paste massal, multi-toko, staff roles, dan notifikasi pengingat.
- Model CatBoost/LightGBM yang dilatih dari data nyata jika memiliki jumlah observasi dan variabilitas cukup.
- Perkiraan interval prediksi/ketidakpastian yang terkalibrasi.
- Offline-first, multi-platform iOS, inventori bahan dan resep, serta integrasi sistem kasir penjual yang telah ada.

**Aturan scope:** jika waktu sempit, kurangi cakupan Vue (kembali ke dashboard minimal) lebih dahulu daripada mengorbankan kualitas input, akuntansi porsi, validasi, dan fungsi rekomendasi. Vision AI boleh dipertahankan sebagai demonstrasi P1 terbatas; jangan mengunci operasi inti pada layanan AI.

## 6. User journey

### UJ-01 — Onboarding penjual baru
1. Daftar/login (via **Google** atau **email + kata sandi + OTP Gmail**), lalu atur profil toko (nama usaha, foto toko opsional, dan zona waktu WIB/WITA/WIT).
2. Tambah 1–3 menu aktif beserta kategori (*Makanan*/*Minuman*/kustom) dan foto opsional.
3. Pilih `Impor Excel / CSV`, `Scan buku catatan`, `Isi manual`, atau `Mulai tanpa histori`.
4. Lakukan input atau lewati. Dashboard menunjukkan status kelengkapan data.
5. Buat rencana produksi pertama berdasarkan rekomendasi atau input manual jika cold-start.

### UJ-02 — Impor Excel / CSV dan input manual
1. Penjual memilih unggah file **Excel (`.xlsx`) / CSV** (memakai file pribadi atau **template berbahasa Indonesia** dari aplikasi) atau mengisi tabel manual.
2. Backend memetakan kolom secara otomatis lewat alias bahasa Indonesia/Inggris dan **Gemini 4 Hydrogen** bila judul kolom bebas, serta menyarankan kategori untuk menu baru.
3. Pratinjau menampilkan hasil pemetaan, error per baris, dan opsi *skip/replace* untuk baris duplikat; tidak ada overwrite diam-diam.
4. Simpan hanya baris valid; nilai kosong tetap `null`, bukan `0`.

### UJ-03 — Smart Ledger Scan
1. Pilih toko dan foto/unggah **1–10 halaman** buku catatan (tersedia di **Android & Web**).
2. Backend mengirim gambar ke **Gemini 4 Hydrogen** dengan validasi skema JSON ketat; menu belum terdaftar otomatis dikenali sebagai kandidat menu baru beserta saran kategori.
3. Review menampilkan gambar referensi per halaman, tiap baris hasil, lokasi/teks asli, serta status `needs_review`.
4. Penjual memperbaiki tanggal/menu/jumlah dan menyetujui entri yang layak disimpan.
5. Konfirmasi eksplisit menyimpan draft menjadi riwayat (dan membuat menu/kategori baru jika disetujui). Jika AI gagal, gunakan manual atau Excel/CSV.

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
| FR-01 | Registrasi, login, tautan Google, logout | P0 | OTP Gmail, Google OAuth, tautkan/lepas Google di Pengaturan, buat/ubah sandi, isolasi tenant |
| FR-02 | CRUD menu, kategori, & foto | P0 | Kategori bawaan & kustom, foto menu/toko, alias catatan; tidak dapat membaca/mengubah toko lain |
| FR-03 | Manual history grid | P0 | Input banyak hari; tanggal kosong dan negatif ditolak sesuai aturan; `null` didukung |
| FR-04 | Impor Excel / CSV & AI mapping | P0 | Dukung `.xlsx` & `.csv`, template Indonesia, AI **Gemini 4 Hydrogen** mapping, preview, duplikat, auto-menu |
| FR-05 | Rekap produksi | P0 | Menolak `sold > produced` bila keduanya diketahui; error mudah dipahami |
| FR-06 | Rekomendasi | P0 | `stat-v2` (weekday/median + koreksi tren), formula ramah awam, backtest, fallback & override tersimpan |
| FR-07 | Laporan & ekspor | P0 | Terjual ≠ masih layak ≠ terbuang; donut komposisi, tanggal & timezone konsisten; ekspor `.xlsx` & `.csv` |
| FR-08 | Vision scan (Gemini 4 Hydrogen) | P1 | 1–10 foto/batch di Android & Web; output menjadi draft; tidak auto-commit; field ambigu `null`/ditandai |
| FR-09 | Tanpa aktor pelanggan | P0 | Tidak terdapat registrasi pelanggan, katalog publik, checkout, order, maupun alur pre-order |
| FR-10 | Audit/log | P0 | Catat actor dan waktu pada perubahan histori penting & auth Google; rahasia tidak masuk log |
| FR-11 | Mobile APK | P0 | APK release dapat dipasang, login Google/email, toolbar filter 1 baris, dan menjalankan alur inti |
| FR-12 | Web penjual | P0 | Web aktif (termasuk `/privasi`); login Google/email, dashboard, CRUD menu/foto, rekap, riwayat, impor `.xlsx`/`.csv`, scan buku, rencana |

## 8. Aturan bisnis dan definisi data

- **Unit analisis utama:** `store_id + menu_id + business_date` (tanggal lokal toko).
- `produced`: porsi makanan selesai disiapkan untuk dijual hari itu.
- `sold`: porsi benar-benar terjual/terpenuhi (bukan hanya dipesan).
- `wasted`: porsi yang benar-benar dibuang; **bukan semua porsi tidak terjual**.
- `stockout`: stok menu **habis di hari itu** (boolean/unknown).
- `unsold`: `produced - sold`, dan **masih layak** = `max(unsold - wasted, 0)` jika kedua nilai diketahui dan konsisten.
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

### 9.5 Arsitektur deployment AI & ML
- **P0:** logika statistik di Go (`internal/recommendation`); tidak perlu Python runtime.
- **P1:** Vision & Text AI adapter di Go (`internal/ledger/vision` dan `internal/ai`), dijalankan di server saja menggunakan **Gemini 4 Hydrogen** (dengan cadangan Gemini API dan `mock` untuk tes). Dipakai untuk *Smart Ledger Scan*, pemetaan kolom Excel/CSV, dan saran kategori menu — bukan model prediksi permintaan.
- **P2:** `services/ml` Python (FastAPI + pandas + CatBoost), hanya komponen internal dan opsional; API Go tetap satu-satunya pintu untuk klien.

## 10. AI pembacaan buku (Smart Ledger Scan)

### Input
- Gambar JPEG/PNG/WEBP **1 hingga 10 halaman** per request; ukuran maksimum dikonfigurasi (default 10 MB/foto).
- Penjual dapat meninjau atau membuat menu & kategori baru langsung dari hasil scan jika ada menu yang belum terdaftar atau tertulis sebagai alias/singkatan.
- Foto buku merupakan data sensitif bisnis: kirim via TLS, jangan log gambar/base64, terapkan kebijakan retensi (default 7 hari).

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
  G --> P[(PostgreSQL 17)]
  G --> R[Go Recommendation Engine]
  G --> O[AI Adapter P1]
  O --> X[Gemini 4 Hydrogen]
  G -. P2 only .-> M[Python ML Service]
```

**Pilihan utama:** modular monolith Go, PostgreSQL 17, satu API versioned `/api/v1`, satu sumber otoritas business rules. Tidak menggunakan microservices/queue kompleks untuk MVP.

### Paket dan komponen teknis
- Backend: Go `1.26` + Gin `v1.12.0` (modular monolith), `pgx/v5`, `excelize/v2`, migrasi SQL tertanam (`0001`–`0009`).
- Database: PostgreSQL `17`; unique constraints, indeks `store_id/menu_id/business_date`, transaksi untuk import commit & auth Google.
- Mobile: Flutter `3.38.3` + Dart `3.11.0`, Riverpod, `go_router`, `google_sign_in`, `fl_chart`, camera/image picker, secure storage.
- Web: Vue `3.5` + TypeScript `6.0` + Vite `8`, Vue Router, Pinia, Chart.js, Google Identity Services.
- ML pasca-MVP: Python + pandas + scikit-learn metrics + CatBoost.
- Deployment: Docker & Docker Compose di server Ubuntu (API Go + PostgreSQL 17 + Nginx `1.27-alpine` + backup otomatis); Android APK release.

## 12. Desain data konseptual

| Entity | Kolom inti | Catatan |
|---|---|---|
| `users` | id, email, name, password_hash *(nullable)*, google_sub *(unik)*, google_email, created_at | Mendukung login OTP/sandi & Google |
| `stores` | id, owner_user_id, name, timezone, buffer_percent, onboarding_done, photo | Tenant + foto profil toko |
| `menu_categories` | id, store_id, name, sort_order | Bawaan Makanan/Minuman + kustom |
| `menus` | id, store_id, category_id, name, price_idr, cost_per_portion_idr, capacity, photo, active | Unik nama dalam toko + foto menu |
| `daily_records` | id, store_id, menu_id, business_date, produced, sold, wasted, stockout, is_closed, note, source | Unique(store, menu, date), nullable counts |
| `imports` | id, store_id, type, status, created_by, created_at | Staging Excel/CSV + audit |
| `import_rows` | id, import_id, row_number, parsed_json, errors_json, reviewed | Tidak langsung menjadi records |
| `ledger_scans` | id, store_id, image_object_key, page_count, provider, status, created_at, expires_at | Multi-halaman, retensi foto terbatas |
| `recommendations` | id, store_id, menu_id, target_date, method, predicted, recommended, overridden, rationale_json | Snapshot reproducible |
| `audit_events` | id, store_id, actor_user_id, type, metadata, created_at | Hindari PII/secret dalam metadata |

Catatan: `sold` adalah agregat harian per menu; tidak ada tabel pesanan pelanggan. Identitas sumber (`manual`, `csv`, `vision_confirmed`) disimpan untuk audit.

## 13. API kontrak terimplementasi (`/api/v1`)

| Method | Endpoint | Kegunaan |
|---|---|---|
| POST | `/api/v1/auth/register/otp` · `/auth/register` · `/auth/login` · `/auth/logout` | Daftar (OTP), masuk, keluar |
| POST / DELETE | `/api/v1/auth/google` · `/auth/google/link` | Masuk/daftar Google & tautkan/lepas akun |
| POST | `/api/v1/auth/password` · `GET/PATCH /api/v1/me` | Buat/ubah sandi & profil pemilik |
| GET/PATCH/PUT/DELETE | `/api/v1/store` · `/api/v1/store/photo` | Pengaturan & foto profil toko |
| GET/POST/PATCH/DELETE | `/api/v1/menus` · `/menus/:id/photo` · `/menus/:id/aliases` | Menu, foto menu, & alias |
| GET/POST/PATCH/PUT/DELETE | `/api/v1/menu-categories` | Kategori menu & urutan |
| GET/PUT/DELETE | `/api/v1/daily-records` | Query/upsert rekap dengan validasi |
| GET/POST | `/api/v1/imports/csv/template` · `/imports/csv/preview` · `/imports/:id/commit` | Template, preview AI, & commit Excel/CSV |
| GET/POST/DELETE | `/api/v1/ledger-scans` · `/ledger-scans/:id` · `/ledger-scans/:id/confirm` | Smart Ledger Scan multi-halaman (P1) |
| GET/POST | `/api/v1/recommendations` · `/backtest` · `/:id/override` · `/:id/reset` | Rekomendasi `stat-v2`, backtest, & override |
| GET | `/api/v1/reports/summary` · `/reports/export.csv` · `/reports/export.xlsx` | Ringkasan dashboard & ekspor laporan |
| GET | `/healthz` | Liveness & kesiapan layanan |

Gunakan HTTP status konsisten (400/401/403/404/409/422/429/500) dan struktur error `{ "code": "VALIDATION_ERROR", "message": "...", "fields": {...} }`. Kontrak rinci didefinisikan di `packages/api-contract/openapi.yaml`.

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

- [x] Seorang penjual dapat daftar (via Google atau email + OTP), tambah menu & kategori, dan mengisi data tanpa bantuan developer.
- [x] Dua toko tidak bisa mengakses atau mengubah data satu sama lain (teruji integration test).
- [x] Impor Excel/CSV (dengan template Indonesia & AI mapping) serta input manual memvalidasi data sebelum tersimpan.
- [x] Riwayat yang hilang tidak diubah menjadi nol.
- [x] Rekomendasi (`stat-v2`) mempunyai dasar/peringatan ramah awam; cold start tidak menghasilkan angka palsu.
- [x] Penjual dapat menyimpan override dan rekap produksi aktual.
- [x] Dashboard membedakan terjual, masih layak, dan terbuang (termasuk donut komposisi & ekspor `.xlsx`/`.csv`).
- [x] Alur kritis mempunyai tes otomatis Go, Vue, dan Flutter.
- [x] APK release & build web tersedia serta backend siap dijalankan via Docker Compose.
- [ ] Proposal, surat orisinalitas, video demo, dan uji lapangan bersama mitra kantin difinalkan.

## 20. Keputusan & status terkini

1. Apakah ada mitra kantin/katering yang bersedia berbagi data dengan persetujuan? *(Belum; demo memakai data simulasi berlabel jelas.)*
2. Apakah penjual lebih mudah merekap per menu di akhir hari atau mengimpor data dari catatan yang sudah tersedia? *(Keduanya disediakan: rekap harian, impor Excel/CSV berbantuan AI, dan Smart Ledger Scan 1–10 halaman.)*
3. Model akun: satu toko/satu pemilik untuk lomba, kemudian multi-staff? *(Diputuskan: satu toko/satu pemilik untuk lomba, mendukung masuk via OTP email, kata sandi, maupun Google OAuth & tautan akun Google.)*
4. Provider AI apa yang dipakai? *(Diputuskan: **Gemini 4 Hydrogen** melalui adapter AI di server backend.)*
5. Apakah cakupan web & mobile dibedakan? *(Diputuskan: Flutter Mobile menjadi submission utama, sedangkan Vue Web menyediakan seluruh fitur CRUD, impor Excel/CSV, hingga Smart Ledger Scan dengan API yang sama.)*
6. Siapa pemilik deployment dan verifikasi submission? *(Deployment: Docker Compose di server Ubuntu tim; lihat `docs/deployment.md`.)*

---

### Rujukan
- SEVENT X 2026, *Software Development Rulebook*, hlm. 3–4, 6, 9, 12–16 (file kompetisi yang disediakan tim).
- Go + Gin: https://go.dev/doc/tutorial/web-service-gin
- Flutter Android release: https://docs.flutter.dev/deployment/android
- Vue quick start: https://vuejs.org/guide/quick-start.html
- CatBoost documentation: https://catboost.ai/docs/

> Dokumen ini mencerminkan kondisi implementasi SajiTepat per 30 November 2026 (seluruh fitur P0 dan P1 telah dibangun dan teruji secara otomatis; dampak pengurangan waste di lapangan belum diuji secara empiris).
