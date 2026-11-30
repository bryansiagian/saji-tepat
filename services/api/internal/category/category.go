// Package category: CRUD kategori menu (mis. Makanan, Minuman) milik toko penjual,
// termasuk pengaturan urutan tampil.
package category

import (
	"context"
	"errors"
	"net/http"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/gin-gonic/gin"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/sajitepat/api/internal/audit"
	"github.com/sajitepat/api/internal/httpx"
	"github.com/sajitepat/api/internal/tenant"
)

type Handler struct{ Pool *pgxpool.Pool }

// SeedDefaults membuat kategori bawaan (Makanan, Minuman) untuk toko baru.
// Karena disimpan sebagai baris data biasa, penjual bebas mengedit, menghapus, atau menambah kategori lain.
func SeedDefaults(ctx context.Context, exec interface {
	Exec(context.Context, string, ...any) (pgconn.CommandTag, error)
}, storeID string) error {
	_, err := exec.Exec(ctx, `INSERT INTO menu_categories (store_id, name, sort_order)
		VALUES ($1, 'Makanan', 0), ($1, 'Minuman', 1)
		ON CONFLICT DO NOTHING`, storeID)
	return err
}

type Category struct {
	ID        string    `json:"id"`
	Name      string    `json:"name"`
	SortOrder int       `json:"sort_order"`
	MenuCount int       `json:"menu_count"`
	CreatedAt time.Time `json:"created_at"`
	UpdatedAt time.Time `json:"updated_at"`
}

const cols = `c.id, c.name, c.sort_order, (SELECT count(*) FROM menus m WHERE m.category_id = c.id), c.created_at, c.updated_at`

func scan(row interface{ Scan(...any) error }, k *Category) error {
	return row.Scan(&k.ID, &k.Name, &k.SortOrder, &k.MenuCount, &k.CreatedAt, &k.UpdatedAt)
}

func pgCode(err error, code string) bool {
	var pgErr *pgconn.PgError
	return errors.As(err, &pgErr) && pgErr.Code == code
}

func notFound(err error) bool { return errors.Is(err, pgx.ErrNoRows) || pgCode(err, "22P02") }

func dupErr() error {
	return httpx.Validation("Nama kategori sudah ada.", map[string]string{"name": "Nama kategori sudah dipakai di toko ini."})
}

func (h *Handler) List(c *gin.Context) {
	t := tenant.From(c)
	rows, err := h.Pool.Query(c, `SELECT `+cols+` FROM menu_categories c WHERE c.store_id=$1 ORDER BY c.sort_order, lower(c.name)`, t.StoreID)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	defer rows.Close()
	out := []Category{}
	for rows.Next() {
		var k Category
		if err := scan(rows, &k); err != nil {
			httpx.Fail(c, err)
			return
		}
		out = append(out, k)
	}
	if err := rows.Err(); err != nil {
		httpx.Fail(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"categories": out})
}

type req struct {
	Name *string `json:"name"`
}

func cleanName(name *string, required bool) (string, map[string]string) {
	if name == nil {
		if required {
			return "", map[string]string{"name": "Nama kategori wajib diisi."}
		}
		return "", nil
	}
	n := strings.Join(strings.Fields(*name), " ")
	if n == "" {
		return "", map[string]string{"name": "Nama kategori wajib diisi."}
	}
	if utf8.RuneCountInString(n) > 40 {
		return "", map[string]string{"name": "Nama kategori maksimal 40 karakter."}
	}
	return n, nil
}

// Create menambah kategori di urutan paling akhir.
func (h *Handler) Create(c *gin.Context) {
	t := tenant.From(c)
	var r req
	if err := httpx.BindJSON(c, &r); err != nil {
		httpx.Fail(c, err)
		return
	}
	name, f := cleanName(r.Name, true)
	if f != nil {
		httpx.Fail(c, httpx.Validation("Periksa kembali data kategori.", f))
		return
	}
	var k Category
	err := scan(h.Pool.QueryRow(c, `WITH c AS (
			INSERT INTO menu_categories (store_id, name, sort_order)
			VALUES ($1, $2, (SELECT COALESCE(max(sort_order), -1) + 1 FROM menu_categories WHERE store_id=$1))
			RETURNING *)
		SELECT `+cols+` FROM c`, t.StoreID, name), &k)
	if pgCode(err, "23505") {
		httpx.Fail(c, dupErr())
		return
	}
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	_ = audit.Log(c, h.Pool, t.StoreID, t.UserID, "category.create", map[string]any{"category_id": k.ID, "name": k.Name})
	c.JSON(http.StatusCreated, k)
}

// Patch mengganti nama kategori.
func (h *Handler) Patch(c *gin.Context) {
	t := tenant.From(c)
	var r req
	if err := httpx.BindJSON(c, &r); err != nil {
		httpx.Fail(c, err)
		return
	}
	name, f := cleanName(r.Name, true)
	if f != nil {
		httpx.Fail(c, httpx.Validation("Periksa kembali data kategori.", f))
		return
	}
	var k Category
	err := scan(h.Pool.QueryRow(c, `WITH c AS (
			UPDATE menu_categories SET name=$3, updated_at=now() WHERE id=$1 AND store_id=$2 RETURNING *)
		SELECT `+cols+` FROM c`, c.Param("id"), t.StoreID, name), &k)
	if notFound(err) {
		httpx.Fail(c, httpx.NotFound("Kategori tidak ditemukan."))
		return
	}
	if pgCode(err, "23505") {
		httpx.Fail(c, dupErr())
		return
	}
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	_ = audit.Log(c, h.Pool, t.StoreID, t.UserID, "category.update", map[string]any{"category_id": k.ID, "name": k.Name})
	c.JSON(http.StatusOK, k)
}

// Delete menghapus kategori; menu di dalamnya tetap ada tanpa kategori.
func (h *Handler) Delete(c *gin.Context) {
	t := tenant.From(c)
	tag, err := h.Pool.Exec(c, `DELETE FROM menu_categories WHERE id=$1 AND store_id=$2`, c.Param("id"), t.StoreID)
	if pgCode(err, "22P02") || err == nil && tag.RowsAffected() == 0 {
		httpx.Fail(c, httpx.NotFound("Kategori tidak ditemukan."))
		return
	}
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	_ = audit.Log(c, h.Pool, t.StoreID, t.UserID, "category.delete", map[string]any{"category_id": c.Param("id")})
	c.Status(http.StatusNoContent)
}

type reorderReq struct {
	IDs []string `json:"ids"`
}

// Reorder menyimpan urutan baru: ids berisi semua kategori toko dari atas ke bawah.
func (h *Handler) Reorder(c *gin.Context) {
	t := tenant.From(c)
	var r reorderReq
	if err := httpx.BindJSON(c, &r); err != nil {
		httpx.Fail(c, err)
		return
	}
	err := pgx.BeginFunc(c, h.Pool, func(tx pgx.Tx) error {
		for i, id := range r.IDs {
			tag, err := tx.Exec(c, `UPDATE menu_categories SET sort_order=$3, updated_at=now() WHERE id=$1 AND store_id=$2`, id, t.StoreID, i)
			if err != nil {
				return err
			}
			if tag.RowsAffected() == 0 {
				return pgx.ErrNoRows
			}
		}
		return nil
	})
	if notFound(err) {
		httpx.Fail(c, httpx.NotFound("Kategori tidak ditemukan."))
		return
	}
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	h.List(c)
}
