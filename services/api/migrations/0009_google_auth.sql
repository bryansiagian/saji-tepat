-- Dukungan masuk/daftar dengan Google serta tautan akun Google untuk akun lama.
ALTER TABLE users
    ALTER COLUMN password_hash DROP NOT NULL,
    ADD COLUMN IF NOT EXISTS google_sub text,
    ADD COLUMN IF NOT EXISTS google_email text;

CREATE UNIQUE INDEX IF NOT EXISTS users_google_sub_uq
    ON users (google_sub)
    WHERE google_sub IS NOT NULL;
