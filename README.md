# SajiTepat 🍽️

**Smart Food Production Planning & AI-Assisted Sales Ledger Digitization**  
*Rencanakan porsi dengan data, bukan sekadar perkiraan.*

> 🚧 **Status proyek: MVP terimplementasi, belum diuji pengguna nyata.** Fitur P0 dan Smart Ledger Scan (P1) sudah dibangun dan lolos tes otomatis; dampak terhadap pengurangan waste **belum** diukur di lapangan. Data demo adalah **simulasi**.  
> Kompetisi: **SEVENT X 2026 — Software Development**  
> Subtema utama: **SDG 12 — Responsible Consumption and Production**  
> Kategori submission yang direncanakan: **Mobile (Android/Flutter)**. Vue adalah aplikasi web pendamping dari produk yang sama.

## Tentang SajiTepat

**Aktor tunggal produk: penjual/pengelola usaha.** Pelanggan tidak memakai aplikasi ini; tidak ada fitur pre-order, order, checkout, pembayaran, maupun akun pelanggan. Penjual mencatat **rekap total harian** (bukan transaksi per pelanggan).

SajiTepat membantu pengelola kantin dan usaha katering kecil memperkirakan jumlah porsi yang perlu disiapkan, memasukkan riwayat penjualan dari berbagai format, serta membandingkan hasil produksi, penjualan, sisa, dan makanan terbuang.

Aplikasi **tidak** menyamakan makanan tidak terjual dengan food waste. Jumlah yang benar-benar dibuang dicatat terpisah agar laporan tidak menyesatkan.

### Masalah yang ingin diselesaikan

- Produksi berlebih → bahan dan makanan berpotensi terbuang.
- Produksi terlalu sedikit → pelanggan kehabisan menu.
- Catatan penjualan masih tersebar pada buku, Excel, atau ingatan penjual.
- Rekap manual untuk 30–60 hari menyulitkan digitalisasi.
- Perencanaan produksi dilakukan tanpa evaluasi terhadap hasil harian.

### Solusi yang ditawarkan

1. **Input fleksibel:** CSV (koma/titik koma, pemetaan kolom otomatis), tabel manual, atau mulai tanpa histori.
2. **Smart Ledger Scan (P1):** foto buku → dibaca AI (Antigravity CLI) → koreksi dan persetujuan pengguna → data tersimpan.
3. **Rekomendasi produksi transparan:** statistik yang dapat diuji, lengkap dengan alasan; mode cold-start ketika histori belum cukup.
4. **Rekap harian:** catat `diproduksi`, `terjual`, `terbuang`, dan `stok habis`.
5. **Dashboard:** bandingkan angka riil, pola, dan estimasi kerugian bahan (jika biaya tersedia).
6. **Operasional satu aktor:** seluruh data dan rekomendasi dikelola penjual tanpa akun atau pemesanan pelanggan.

## Tech stack

| Layer | Teknologi | Alasan |
|---|---|---|
| Backend API | **Go 1.26** + Gin, pgx | API cepat, sederhana, type-safe, modular monolith |
| Database | **PostgreSQL 17** | Integritas transaksi, constraint porsi, index data historis |
| Mobile penjual | **Flutter (Dart)** + Riverpod, go_router, fl_chart | Android APK, foto buku, input rekap di ponsel |
| Web penjual | **Vue 3 + TypeScript + Vite** + Pinia, Chart.js | CRUD lengkap seperti mobile (tanpa kamera), responsif |
| Recommendation MVP | **Go statistical engine** (`stat-v2`) | Dapat dijelaskan, tidak perlu training/inference eksternal |
| Vision AI (P1) | **Antigravity CLI (`agy`)** headless via adapter Go; cadangan Gemini API | Digitalisasi buku; selalu melalui review manusia |
| ML lanjutan (P2) | **Python + CatBoost / scikit-learn** | Evaluasi prediksi berbasis data historis yang memadai |
| API contract | REST JSON `/api/v1` + [OpenAPI](packages/api-contract/openapi.yaml) | Satu kontrak bagi Flutter dan Vue |
| CI / tests | GitHub Actions, `go test`, `flutter test`, Vitest | Menjaga stabilitas MVP |

**Mengapa ada Python jika backend memakai Go?** Go tetap menjadi API utama dan sumber aturan bisnis. Python hanya dipakai di kemudian hari untuk eksperimen/train model ML tabular. Saat MVP, rekomendasi berjalan langsung di Go: tidak ada kebutuhan Python service atau GPU.

## Arsitektur

```mermaid
flowchart LR
    A[Flutter Android - Penjual] --> API[Go REST API]
    B[Vue Web - Penjual] --> API
    API --> DB[(PostgreSQL)]
    API --> S[Go Recommendation Engine]
    API -. P1 .-> OCR[Vision Adapter]
    OCR --> V[agy CLI / Gemini]
    API -. P2 .-> ML[Python ML Worker/Service]
```

- **Flutter**: alur utama penjual (login, menu, input, rekomendasi, rekap; kamera untuk scan buku).
- **Vue**: aplikasi web penjual dengan fitur yang sama seperti mobile kecuali foto scan; memakai backend dan data toko yang sama.
- **Go**: auth, tenant isolation, import, business rules, rekomendasi, reporting, audit.
- **PostgreSQL**: satu sumber data persisten.
- **Vision provider**: `agy` dijalankan oleh API Go di server (folder terisolasi, `--sandbox`, output JSON schema). Kredensial **tidak** berada di aplikasi mobile atau Vue. Lihat [ADR 0003](docs/decisions/0003-agy-vision-provider.md).

## Alur penggunaan

```text
Penjual daftar & membuat toko
             │
             ▼
       Tambahkan menu
             │
             ▼
 Pilih cara masukkan data penjualan
   ├─ Upload CSV
   ├─ Isi tabel manual
   ├─ Scan buku dengan AI (Android)
   └─ Mulai tanpa histori
             │
             ▼
        Review & validasi
             │
             ▼
     Data histori tersimpan
             │
             ▼
   Rekomendasi produksi harian
             │
             ▼
  Penjual menyetujui / override
             │
             ▼
 Rekap diproduksi / terjual / terbuang
             │
             ▼
        Dashboard evaluasi
```

## Fitur dan status

| Fitur | Prioritas | Status |
|---|---|---|
| Autentikasi dan toko penjual | P0 | ✅ JWT + sesi yang bisa dicabut, isolasi data per toko |
| CRUD menu | P0 | ✅ Aktif/nonaktif, harga, biaya per porsi, kapasitas |
| Input manual histori | P0 | ✅ Grid per tanggal (web) dan form per hari (mobile) |
| Import CSV | P0 | ✅ Preview, pemetaan kolom, error per baris, duplikat, konfirmasi |
| Rekap harian | P0 | ✅ Produksi, terjual, terbuang, stockout, hari tutup |
| Rekomendasi statistik | P0 | ✅ Median weekday/agregat, cold start, buffer, kapasitas, override |
| Dashboard | P0 | ✅ Tren, tidak terjual vs terbuang, biaya bahan terbuang |
| Android APK release | P0 | ✅ Build rilis tersedia (signing via `key.properties`) |
| Vue web | P0 | ✅ Fitur penuh kecuali scan |
| Smart Ledger Scan | P1 | ✅ 1 foto/halaman via `agy`, review wajib (Android) |
| Ekspor CSV, backtest, alias menu | P1 | ✅ |
| Audit log | P0 | ✅ Perubahan rekap mencatat nilai lama & baru |
| Tanpa modul pelanggan | Keputusan produk | Tidak ada katalog publik, checkout, pesanan, atau pre-order |
| Model CatBoost | P2 | Belum — hanya bila data valid dan akurasi melampaui baseline |
| POS integration / offline-first | P2 | Belum — setelah validasi bisnis |

## Strategi rekomendasi dan machine learning

### Fase 1 — aturan statistik, **bukan AI palsu** (terimplementasi)

- **`cold_start`**: kurang dari 7 hari valid dalam 56 hari → **tidak ada angka**; penjual mengisi rencana manual.
- **`statistical_weekday_median`**: bila ada ≥ 3 data pada hari yang sama (mis. Kamis), pakai median ≤ 6 data terbaru.
- **`statistical_median`**: fallback median ≤ 14 hari valid terbaru.
- **Koreksi tren (`stat-v2`)**: penjualan 5 hari kerja terakhir dibandingkan dengan pola normalnya. Bila berbeda ≥ 15% (mis. mendadak sepi), estimasi ikut dikalikan faktor tren (dibatasi 0,4–1,6) sehingga menyesuaikan dalam hitungan hari, bukan menunggu 3–4 minggu sampai median berubah. Di bawah 15% dianggap naik-turun biasa. Lihat [ADR 0006](docs/decisions/0006-trend-correction-and-no-input-days.md).
- **Hari tanpa input = libur**: tanggal tanpa rekap tidak dipakai (bukan dianggap 0). Status ini dihitung ulang setiap kali — bila rekap kemarin baru diisi besok, kemarin otomatis jadi hari kerja.
- Hari tutup dan hari tanpa angka terjual tidak dipakai. Hari stok habis = **batas bawah** permintaan: dikeluarkan bila data lain cukup, jika tidak dipakai dengan peringatan.
- `rekomendasi = clamp(round(median × faktor_tren × (1 + buffer%)), 0, kapasitas)` (faktor_tren = 1 bila tren < 15%); rumus dan data yang dipakai ditampilkan ke penjual.
- Alasan rekomendasi (snapshot) dan override penjual disimpan untuk evaluasi; histori tidak berubah.
- **Uji mundur** (walk-forward) membandingkan `stat-v2` dengan `stat-v1` dan baseline "hari terakhir" serta "rata-rata 7 hari" (MAE, WAPE, bias).

### Fase 2 — eksperimen ML setelah data memadai

- **Candidate:** CatBoost untuk regresi jumlah permintaan per menu/hari.
- **Baseline:** naive terakhir, seasonal naive, rolling median/mean.
- **Fitur potensial:** weekday, lag penjualan, rolling average, catatan stockout, libur/acara jika tersedia saat prediksi.
- **Evaluasi:** chronological/rolling backtest, MAE dan WAPE (bila valid), bias, stockout, waste.
- **Kriteria aktivasi:** model ML harus mengungguli baseline pada data unseen; jika tidak, tetap gunakan statistik.
- **Deployment (opsional):** Python internal service/worker, Go API sebagai gateway; fallback statistik bila ML service mati.

**Catatan:** 1–2 bulan data per penjual atau per menu **belum otomatis cukup** untuk ML yang andal. Tidak ada klaim akurasi sebelum benchmark.

## Smart Ledger Scan — desain aman

```text
Foto catatan → Upload (consent) → agy (headless, sandbox) → JSON draft
                                                    ↓
                                     Validasi ulang di backend
                                                    ↓
                                     Tabel koreksi pengguna
                                                    ↓
                                      Konfirmasi eksplisit
                                                    ↓
                                     Database (vision_confirmed)
```

Aturan penting:
- AI tidak mengarang jumlah porsi dari total omzet; "sisa" tidak dianggap terbuang.
- Angka/tanggal tidak jelas diberi penanda dan perlu diperiksa.
- Field tidak diketahui disimpan `null`, bukan nol.
- Tidak ada penyimpanan otomatis dari OCR tanpa verifikasi; koreksi pengguna dicatat untuk evaluasi kualitas.
- Fallback CSV/manual tetap tersedia jika provider gagal.
- Gambar bisnis diproses dengan izin, TLS, retensi terbatas (default 7 hari), dan hanya bisa dilihat pemilik toko.
- Kuota scan per toko per 24 jam (default 20) dan rate limit unggahan.

## Format CSV

Untuk setiap menu dan tanggal, kolom wajib minimum adalah `business_date`, `menu_name`, `sold`. Nama kolom bahasa Indonesia (`tanggal`, `menu`, `terjual`, `diproduksi`, `terbuang`, `stok_habis`, `catatan`) dan pemisah `;` dari Excel Indonesia juga dikenali otomatis.

```csv
business_date,menu_name,sold,produced,wasted,stockout
2026-11-01,Nasi Goreng,45,50,3,false
2026-11-02,Nasi Goreng,52,60,4,false
2026-11-03,Nasi Goreng,50,50,0,true
2026-11-01,Ayam Geprek,30,,,
```

- Angka contoh adalah **data sintetis ilustratif**, bukan hasil observasi lapangan. Contoh lain: [`docs/demo/contoh-riwayat-simulasi.csv`](docs/demo/contoh-riwayat-simulasi.csv).
- Kolom `produced`, `wasted`, dan `stockout` boleh kosong jika tak diketahui.
- `false` berarti diketahui tidak stok habis; kosong berarti tidak diketahui.
- Tanggal `YYYY-MM-DD` atau `DD/MM/YYYY`; nama menu boleh berupa alias (mis. `NG`).
- Pastikan `sold <= produced` jika keduanya diketahui. Untuk MVP, `wasted <= produced - sold`.
- Unit adalah jumlah **porsi**, bukan nominal rupiah; omzet tidak dapat diperlakukan sebagai porsi.
- Impor menampilkan preview dan membutuhkan konfirmasi sebelum commit.

## Struktur repository

```text
sajitepat/
├── README.md
├── PRD.md
├── .gitignore
├── apps/
│   ├── mobile/                  # Flutter (Android penjual) — lib/core, lib/features, lib/widgets
│   └── web/                     # Vue 3 + TypeScript — src/views, src/components, src/api
├── services/
│   └── api/                     # Go HTTP API (modular monolith)
│       ├── cmd/server/          # entrypoint API
│       ├── cmd/seed/            # akun demo DATA SIMULASI
│       ├── internal/
│       │   ├── app/             # router + integration test end-to-end
│       │   ├── auth/  tenant/   # JWT, sesi, isolasi toko
│       │   ├── store/ menu/     # pengaturan toko, menu + alias
│       │   ├── history/         # rekap harian + validasi porsi
│       │   ├── importcsv/       # preview/commit CSV
│       │   ├── ledger/vision/   # Smart Ledger Scan (agy | gemini | mock)
│       │   ├── recommendation/  # mesin statistik + backtest
│       │   ├── report/ audit/   # dashboard, ekspor, log audit
│       │   └── config/ db/ httpx/
│       ├── migrations/          # SQL (disematkan ke binary)
│       └── Dockerfile           # Go API + Antigravity CLI
├── deploy/                      # docker-compose produksi (API + Postgres + backup)
├── packages/
│   └── api-contract/            # OpenAPI schema
├── docs/
│   ├── deployment.md
│   ├── decisions/               # ADR
│   └── demo/                    # CSV contoh (simulasi)
└── .github/workflows/ci.yml
```

`services/ml/` (P2) belum dibuat.

## Quick start (development lokal)

### Prasyarat

- Go 1.26+ (toolchain otomatis diunduh oleh `go`).
- Flutter SDK 3.38+ dan Android SDK.
- Node.js 22+ (LTS) dan npm.
- PostgreSQL 15+ lokal.
- Opsional: Antigravity CLI (`agy`) yang sudah login, untuk Smart Ledger Scan.

### Backend Go

```bash
# buat database
psql -U postgres -c "CREATE DATABASE sajitepat" -c "CREATE DATABASE sajitepat_test"

cd services/api
cp .env.example .env              # sesuaikan DATABASE_URL, JWT_SECRET, VISION_*
go run ./cmd/seed                 # (opsional) akun demo DATA SIMULASI: demo@sajitepat.id / sajitepat123
go run ./cmd/server               # migrasi otomatis, lalu listen di :8080
go test ./...                     # unit + integration (memakai TEST_DATABASE_URL)
```

### Vue web

```bash
cd apps/web
npm install
cp .env.example .env.local        # VITE_API_BASE_URL=http://localhost:8080
npm run dev                       # http://localhost:5173
npm test && npm run build
```

### Flutter Android

```bash
cd apps/mobile
flutter pub get
flutter run                                   # emulator: API default http://10.0.2.2:8080
flutter test
flutter build apk --release --dart-define=API_BASE_URL=https://<api-publik>
```

Build APK release mengikuti dokumentasi Flutter: https://docs.flutter.dev/deployment/android . Build rilis hanya mengizinkan HTTPS; alamat server ditetapkan saat build lewat `--dart-define=API_BASE_URL=...` dan tidak bisa diubah dari aplikasi.

### Konfigurasi environment

```dotenv
# Go API: jangan commit file .env nyata
APP_ENV=development
HTTP_PORT=8080
DATABASE_URL=postgres://user:password@localhost:5432/sajitepat?sslmode=disable
JWT_SECRET=replace-with-strong-random-secret
CORS_ALLOWED_ORIGINS=http://localhost:5173
VISION_ENABLED=true
VISION_PROVIDER=agy               # agy | gemini | mock
AGY_PATH=agy
VISION_TIMEOUT_SECONDS=180
VISION_DAILY_LIMIT_PER_STORE=20
VISION_IMAGE_RETENTION_DAYS=7
# Email OTP pendaftaran via Gmail (App Password, bukan password Gmail). Kosong = kode dicetak di log (dev saja).
SMTP_HOST=smtp.gmail.com
SMTP_PORT=587
SMTP_USERNAME=akun-pengirim@gmail.com
SMTP_PASSWORD=app-password-16-huruf
```

`DATABASE_URL` di atas hanya contoh untuk pengembangan lokal. Vue memakai `VITE_API_BASE_URL` (bukan tempat menyimpan secret); Flutter memakai `--dart-define=API_BASE_URL`.

## Deployment

API + Postgres berjalan dengan Docker Compose di server Ubuntu dan dibuka lewat HTTPS (Tailscale Funnel port 10000 atau Cloudflare Tunnel); web di Vercel. Langkah lengkap: [`docs/deployment.md`](docs/deployment.md).

## Endpoint API

| Method | Endpoint | Tujuan |
|---|---|---|
| POST | `/api/v1/auth/register/otp` | Kirim kode OTP verifikasi email pendaftaran |
| POST | `/api/v1/auth/register` · `/auth/login` · `/auth/logout` | Akun & sesi (daftar wajib OTP) |
| GET | `/api/v1/me` | Pengguna & toko saat ini |
| GET / PATCH | `/api/v1/store` | Pengaturan toko (buffer, onboarding) |
| GET / POST | `/api/v1/menus` | List / tambah menu |
| PATCH / DELETE | `/api/v1/menus/:id` | Ubah / hapus (nonaktif bila punya riwayat) |
| POST / DELETE | `/api/v1/menus/:id/aliases` · `/menu-aliases/:id` | Alias nama menu |
| GET / POST | `/api/v1/menu-categories` | List / tambah kategori menu |
| PATCH / DELETE | `/api/v1/menu-categories/:id` | Ganti nama / hapus kategori (menu tetap ada) |
| PUT | `/api/v1/menu-categories/order` | Atur urutan kategori |
| GET / PUT | `/api/v1/daily-records` | Riwayat dan upsert rekap |
| DELETE | `/api/v1/daily-records/:id` | Hapus rekap |
| GET | `/api/v1/imports/csv/template` | Template CSV |
| POST | `/api/v1/imports/csv/preview` | Validasi CSV |
| POST | `/api/v1/imports/:id/commit` | Simpan hasil import (idempoten) |
| GET | `/api/v1/recommendations?date=` | Rekomendasi produksi |
| POST | `/api/v1/recommendations/:id/override` · `/reset` | Setujui / ubah keputusan |
| GET | `/api/v1/recommendations/backtest` | Uji mundur vs baseline |
| GET | `/api/v1/reports/summary` · `/reports/export.csv` | Dashboard & ekspor |
| GET / POST | `/api/v1/ledger-scans` | Riwayat / unggah foto (P1) |
| GET / DELETE | `/api/v1/ledger-scans/:id` | Hasil scan / buang draft |
| POST | `/api/v1/ledger-scans/:id/confirm` | Simpan setelah review |
| GET | `/api/v1/audit-events` | Log audit |
| GET | `/healthz` | Status layanan |

Detail request/response: [`packages/api-contract/openapi.yaml`](packages/api-contract/openapi.yaml).

## Keamanan dan kualitas data

- Semua data toko dibatasi melalui otorisasi backend; `store_id` tidak pernah diambil dari client (diuji di integration test).
- Password di-hash (bcrypt); sesi dapat dicabut saat logout; endpoint login/import/scan diberi rate limit.
- Upload divalidasi berdasarkan isi file (MIME sniffing) dan ukuran; foto tidak dipublikasikan.
- `null` dan `0` mempunyai makna berbeda; tidak ada imputasi diam-diam (constraint di database + validasi API + validasi klien).
- Record historis menyimpan sumber (`manual`, `csv`, `vision_confirmed`); perubahan penting dicatat di audit log beserta nilai lamanya.
- Error mudah dipahami penjual (bahasa Indonesia, per field).
- Akun dan data demo diberi label **simulasi**.

## Pengujian

- **Go**: unit test validasi porsi, `null` vs nol, mesin rekomendasi (cold start, weekday, stockout, buffer, kapasitas, tanpa kebocoran data masa depan), parser CSV, parser output AI; integration test end-to-end terhadap PostgreSQL (isolasi tenant, CSV preview/commit idempoten, override, laporan, scan, logout).
- **Vue**: Vitest untuk validasi dan format.
- **Flutter**: test validasi, model, dan widget input angka.
- **Vision**: diuji manual dengan foto sintetis lewat `agy` (sampel kecil; bukan klaim akurasi).
- E2E manual: daftar → menu → impor → rekomendasi → rekap → laporan.

## Roadmap SEVENT X 2026

| Tanggal | Milestone target |
|---|---|
| 25 Nov | Scope, desain, arsitektur dan kontrak data ✅ |
| 26 Nov | Go API + PostgreSQL, Vue, Flutter, Smart Ledger Scan ✅ |
| 27 Nov | Deploy server + Vercel, uji di HP Android |
| 28 Nov | Hardening, uji pengguna bila memungkinkan |
| 29 Nov | Proposal, orisinalitas, video ≤5 menit |
| 30 Nov | Submission dan verifikasi link/file |

**Prioritas kualitas:** satu journey utama yang stabil lebih baik daripada banyak fitur setengah jadi. Jangan menambah chatbot, payment gateway, atau deep learning tanpa kebutuhan yang tervalidasi.

## Tim dan kontribusi

| Peran | Fokus |
|---|---|
| Backend engineer | Go API, auth, schema, migrations |
| Mobile engineer | Flutter Android, input, scan/review |
| Web/UX engineer | Vue web, desain dan usability |
| Data/Integration engineer | Rekomendasi, kualitas data, tes, integrasi Vision |

Empat peran dibagi menurut kemampuan anggota; seluruh anggota melakukan code review, validasi pengguna dan review dokumen proposal. Nama anggota dapat ditambahkan setelah disepakati.

### Alur kerja Git yang disarankan

1. `main` selalu dapat dibangun (CI: `.github/workflows/ci.yml`).
2. Branch pendek, contoh `feat/api-auth`, `feat/mobile-history`, `feat/web-dashboard`.
3. Buat PR kecil dengan deskripsi, screenshot/video, tes yang dijalankan.
4. Tidak commit `.env`, keystore, access token, foto buku tanpa izin, atau data penjualan sensitif.

## Ketentuan submission SEVENT X yang perlu diperhatikan

Menurut rulebook lomba, kategori Mobile meminta:

- APK Android (IPA iOS opsional).
- Repository GitHub **publik dan aktif**.
- Proposal memakai **template panitia** dan panjang maksimal 25 halaman, di luar cover, daftar pustaka, lampiran.
- Surat pernyataan orisinalitas.
- Tautan YouTube video demonstrasi **maksimal 5 menit**.
- Karya orisinal dan belum pernah dibuat/dipublikasikan sebelumnya.

Aplikasi Vue adalah **pendamping** untuk satu karya SajiTepat yang disubmit pada kategori **Mobile**; jika tim hendak mengubah kategori menjadi Website, sesuaikan paket submission dengan persyaratan kategori Website (URL aktif, repo publik, proposal, surat, dan video). **Tim sebaiknya mengonfirmasi interpretasi lintas platform kepada panitia jika ada keraguan.**

## Dokumentasi

- [Product Requirements Document](./PRD.md)
- [API contract (OpenAPI)](packages/api-contract/openapi.yaml)
- [Architecture Decision Records](docs/decisions/README.md)
- [Panduan deployment](docs/deployment.md)
- Proposal lomba: mengikuti template resmi panitia, dibuat terpisah.

## Referensi teknis

- [Go REST API with Gin](https://go.dev/doc/tutorial/web-service-gin)
- [Flutter — Android deployment](https://docs.flutter.dev/deployment/android)
- [Vue — Quick Start](https://vuejs.org/guide/quick-start.html)
- [Antigravity CLI](https://antigravity.google/docs/getting-started?tab=cli)
- [CatBoost documentation](https://catboost.ai/docs/)

## Lisensi

Belum ditetapkan oleh tim. **Repositori publik tidak otomatis berarti kode berlisensi open source.** Tentukan lisensi setelah diskusi mengenai kepemilikan kode dan persyaratan kompetisi.

---

> **SajiTepat** — tujuan kami adalah membuat proses perencanaan porsi lebih terukur, sekaligus memudahkan penjual kecil beralih dari catatan manual ke data digital yang dapat dipercaya.
