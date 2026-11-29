-- Foto profil toko & foto menu (nama file di folder media; NULL = belum ada foto).
ALTER TABLE stores ADD COLUMN photo text;
ALTER TABLE menus  ADD COLUMN photo text;
