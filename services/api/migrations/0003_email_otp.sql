-- Kode OTP verifikasi email (mis. saat pendaftaran). Kode disimpan sebagai HMAC, bukan teks asli.
CREATE TABLE email_otps (
    id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    email       text NOT NULL,
    purpose     text NOT NULL CHECK (purpose IN ('register')),
    code_hash   text NOT NULL,
    attempts    integer NOT NULL DEFAULT 0,
    expires_at  timestamptz NOT NULL,
    consumed_at timestamptz,
    created_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX email_otps_lookup_idx ON email_otps (lower(email), purpose, created_at DESC);
