# Kirim konfigurasi (.env) ke server TANPA mengirim ulang kode, lalu jalankan ulang API.
#
#   push-env.bat                              (dari folder root repo)
#   push-env.bat -Cors "https://sajitepat.vercel.app,http://localhost:5173"
#
# .env laptop (services/api/.env) adalah konfigurasi DEVELOPMENT, jadi TIDAK disalin mentah.
# Yang diambil hanya nilai yang aman untuk server: SMTP (OTP), AI/Vision, Gemini, kuota.
# Nilai khusus laptop (AGY_PATH Windows, UPLOAD_DIR, DATABASE_URL, APP_ENV, JWT contoh) diabaikan.
# Di server:
#   - POSTGRES_PASSWORD lama DIPERTAHANKAN (database sudah dibuat dengan password itu).
#   - JWT_SECRET lama dipertahankan, kecuali masih nilai contoh/pendek -> diganti acak.
#   - .env lama dicadangkan ke deploy/.env.bak.<waktu>.
param(
  [string]$Server = "glory@TA-Server-Tailscale",
  [string]$Dir = "~/projects/sajitepat",
  [int]$Port = 8090,
  [string]$Cors = "*"
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$localEnv = Join-Path $root "services\api\.env"
if (-not (Test-Path $localEnv)) { throw "Tidak menemukan $localEnv" }

# Kunci yang boleh dibawa ke server (urutan = urutan di file).
$keep = @(
  "TOKEN_TTL_HOURS", "MAX_UPLOAD_MB",
  "VISION_ENABLED", "VISION_PROVIDER", "AGY_MODEL", "VISION_TIMEOUT_SECONDS",
  "VISION_DAILY_LIMIT_PER_STORE", "VISION_IMAGE_RETENTION_DAYS",
  "GEMINI_API_KEY", "GEMINI_MODEL",
  "SMTP_HOST", "SMTP_PORT", "SMTP_USERNAME", "SMTP_PASSWORD", "SMTP_FROM", "SMTP_FROM_NAME", "OTP_TTL_MINUTES"
)
$vals = [ordered]@{}
foreach ($line in Get-Content $localEnv) {
  if ($line -match '^\s*([A-Z0-9_]+)\s*=\s*(.*)$' -and $keep -contains $Matches[1]) {
    $v = $Matches[2].Trim().Trim('"', "'")
    if ($Matches[1] -eq "SMTP_PASSWORD") { $v = $v -replace '\s', '' }
    $vals[$Matches[1]] = $v
  }
}
if (-not $vals["SMTP_USERNAME"] -or -not $vals["SMTP_PASSWORD"]) {
  throw "SMTP_USERNAME/SMTP_PASSWORD kosong di services/api/.env. Wajib diisi untuk server (OTP pendaftaran)."
}
$lines = @("CORS_ALLOWED_ORIGINS=$Cors")
foreach ($k in $keep) { if ($vals.Contains($k)) { $lines += "$k=$($vals[$k])" } }
$body = ($lines -join "`n")
if ($body -match '[^\x00-\x7F]') { throw "Ada karakter non-ASCII di nilai .env; hapus dulu." }

Write-Host ""
Write-Host "==> Kunci yang dikirim ke server (nilai rahasia disembunyikan):" -ForegroundColor Green
foreach ($l in $lines) {
  $k = $l.Split("=")[0]
  if ($k -match 'PASSWORD|KEY') { Write-Host "    $k=********" } else { Write-Host "    $l" }
}

$remote = @"
set -e
cd $Dir/deploy
PG=''
JWT=''
if [ -f .env ]; then
  sed -i 's/\r`$//' .env
  PG=`$(grep -E '^POSTGRES_PASSWORD=' .env | head -1 | cut -d= -f2-)
  JWT=`$(grep -E '^JWT_SECRET=' .env | head -1 | cut -d= -f2-)
  cp .env .env.bak.`$(date +%Y%m%d-%H%M%S)
fi
if [ -z "`$PG" ]; then PG=`$(openssl rand -hex 24); echo '    POSTGRES_PASSWORD baru dibuat'; else echo '    POSTGRES_PASSWORD lama dipertahankan'; fi
case "`$JWT" in ''|*dev-only*|*ganti*|*replace*) JWT='';; esac
if [ `${#JWT} -lt 32 ]; then JWT=`$(openssl rand -hex 32); echo '    JWT_SECRET baru dibuat (sesi login lama perlu masuk ulang)'; else echo '    JWT_SECRET lama dipertahankan'; fi
{
  echo "POSTGRES_PASSWORD=`$PG"
  echo "JWT_SECRET=`$JWT"
  cat <<'ENVEOF'
$body
ENVEOF
} > .env.new
mv .env.new .env
chmod 600 .env
echo '    deploy/.env diperbarui, menjalankan ulang API...'
docker compose up -d
for i in `$(seq 1 45); do
  if curl -fsS http://127.0.0.1:$Port/healthz; then echo; echo '    API OK'; exit 0; fi
  sleep 2
done
echo '    API belum sehat. Log terakhir:'
docker logs --tail 40 sajitepat_api
exit 1
"@
Write-Host ""
Write-Host "==> Mengirim ke $Server" -ForegroundColor Green
$remote | & ssh $Server "tr -d '\r' | bash -s"
if ($LASTEXITCODE -ne 0) { throw "Gagal memperbarui .env di server. Lihat pesan di atas." }
