@echo off
rem Deploy SajiTepat ke server dengan satu perintah. Contoh: deploy-server.bat
rem Opsi: deploy-server.bat -Server user@host -Dir ~/projects/sajitepat -Port 8090
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0deploy\push-to-server.ps1" %*
