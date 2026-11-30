-- Preferensi tampilan perkiraan omzet per toko (default: tidak ditampilkan).
ALTER TABLE stores
    ADD COLUMN IF NOT EXISTS show_revenue boolean NOT NULL DEFAULT false;
