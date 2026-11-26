# ADR 0001 — Go modular monolith + PostgreSQL

**Konteks.** Dua klien (Flutter, Vue) harus memakai aturan bisnis yang sama; tim kecil, tenggat 5 hari.

**Keputusan.** Satu layanan Go (Gin + pgx) berisi paket per domain (`auth`, `store`, `menu`, `history`,
`importcsv`, `recommendation`, `report`, `ledger`, `audit`). Migrasi SQL disematkan ke binary dan dijalankan
saat start. Isolasi tenant ditegakkan di middleware: `store_id` selalu diambil dari sesi, tidak pernah dari klien.

**Konsekuensi.** Deploy sederhana (satu container + Postgres). Tidak ada microservice/queue; pemrosesan scan
berjalan sebagai goroutine dengan batas konkurensi, dan scan yang macet ditandai gagal oleh tugas perawatan.
