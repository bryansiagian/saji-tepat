-- Tambahkan kategori bawaan (Makanan, Minuman) sekali saja bagi toko yang belum punya kategori.
-- Penjual tetap bebas mengedit, menghapus, mengurutkan, maupun menambah kategori lain.
INSERT INTO menu_categories (store_id, name, sort_order)
SELECT s.id, d.name, d.sort_order
FROM stores s
CROSS JOIN (VALUES ('Makanan', 0), ('Minuman', 1)) AS d(name, sort_order)
WHERE NOT EXISTS (
    SELECT 1 FROM menu_categories mc WHERE mc.store_id = s.id
)
ON CONFLICT DO NOTHING;
