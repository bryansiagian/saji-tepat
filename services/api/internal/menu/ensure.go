package menu

import (
	"context"
	"strings"
	"unicode/utf8"

	"github.com/sajitepat/api/internal/db"
)

// NewMenu adalah menu yang belum terdaftar beserta kategori sarannya (AI/aturan, bisa diubah penjual).
type NewMenu struct {
	Name           string `json:"name"`
	Category       string `json:"category"`        // kosong = tanpa kategori
	CategoryExists bool   `json:"category_exists"` // kategori sudah ada di toko
}

// CleanName merapikan spasi nama menu; "" bila tidak valid.
func CleanName(s string) string {
	s = strings.Join(strings.Fields(s), " ")
	if s == "" || utf8.RuneCountInString(s) > 80 {
		return ""
	}
	return s
}

// Key adalah kunci pencocokan nama menu (tanpa beda huruf/spasi).
func Key(s string) string { return normalize(s) }

// CategoryNames mengembalikan nama kategori toko sesuai urutan tampil.
func CategoryNames(ctx context.Context, q db.DBTX, storeID string) ([]string, error) {
	rows, err := q.Query(ctx, `SELECT name FROM menu_categories WHERE store_id=$1 ORDER BY sort_order, lower(name)`, storeID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []string{}
	for rows.Next() {
		var n string
		if err := rows.Scan(&n); err != nil {
			return nil, err
		}
		out = append(out, n)
	}
	return out, rows.Err()
}

// EnsureResult melaporkan apa yang dibuat oleh EnsureMenus.
type EnsureResult struct {
	IDs               map[string]string // Key(nama) -> menu_id
	MenusCreated      int
	CategoriesCreated int
}

// EnsureMenus membuat (bila belum ada) kategori & menu baru di dalam transaksi.
// Menu yang ternyata sudah ada (mis. dibuat di antara pratinjau dan simpan) dipakai apa adanya.
func EnsureMenus(ctx context.Context, tx db.DBTX, storeID string, items []NewMenu) (EnsureResult, error) {
	res := EnsureResult{IDs: map[string]string{}}
	catIDs := map[string]string{}
	for _, it := range items {
		name := CleanName(it.Name)
		if name == "" {
			continue
		}
		var catID *string
		if cat := strings.Join(strings.Fields(it.Category), " "); cat != "" && utf8.RuneCountInString(cat) <= 40 {
			ck := strings.ToLower(cat)
			id, ok := catIDs[ck]
			if !ok {
				tag, err := tx.Exec(ctx, `INSERT INTO menu_categories (store_id, name, sort_order)
					VALUES ($1, $2, (SELECT COALESCE(max(sort_order), -1) + 1 FROM menu_categories WHERE store_id=$1))
					ON CONFLICT (store_id, lower(name)) DO NOTHING`, storeID, cat)
				if err != nil {
					return res, err
				}
				res.CategoriesCreated += int(tag.RowsAffected())
				if err := tx.QueryRow(ctx, `SELECT id FROM menu_categories WHERE store_id=$1 AND lower(name)=lower($2)`, storeID, cat).Scan(&id); err != nil {
					return res, err
				}
				catIDs[ck] = id
			}
			catID = &id
		}
		tag, err := tx.Exec(ctx, `INSERT INTO menus (store_id, name, category_id) VALUES ($1, $2, $3)
			ON CONFLICT (store_id, lower(name)) DO NOTHING`, storeID, name, catID)
		if err != nil {
			return res, err
		}
		res.MenusCreated += int(tag.RowsAffected())
		var id string
		if err := tx.QueryRow(ctx, `SELECT id FROM menus WHERE store_id=$1 AND lower(name)=lower($2)`, storeID, name).Scan(&id); err != nil {
			return res, err
		}
		res.IDs[Key(name)] = id
	}
	return res, nil
}
