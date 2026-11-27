# Panduan Deployment SajiTepat

Arsitektur produksi:

```text
APK Android ─┐
             ├─► https://<mesin>.<tailnet>.ts.net:10000  (Tailscale Funnel / Cloudflare Tunnel)
Vercel (Vue) ┘                     │
                                   ▼
                     server Ubuntu: 127.0.0.1:8090 → container sajitepat_api (Go + agy)
                                                     └► container sajitepat_db (Postgres 17, tanpa port publik)
```

## 1. API + database di server Ubuntu

Prasyarat di server: Docker + Docker Compose (sudah ada), Tailscale (sudah ada).

```bash
# di laptop: salin repo ke server (atau git clone dari repo tim)
scp -r SajiTepat glory@TA-Server-Tailscale:~/sajitepat

# di server
cd ~/sajitepat/deploy
cp .env.example .env
nano .env        # isi POSTGRES_PASSWORD, JWT_SECRET (openssl rand -hex 32), CORS_ALLOWED_ORIGINS
docker compose up -d --build
docker compose ps
curl -s http://127.0.0.1:8090/healthz
```

Catatan:
- Postgres **tidak** mem-publish port, jadi tidak bentrok dengan Postgres lain yang memakai 5432.
- API hanya listen di `127.0.0.1:8090`; akses publik lewat Funnel/Tunnel (HTTPS).
- Backup harian otomatis ke `deploy/backups/` (disimpan 14 hari). Restore:
  `docker exec -i sajitepat_db pg_restore -U sajitepat -d sajitepat --clean < backups/sajitepat-YYYY-MM-DD.dump`

## 2. Login Antigravity CLI (untuk Smart Ledger Scan)

```bash
docker exec -it sajitepat_api agy
# pilih "Google OAuth" → buka link di browser laptop → tempel kode → keluar dengan /exit
```

Data login tersimpan di volume `agy_home` sehingga tetap ada saat image di-build ulang.
Uji: unggah satu foto dari aplikasi; cek log `docker logs -f sajitepat_api | grep agy`.

Bila `agy` tidak tersedia, set `VISION_PROVIDER=gemini` + `GEMINI_API_KEY`, atau `VISION_ENABLED=false`
(input manual/CSV tetap berjalan).

## 3. HTTPS publik

**Opsi A — Tailscale Funnel (port 10000; 443 & 8443 sudah dipakai proyek lain):**

```bash
sudo tailscale funnel --bg --https=10000 http://127.0.0.1:8090
tailscale funnel status
# URL publik: https://<mesin>.<tailnet>.ts.net:10000
```

**Opsi B — Cloudflare Tunnel (domain sendiri, mis. api.sajitepat.id):**

```bash
cloudflared tunnel login
cloudflared tunnel create sajitepat
cloudflared tunnel route dns sajitepat api.sajitepat.id
# ~/.cloudflared/config.yml → ingress: - hostname: api.sajitepat.id  service: http://127.0.0.1:8090
cloudflared tunnel run sajitepat     # atau pasang sebagai service
```

## 4. Akun demo (DATA SIMULASI)

```bash
docker exec sajitepat_api sajitepat-seed
# email: demo@sajitepat.id  kata sandi: sajitepat123  (ganti via SEED_EMAIL / SEED_PASSWORD)
```

## 5. Web Vue di Vercel

1. Import repo di Vercel → **Root Directory: `apps/web`** (framework Vite terdeteksi; `vercel.json` sudah mengatur SPA rewrite).
2. Environment variable: `VITE_API_BASE_URL=https://<url-api-publik>` (tanpa `/` di akhir).
3. Deploy, lalu tambahkan URL Vercel ke `CORS_ALLOWED_ORIGINS` di `deploy/.env` server dan jalankan
   `docker compose up -d` untuk memuat ulang.

## 6. APK Android rilis

```bash
cd apps/mobile
# (sekali) buat keystore rilis — simpan baik-baik, JANGAN di-commit
keytool -genkey -v -keystore ~/sajitepat-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias sajitepat
# android/key.properties:
#   storePassword=...  keyPassword=...  keyAlias=sajitepat  storeFile=C:/Users/<anda>/sajitepat-release.jks

flutter build apk --release --dart-define=API_BASE_URL=https://<url-api-publik>
# hasil: build/app/outputs/flutter-apk/app-release.apk
```

Tanpa `key.properties`, build rilis memakai debug key (cukup untuk uji, tidak untuk Play Store).
Alamat server ditetapkan saat build lewat `--dart-define=API_BASE_URL=...`; pengguna aplikasi tidak bisa mengubahnya.

## 7. Checklist verifikasi submission

- [ ] `https://<api>/healthz` → `{"status":"ok","database":"up","vision":true}`
- [ ] Web Vercel: daftar → menu → impor CSV → rencana → rekap → dashboard
- [ ] APK terpasang di HP uji, login, alur inti, scan 1 foto berhasil
- [ ] Repo GitHub publik berisi kode terbaru; `.env`, keystore, foto buku **tidak** ikut ter-commit
