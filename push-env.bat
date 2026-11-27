@echo off
rem Kirim konfigurasi .env ke server (tanpa kirim ulang kode) lalu restart API.
rem Contoh: push-env.bat   atau   push-env.bat -Cors "https://sajitepat.vercel.app"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0deploy\push-env.ps1" %*
