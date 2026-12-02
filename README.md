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

1. **Masuk & daftar fleksibel:** dukung **Google Sign-In**, pendaftaran email + **OTP Gmail**, serta **tautkan akun Google** di halaman Pengaturan.
2. **Input fleksibel:** impor **Excel (`.xlsx`) & CSV** (template berbahasa Indonesia, pemetaan kolom & pengelompokan kategori otomatis oleh **Gemini 4 Hydrogen**), tabel manual, atau mulai tanpa histori.
3. **Smart Ledger Scan (P1):** foto/unggah **1–10 halaman** buku catatan (tersedia di Android & Web) → dibaca AI (**Gemini 4 Hydrogen**) → koreksi, konfirmasi menu baru, dan persetujuan pengguna → data tersimpan.
4. **Rekomendasi produksi transparan:** statistik (`stat-v2`) yang dapat diuji, lengkap dengan alasan bahasa sehari-hari; mode cold-start ketika histori belum cukup.
5. **Rekap harian & foto menu:** catat `diproduksi`, `terjual`, `terbuang`, dan `stok habis di hari itu`, lengkap dengan foto toko, foto tiap menu, serta kategori kustom.
6. **Dashboard & laporan:** grafik produksi harian, donut chart **Komposisi** (*Produksi* & *Per menu*), peringatan terbuang/habis, rincian *Masih layak*, serta ekspor **Excel (`.xlsx`)** & **CSV**.
7. **Operasional satu aktor:** seluruh data dan rekomendasi dikelola penjual tanpa akun atau pemesanan pelanggan.

## Tech stack

| Layer | Teknologi | Alasan |
|---|---|---|
| Backend API | **Go 1.26** + Gin `v1.12.0`, `pgx/v5`, `excelize/v2` | API cepat, type-safe, modular monolith |
| Database | **PostgreSQL 17** | Integritas transaksi, constraint porsi, index data historis |
| Mobile penjual | **Flutter 3.38.3 (Dart 3.11.0)** + Riverpod, `go_router`, `google_sign_in`, `fl_chart` | Android APK, Google Sign-In, foto buku, input ringkas 1 baris |
| Web penjual | **Vue 3.5 + TypeScript 6.0 + Vite 8** + Pinia, Chart.js, Google Identity Services | Fitur setara mobile (termasuk scan foto & impor `.xlsx`/`.csv`), responsif |
| Recommendation MVP | **Go statistical engine** (`stat-v2`) | Dapat dijelaskan, tidak perlu training/inference eksternal |
| AI Engine (P1) | **Gemini 4 Hydrogen** (adapter AI di server) | *Smart Ledger Scan* multi-halaman, pemetaan kolom Excel/CSV, saran kategori menu |
| ML lanjutan (P2) | **Python + CatBoost / scikit-learn** | Evaluasi prediksi berbasis data historis yang memadai |
| API contract | REST JSON `/api/v1` + [OpenAPI](packages/api-contract/openapi.yaml) | Satu kontrak bagi Flutter dan Vue |
| Infra & container | **Docker 29.9 + Docker Compose v5.6 + Nginx 1.27** di **Ubuntu 26.04 LTS** | Satu perintah deploy & backup otomatis PostgreSQL |

**Mengapa ada Python jika backend memakai Go?** Go tetap menjadi API utama dan sumber aturan bisnis. Python hanya dipakai di kemudian hari untuk eksperimen/train model ML tabular. Saat MVP, rekomendasi berjalan langsung di Go: tidak ada kebutuhan Python service atau GPU.

## Arsitektur

```mermaid
flowchart LR
    A[Flutter Android - Penjual] --> API[Go REST API]
    B[Vue Web - Penjual] --> API
    API --> DB[(PostgreSQL 17)]
    API --> S[Go Recommendation Engine]
    API -. P1 .-> OCR[AI Adapter]
    OCR --> V[Gemini 4 Hydrogen]
    API -. P2 .-> ML[Python ML Worker/Service]
```

- **Flutter**: alur utama penjual (masuk Google/email, menu & kategori, foto menu/toko, input, rekomendasi, rekap, kamera untuk scan buku).
- **Vue**: aplikasi web penjual dengan fitur penuh yang sama (termasuk scan buku multi-halaman, impor Excel/CSV, donut chart komposisi, halaman `/privasi`) memakai backend dan data toko yang sama.
- **Go**: auth (OTP Gmail & Google OAuth), tenant isolation, upload foto/media, import Excel/CSV, business rules, rekomendasi, reporting `.xlsx`/`.csv`, audit.
- **PostgreSQL 17**: satu sumber data persisten (migrasi `0001`–`0009`).
- **AI provider**: **Gemini 4 Hydrogen** dipanggil oleh API Go di server dengan output JSON tervalidasi skema. Kredensial AI **tidak** berada di aplikasi mobile atau Vue.

## Alur penggunaan

```text
Penjual daftar / masuk (Google atau Email + OTP) & lengkapi toko
             │
             ▼
       Tambahkan menu & kategori
             │
             ▼
 Pilih cara masukkan data penjualan
   ├─ Upload Excel (.xlsx) / CSV (pemetaan AI Gemini 4 Hydrogen)
   ├─ Isi tabel manual
   ├─ Scan buku dengan AI (Android & Web, 1–10 halaman)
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
 Rekap diproduksi / terjual / terbuang / habis di hari itu
             │
             ▼
        Dashboard & ekspor Excel/CSV
```

## Fitur dan status

| Fitur | Prioritas | Status |
|---|---|---|
| Autentikasi, Google OAuth, & tautan akun | P0 | ✅ OTP Gmail + **Google Sign-In** + **Tautkan Google** + Buat/Ubah sandi + JWT |
| CRUD menu, kategori, & foto | P0 | ✅ Kategori bawaan & kustom, foto profil toko & foto menu di semua halaman, alias, kapasitas |
| Input manual histori | P0 | ✅ Grid per tanggal (web) dan form per hari (mobile) |
| Impor Excel (`.xlsx`) & CSV berbantuan AI | P0 | ✅ Template Indonesia (`.xlsx`/`.csv`), AI **Gemini 4 Hydrogen** mapping, auto-kategori, duplikat |
| Rekap harian | P0 | ✅ Produksi, terjual, terbuang, habis di hari itu, hari libur |
| Rekomendasi statistik | P0 | ✅ `stat-v2` (median weekday + koreksi tren), formula ramah awam, cold start, buffer, override |
| Dashboard | P0 | ✅ Tren harian, donut **Komposisi** (*Produksi* & *Per menu* dengan toggle), *Perlu perhatian* scroll, biaya terbuang |
| Android APK release | P0 | ✅ APK & Google Sign-In + toolbar filter 1 baris |
| Vue web | P0 | ✅ Fitur penuh (termasuk scan foto, `/privasi`, filter toolbar seragam) |
| Smart Ledger Scan | P1 | ✅ **1–10 foto/halaman** via **Gemini 4 Hydrogen**, deteksi menu baru, review wajib (Android & Web) |
| Ekspor Excel/CSV, backtest, alias menu | P1 | ✅ Ekspor `.xlsx` & `.csv` |
| Audit log | P0 | ✅ Perubahan rekap & tautan akun mencatat jejak audit |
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
Foto catatan (1–10 hal.) → Upload (consent) → Gemini 4 Hydrogen → JSON draft
                                                      ↓
                                       Validasi ulang di backend
                                                      ↓
                                       Tabel koreksi & menu baru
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
- Fallback Excel/CSV & manual tetap tersedia jika provider gagal.
- Gambar bisnis diproses dengan izin, TLS, retensi terbatas (default 7 hari), dan hanya bisa dilihat pemilik toko.
- Kuota scan per toko per 24 jam (default 20 halaman) dan rate limit unggahan.

## Format Excel (.xlsx) & CSV

Aplikasi menyediakan tombol unduh **Template Excel** (`.xlsx`, lengkap dengan sheet *Panduan Pengisian*) dan **Template CSV** dalam bahasa Indonesia. Untuk setiap menu dan tanggal, kolom wajib minimum adalah **Tanggal**, **Nama Menu**, dan **Terjual** (judul kolom bahasa Inggris seperti `business_date`, `menu_name`, `sold` maupun judul bebas tetap dikenali otomatis oleh **Gemini 4 Hydrogen**):

```csv
Tanggal,Nama Menu,Kategori,Diproduksi,Terjual,Terbuang,Stok Habis,Catatan
27/11/2026,Nasi Goreng,Makanan,50,45,3,Tidak,
28/11/2026,Es Teh Manis,Minuman,60,55,0,Tidak,
29/11/2026,Mie Ayam,Makanan,40,40,0,Ya,habis di hari itu
27/11/2026,Ayam Geprek,Makanan,,30,,,hanya catat yang terjual
```

- Angka contoh adalah **data sintetis ilustratif**, bukan hasil observasi lapangan. Contoh lain: [`docs/demo/contoh-riwayat-simulasi.csv`](docs/demo/contoh-riwayat-simulasi.csv).
- Kolom `Diproduksi`, `Terbuang`, `Stok Habis`, `Kategori`, dan `Catatan` boleh kosong jika tak diketahui.
- `Tidak` berarti stok masih ada / normal, `Ya` berarti stok habis di hari itu; kosong berarti tidak diketahui.
- Tanggal `YYYY-MM-DD` atau `DD/MM/YYYY`; nama menu boleh berupa alias (mis. `NG`), dan menu baru otomatis dibuat beserta saran kategorinya.
- Pastikan `Terjual <= Diproduksi` jika keduanya diketahui. Untuk MVP, `Terbuang <= Diproduksi - Terjual`.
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
│       │   ├── importcsv/       # preview/commit Excel (.xlsx) & CSV
│       │   ├── ledger/vision/   # Smart Ledger Scan (Gemini 4 Hydrogen)
│       │   ├── recommendation/  # mesin statistik + backtest
│       │   ├── report/ audit/   # dashboard, ekspor Excel/CSV, log audit
│       │   └── config/ db/ httpx/
│       ├── migrations/          # SQL 0001–0009 (disematkan ke binary)
│       └── Dockerfile           # Go API + adapter Gemini 4 Hydrogen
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
- Flutter SDK 3.38.3+ (Dart 3.11+) dan Android SDK.
- Node.js 22+ (LTS) dan npm.
- PostgreSQL 17 lokal (atau Docker).
- Opsional: kredensial **Gemini 4 Hydrogen** untuk Smart Ledger Scan & pemetaan impor AI, serta `GOOGLE_CLIENT_ID` untuk Google Sign-In.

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
VISION_MODEL="Gemini 4 Hydrogen"
VISION_TIMEOUT_SECONDS=180
VISION_DAILY_LIMIT_PER_STORE=20
VISION_IMAGE_RETENTION_DAYS=7
# Google OAuth Client ID (Web Client ID dari Google Cloud Console untuk login & tautan akun)
GOOGLE_CLIENT_ID=342456706355-c5g9f50m4tl7mqune4mk8etpnsskf47l.apps.googleusercontent.com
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
| POST | `/api/v1/auth/google` | Masuk atau daftar instan menggunakan Google ID Token |
| POST | `/api/v1/auth/google/link` | Tautkan akun Google di Pengaturan |
| POST | `/api/v1/auth/password` | Buat atau ubah kata sandi akun |
| POST | `/api/v1/auth/password/forgot` | Lupa kata sandi: kirim kode OTP ke email terdaftar |
| POST | `/api/v1/auth/password/forgot/verify` | Cek kode OTP reset sebelum mengisi kata sandi baru |
| POST | `/api/v1/auth/password/reset` | Ganti kata sandi dengan OTP, cabut semua sesi lama, lalu pengguna diarahkan ke halaman Masuk |
| GET / PATCH | `/api/v1/me` | Pengguna & toko saat ini / ubah nama pemilik |
| GET / PATCH | `/api/v1/store` | Pengaturan toko (buffer, zona waktu, onboarding) |
| PUT / DELETE | `/api/v1/store/photo` | Unggah / hapus foto profil toko |
| GET / POST | `/api/v1/menus` | List / tambah menu |
| PATCH / DELETE | `/api/v1/menus/:id` | Ubah / hapus (nonaktif bila punya riwayat) |
| PUT / DELETE | `/api/v1/menus/:id/photo` | Unggah / hapus foto menu |
| POST / DELETE | `/api/v1/menus/:id/aliases` · `/menu-aliases/:id` | Alias nama menu |
| GET / POST | `/api/v1/menu-categories` | List / tambah kategori menu |
| PATCH / DELETE | `/api/v1/menu-categories/:id` | Ganti nama / hapus kategori (menu tetap ada) |
| PUT | `/api/v1/menu-categories/order` | Atur urutan kategori |
| GET / PUT | `/api/v1/daily-records` | Riwayat dan upsert rekap |
| DELETE | `/api/v1/daily-records/:id` | Hapus rekap |
| GET | `/api/v1/imports/csv/template` | Unduh template `.xlsx` / `.csv` bahasa Indonesia |
| POST | `/api/v1/imports/csv/preview` | Validasi & pemetaan kolom Excel/CSV (dengan AI) |
| POST | `/api/v1/imports/:id/commit` | Simpan hasil import (idempoten) |
| GET | `/api/v1/recommendations?date=` | Rekomendasi produksi |
| POST | `/api/v1/recommendations/:id/override` · `/reset` | Setujui / ubah keputusan |
| GET | `/api/v1/recommendations/backtest` | Uji mundur vs baseline |
| GET | `/api/v1/reports/summary` · `/reports/export.csv` · `/reports/export.xlsx` | Dashboard & ekspor Excel/CSV |
| GET / POST | `/api/v1/ledger-scans` | Riwayat / unggah 1–10 foto (P1) |
| GET / DELETE | `/api/v1/ledger-scans/:id` | Hasil scan / buang draft |
| POST | `/api/v1/ledger-scans/:id/confirm` | Simpan setelah review (termasuk menu baru) |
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
- **Vision & AI Text**: diuji otomatis untuk parser/validasi JSON dan fallback aturan kata kunci, serta diuji dengan foto sintetis lewat **Gemini 4 Hydrogen** (sampel kecil; bukan klaim akurasi).
- E2E manual: daftar → menu → impor → rekomendasi → rekap → laporan.

## Roadmap SEVENT X 2026

| Tanggal | Milestone target |
|---|---|
| 25 Nov | Scope, desain, arsitektur dan kontrak data ✅ |
| 26 Nov | Go API + PostgreSQL, Vue, Flutter, Smart Ledger Scan ✅ |
| 27 Nov | Deploy server Docker + Ubuntu, OTP email, kategori & uji di Android ✅ |
| 28 Nov | Multi-halaman Scan AI, impor Excel (`.xlsx`), ekspor `.xlsx`, backtest ✅ |
| 29 Nov | Foto menu/toko, penyempurnaan UX web & mobile, data simulasi ✅ |
| 30 Nov | Google Sign-In + tautan akun, dashboard donut, template Indonesia, finalisasi submission ✅ |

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
- [Gemini API Documentation](https://ai.google.dev/gemini-api/docs) *(model: Gemini 4 Hydrogen)*
- [CatBoost documentation](https://catboost.ai/docs/)

## Lisensi

Belum ditetapkan oleh tim. **Repositori publik tidak otomatis berarti kode berlisensi open source.** Tentukan lisensi setelah diskusi mengenai kepemilikan kode dan persyaratan kompetisi.

---

> **SajiTepat** — tujuan kami adalah membuat proses perencanaan porsi lebih terukur, sekaligus memudahkan penjual kecil beralih dari catatan manual ke data digital yang dapat dipercaya.
