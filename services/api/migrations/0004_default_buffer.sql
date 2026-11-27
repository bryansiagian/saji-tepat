-- Toko baru otomatis memakai cadangan produksi 5% (tidak lagi ditanyakan saat onboarding;
-- tetap bisa diubah di Pengaturan). Toko yang sudah ada tidak berubah.
ALTER TABLE stores ALTER COLUMN buffer_percent SET DEFAULT 5;
