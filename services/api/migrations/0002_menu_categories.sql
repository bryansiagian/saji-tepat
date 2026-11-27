-- Kategori menu (mis. Makanan, Minuman) yang dibuat sendiri oleh penjual.
-- sort_order menentukan urutan tampil kategori di daftar menu & rencana produksi.
CREATE TABLE menu_categories (
    id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    store_id   uuid NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
    name       text NOT NULL,
    sort_order integer NOT NULL DEFAULT 0,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX menu_categories_store_name_uq ON menu_categories (store_id, lower(name));
CREATE INDEX menu_categories_store_order_idx ON menu_categories (store_id, sort_order);

-- Menu boleh tanpa kategori. Bila kategori dihapus, menu tetap ada (kategori jadi kosong).
ALTER TABLE menus ADD COLUMN category_id uuid REFERENCES menu_categories(id) ON DELETE SET NULL;
CREATE INDEX menus_category_idx ON menus (category_id);
