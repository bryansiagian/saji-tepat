-- Scan multi-halaman: satu scan bisa berisi beberapa foto halaman buku.
-- image_path/image_mime tetap menunjuk halaman 1 (kompatibel dengan data lama).
ALTER TABLE ledger_scans
    ADD COLUMN pages      jsonb   NOT NULL DEFAULT '[]'::jsonb, -- [{"path": "...", "mime": "image/jpeg"}]
    ADD COLUMN page_count integer NOT NULL DEFAULT 1 CHECK (page_count BETWEEN 1 AND 20),
    ADD COLUMN pages_done integer NOT NULL DEFAULT 0;
