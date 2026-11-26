-- SajiTepat — skema awal (P0 + P1). Satu aktor: penjual/pengelola.
-- Semua tabel bisnis memiliki store_id; isolasi tenant ditegakkan di API.

CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE users (
    id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    email         text NOT NULL,
    name          text NOT NULL,
    password_hash text NOT NULL,
    created_at    timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX users_email_uq ON users (lower(email));

-- Sesi login (JWT memuat id sesi agar logout bisa mencabut token).
CREATE TABLE sessions (
    id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id    uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    created_at timestamptz NOT NULL DEFAULT now(),
    expires_at timestamptz NOT NULL,
    revoked_at timestamptz
);
CREATE INDEX sessions_user_idx ON sessions (user_id);

-- MVP: satu toko per pemilik.
CREATE TABLE stores (
    id                    uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    owner_user_id         uuid NOT NULL UNIQUE REFERENCES users(id) ON DELETE CASCADE,
    name                  text NOT NULL,
    timezone              text NOT NULL DEFAULT 'Asia/Jakarta',
    buffer_percent        integer NOT NULL DEFAULT 0 CHECK (buffer_percent BETWEEN 0 AND 100),
    onboarding_done       boolean NOT NULL DEFAULT false,
    created_at            timestamptz NOT NULL DEFAULT now(),
    updated_at            timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE menus (
    id                   uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    store_id             uuid NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
    name                 text NOT NULL,
    unit                 text NOT NULL DEFAULT 'porsi',
    price_idr            bigint CHECK (price_idr IS NULL OR price_idr >= 0),
    cost_per_portion_idr bigint CHECK (cost_per_portion_idr IS NULL OR cost_per_portion_idr >= 0),
    capacity             integer CHECK (capacity IS NULL OR capacity >= 0),
    active               boolean NOT NULL DEFAULT true,
    created_at           timestamptz NOT NULL DEFAULT now(),
    updated_at           timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX menus_store_name_uq ON menus (store_id, lower(name));

-- Alias nama menu dari buku catatan (mis. "NG" -> Nasi Goreng).
CREATE TABLE menu_aliases (
    id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    store_id   uuid NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
    menu_id    uuid NOT NULL REFERENCES menus(id) ON DELETE CASCADE,
    alias      text NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX menu_aliases_store_alias_uq ON menu_aliases (store_id, lower(alias));

-- Rekap harian: satu baris final per menu per tanggal lokal toko.
-- NULL = tidak diketahui; 0 = diketahui nol.
CREATE TABLE daily_records (
    id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    store_id      uuid NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
    menu_id       uuid NOT NULL REFERENCES menus(id) ON DELETE CASCADE,
    business_date date NOT NULL,
    produced      integer CHECK (produced IS NULL OR produced >= 0),
    sold          integer CHECK (sold IS NULL OR sold >= 0),
    wasted        integer CHECK (wasted IS NULL OR wasted >= 0),
    stockout      boolean,
    is_closed     boolean NOT NULL DEFAULT false,
    note          text,
    source        text NOT NULL CHECK (source IN ('manual', 'csv', 'vision_confirmed')),
    created_by    uuid REFERENCES users(id) ON DELETE SET NULL,
    updated_by    uuid REFERENCES users(id) ON DELETE SET NULL,
    created_at    timestamptz NOT NULL DEFAULT now(),
    updated_at    timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT daily_sold_le_produced CHECK (sold IS NULL OR produced IS NULL OR sold <= produced),
    CONSTRAINT daily_wasted_le_unsold CHECK (wasted IS NULL OR produced IS NULL OR sold IS NULL OR wasted <= produced - sold),
    CONSTRAINT daily_wasted_le_produced CHECK (wasted IS NULL OR produced IS NULL OR wasted <= produced)
);
CREATE UNIQUE INDEX daily_records_uq ON daily_records (store_id, menu_id, business_date);
CREATE INDEX daily_records_store_date_idx ON daily_records (store_id, business_date);

-- Staging impor CSV: baris tidak langsung menjadi rekap sebelum konfirmasi.
CREATE TABLE imports (
    id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    store_id     uuid NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
    type         text NOT NULL CHECK (type IN ('csv')),
    status       text NOT NULL CHECK (status IN ('preview', 'committed', 'cancelled')),
    filename     text,
    mapping      jsonb NOT NULL DEFAULT '{}'::jsonb,
    summary      jsonb NOT NULL DEFAULT '{}'::jsonb,
    created_by   uuid REFERENCES users(id) ON DELETE SET NULL,
    created_at   timestamptz NOT NULL DEFAULT now(),
    committed_at timestamptz
);
CREATE INDEX imports_store_idx ON imports (store_id, created_at DESC);

CREATE TABLE import_rows (
    id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    import_id  uuid NOT NULL REFERENCES imports(id) ON DELETE CASCADE,
    row_number integer NOT NULL,
    raw        jsonb NOT NULL,
    parsed     jsonb,
    errors     jsonb NOT NULL DEFAULT '[]'::jsonb,
    duplicate  boolean NOT NULL DEFAULT false,
    UNIQUE (import_id, row_number)
);

-- Smart Ledger Scan: hasil AI selalu draft sampai dikonfirmasi penjual.
CREATE TABLE ledger_scans (
    id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    store_id      uuid NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
    image_path    text,
    image_mime    text,
    provider      text NOT NULL,
    status        text NOT NULL CHECK (status IN ('processing', 'needs_review', 'failed', 'confirmed', 'discarded')),
    error_message text,
    result        jsonb,
    corrections   jsonb,
    duration_ms   integer,
    created_by    uuid REFERENCES users(id) ON DELETE SET NULL,
    created_at    timestamptz NOT NULL DEFAULT now(),
    finished_at   timestamptz,
    confirmed_at  timestamptz,
    expires_at    timestamptz NOT NULL
);
CREATE INDEX ledger_scans_store_idx ON ledger_scans (store_id, created_at DESC);

-- Snapshot rekomendasi yang dapat direproduksi + keputusan penjual.
CREATE TABLE recommendations (
    id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    store_id        uuid NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
    menu_id         uuid NOT NULL REFERENCES menus(id) ON DELETE CASCADE,
    target_date     date NOT NULL,
    method          text NOT NULL,
    model_version   text NOT NULL,
    predicted       numeric(10,2),
    recommended     integer,
    final_quantity  integer CHECK (final_quantity IS NULL OR final_quantity >= 0),
    overridden      boolean NOT NULL DEFAULT false,
    override_reason text,
    rationale       jsonb NOT NULL DEFAULT '{}'::jsonb,
    generated_at    timestamptz NOT NULL DEFAULT now(),
    decided_at      timestamptz,
    decided_by      uuid REFERENCES users(id) ON DELETE SET NULL
);
CREATE UNIQUE INDEX recommendations_uq ON recommendations (store_id, menu_id, target_date);

CREATE TABLE audit_events (
    id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    store_id      uuid REFERENCES stores(id) ON DELETE CASCADE,
    actor_user_id uuid REFERENCES users(id) ON DELETE SET NULL,
    type          text NOT NULL,
    metadata      jsonb NOT NULL DEFAULT '{}'::jsonb,
    created_at    timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX audit_events_store_idx ON audit_events (store_id, created_at DESC);
