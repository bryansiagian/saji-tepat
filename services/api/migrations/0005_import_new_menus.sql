-- Saran menu baru (beserta kategori tebakan AI/aturan) untuk impor CSV yang menyebut menu belum terdaftar.
-- Disimpan saat pratinjau; menu & kategori baru dibuat hanya ketika penjual menekan Simpan.
ALTER TABLE imports ADD COLUMN new_menus jsonb NOT NULL DEFAULT '[]'::jsonb;
