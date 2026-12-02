# Deploy SajiTepat dari laptop (Windows) ke server Ubuntu lewat SSH, tanpa GitHub.
#
#   deploy-server.bat                         (dari folder root repo, cmd atau PowerShell)
#   deploy-server.bat -Server user@host -Dir ~/projects/sajitepat
#
# Yang dilakukan:
#   1. Membungkus deploy/ + services/api/ (tanpa .env, data upload, backup).
#   2. Mengirim ke server (scp) dan membukanya di folder $Dir.
#   3. Deploy pertama: membuat deploy/.env otomatis (password DB & JWT acak, CORS "*",
#      SMTP disalin dari services/api/.env laptop bila ada). .env yang SUDAH ADA tidak diubah.
#   4. docker compose up -d --build, lalu menunggu /healthz.
# Database & data upload di server tidak tersentuh (volume Docker).
param(
  [string]$Server = "glory@TA-Server-Tailscale",
  [string]$Dir = "~/projects/sajitepat",
  [int]$Port = 8090,
  [int]$WebPort = 8091
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

function Step($msg) { Write-Host ""; Write-Host "==> $msg" -ForegroundColor Green }

# --- SMTP dari .env lokal (hanya dipakai saat server belum punya deploy/.env)
$smtpUser = ""; $smtpPass = ""
$localEnv = Join-Path $root "services\api\.env"
if (Test-Path $localEnv) {
  foreach ($line in Get-Content $localEnv) {
    if ($line -match '^\s*SMTP_USERNAME\s*=\s*(.*)$') { $smtpUser = $Matches[1].Trim().Trim('"', "'") }
    if ($line -match '^\s*SMTP_PASSWORD\s*=\s*(.*)$') { $smtpPass = ($Matches[1].Trim().Trim('"', "'")) -replace '\s', '' }
  }
}

Step "1/4 Membungkus kode (deploy + services/api + apps/web)"
$archive = Join-Path $env:TEMP "sajitepat-deploy.tgz"
if (Test-Path $archive) { Remove-Item $archive -Force }
& tar -czf $archive --exclude "services/api/.env" --exclude "services/api/data" --exclude "deploy/.env" --exclude "deploy/backups" --exclude "deploy/downloads" `
  --exclude "apps/web/node_modules" --exclude "apps/web/dist" --exclude "apps/web/.env.local" --exclude "apps/web/.vscode" `
  deploy services/api apps/web
if ($LASTEXITCODE -ne 0) { throw "Gagal membuat arsip." }
Write-Host ("    {0:N0} KB" -f ((Get-Item $archive).Length / 1KB))

Step "2/4 Mengirim ke $Server"
& scp $archive "${Server}:~/sajitepat-deploy.tgz"
if ($LASTEXITCODE -ne 0) { throw "Gagal mengirim (scp). Cek koneksi/SSH ke server." }

Step "3/4 Membuka arsip & menjalankan container di server"
# Skrip bash dikirim lewat stdin (rahasia tidak muncul di daftar proses). Hanya karakter ASCII.
$remote = @"
set -e
DIR=$Dir
mkdir -p `$DIR/deploy/downloads
tar -xzf ~/sajitepat-deploy.tgz -C `$DIR
rm -f ~/sajitepat-deploy.tgz
cd `$DIR/deploy
if [ ! -f .env ]; then
  echo '    deploy/.env belum ada -> dibuat otomatis'
  cat > .env <<EOF
POSTGRES_PASSWORD=`$(openssl rand -hex 24)
JWT_SECRET=`$(openssl rand -hex 32)
TOKEN_TTL_HOURS=720
CORS_ALLOWED_ORIGINS=*
VISION_ENABLED=true
VISION_PROVIDER=agy
AGY_MODEL=
VISION_TIMEOUT_SECONDS=180
VISION_DAILY_LIMIT_PER_STORE=20
VISION_IMAGE_RETENTION_DAYS=7
MAX_UPLOAD_MB=10
GEMINI_API_KEY=
GEMINI_MODEL=gemini-2.5-flash
SMTP_HOST=smtp.gmail.com
SMTP_PORT=587
SMTP_USERNAME=$smtpUser
SMTP_PASSWORD=$smtpPass
SMTP_FROM_NAME=SajiTepat
EOF
  chmod 600 .env
else
  echo '    deploy/.env sudah ada -> dipakai apa adanya'
  sed -i 's/\r`$//' .env
fi
export WEB_PORT=$WebPort
docker compose up -d --build
echo '    menunggu API sehat...'
for i in `$(seq 1 45); do
  if curl -fsS http://127.0.0.1:$Port/healthz; then echo; echo '    API OK'; break; fi
  sleep 2
  if [ `$i -eq 45 ]; then echo '    API belum sehat. Log terakhir:'; docker logs --tail 40 sajitepat_api; exit 1; fi
done
for i in `$(seq 1 30); do
  if curl -fsS -o /dev/null http://127.0.0.1:$WebPort/; then echo '    Web OK (http://127.0.0.1:$WebPort)'; break; fi
  sleep 2
  if [ `$i -eq 30 ]; then echo '    Web belum merespons. Log:'; docker logs --tail 30 sajitepat_web; fi
done
docker compose ps
"@
$remote | & ssh $Server "tr -d '\r' | bash -s"
if ($LASTEXITCODE -ne 0) { throw "Deploy di server gagal. Lihat pesan di atas." }

Step "4/4 Selesai"
Write-Host "    Web + API (domain via Cloudflare Tunnel): arahkan ke http://localhost:$WebPort"
Write-Host "    Alternatif tanpa domain (Funnel):        sudo tailscale funnel --bg --https=10000 http://127.0.0.1:$WebPort"
Write-Host "    Cek URL publik:                          ssh $Server tailscale funnel status"
Write-Host "    Login AI untuk Scan (sekali saja):       ssh -t $Server docker exec -it sajitepat_api agy"
Remove-Item $archive -Force -ErrorAction SilentlyContinue
