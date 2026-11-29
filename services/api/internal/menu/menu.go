// Package menu: CRUD menu dan alias nama menu, selalu dibatasi pada toko penjual.
package menu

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
	"github.com/sajitepat/api/internal/db"
	"github.com/sajitepat/api/internal/httpx"
	"github.com/sajitepat/api/internal/media"
	"github.com/sajitepat/api/internal/tenant"
)

type Handler struct {
	Pool  *pgxpool.Pool
	Media *media.Store
}

type Menu struct {
	ID                string    `json:"id"`
	Name              string    `json:"name"`
	Unit              string    `json:"unit"`
	PriceIDR          *int64    `json:"price_idr"`
	CostPerPortionIDR *int64    `json:"cost_per_portion_idr"`
	Capacity          *int      `json:"capacity"`
	Active            bool      `json:"active"`
	CategoryID        *string   `json:"category_id"`
	CategoryName      *string   `json:"category_name"`
	PhotoURL          *string   `json:"photo_url"` // foto makanan (/media/...), nil = belum ada
	Aliases           []Alias   `json:"aliases"`
	RecordCount       int       `json:"record_count"`
	CreatedAt         time.Time `json:"created_at"`
	UpdatedAt         time.Time `json:"updated_at"`
}

type Alias struct {
	ID     string `json:"id"`
	MenuID string `json:"menu_id"`
	Alias  string `json:"alias"`
}

const cols = `m.id, m.name, m.unit, m.price_idr, m.cost_per_portion_idr, m.capacity, m.active, m.created_at, m.updated_at,
	(SELECT count(*) FROM daily_records d WHERE d.menu_id = m.id),
	m.category_id, (SELECT k.name FROM menu_categories k WHERE k.id = m.category_id), m.photo`

func scanMenu(row interface{ Scan(...any) error }, m *Menu) error {
	var photo *string
	err := row.Scan(&m.ID, &m.Name, &m.Unit, &m.PriceIDR, &m.CostPerPortionIDR, &m.Capacity, &m.Active, &m.CreatedAt, &m.UpdatedAt, &m.RecordCount,
		&m.CategoryID, &m.CategoryName, &photo)
	m.PhotoURL = media.URL(photo)
	return err
}

func (h *Handler) List(c *gin.Context) {
	t := tenant.From(c)
	q := `SELECT ` + cols + ` FROM menus m WHERE m.store_id=$1`
	if c.Query("active") == "true" {
		q += ` AND m.active`
	}
	// Urut per kategori (sesuai urutan yang diatur penjual), menu tanpa kategori paling akhir.
	q += ` ORDER BY (SELECT k.sort_order FROM menu_categories k WHERE k.id = m.category_id) NULLS LAST, m.active DESC, lower(m.name)`
	rows, err := h.Pool.Query(c, q, t.StoreID)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	defer rows.Close()
	out := []Menu{}
	idx := map[string]int{}
	for rows.Next() {
		var m Menu
		if err := scanMenu(rows, &m); err != nil {
			httpx.Fail(c, err)
			return
		}
		m.Aliases = []Alias{}
		idx[m.ID] = len(out)
		out = append(out, m)
	}
	rows.Close()
	arows, err := h.Pool.Query(c, `SELECT id, menu_id, alias FROM menu_aliases WHERE store_id=$1 ORDER BY lower(alias)`, t.StoreID)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	defer arows.Close()
	for arows.Next() {
		var a Alias
		if err := arows.Scan(&a.ID, &a.MenuID, &a.Alias); err != nil {
			httpx.Fail(c, err)
			return
		}
		if i, ok := idx[a.MenuID]; ok {
			out[i].Aliases = append(out[i].Aliases, a)
		}
	}
	c.JSON(http.StatusOK, gin.H{"menus": out})
}

type menuReq struct {
	Name              *string `json:"name"`
	PriceIDR          *int64  `json:"price_idr"`
	CostPerPortionIDR *int64  `json:"cost_per_portion_idr"`
	Capacity          *int    `json:"capacity"`
	Active            *bool   `json:"active"`
	CategoryID        *string `json:"category_id"`
	// Clear* mengosongkan nilai opsional (karena null di JSON tidak dapat dibedakan dari "tidak dikirim").
	ClearPrice    bool `json:"clear_price"`
	ClearCost     bool `json:"clear_cost"`
	ClearCapacity bool `json:"clear_capacity"`
	ClearCategory bool `json:"clear_category"`
}

// checkCategory memastikan kategori (bila diisi) milik toko ini.
func (h *Handler) checkCategory(c *gin.Context, storeID string, req *menuReq) error {
	if req.CategoryID != nil && *req.CategoryID == "" {
		req.CategoryID = nil
		req.ClearCategory = true
	}
	if req.CategoryID == nil {
		return nil
	}
	var ok bool
	err := h.Pool.QueryRow(c, `SELECT EXISTS(SELECT 1 FROM menu_categories WHERE id=$1 AND store_id=$2)`, *req.CategoryID, storeID).Scan(&ok)
	if isInvalidUUID(err) || err == nil && !ok {
		return httpx.Validation("Kategori tidak ditemukan.", map[string]string{"category_id": "Pilih kategori yang tersedia."})
	}
	return err
}

func validate(req *menuReq, creating bool) map[string]string {
	f := map[string]string{}
	if req.Name != nil {
		n := strings.Join(strings.Fields(*req.Name), " ")
		req.Name = &n
	}
	if creating && (req.Name == nil || *req.Name == "") || req.Name != nil && *req.Name == "" {
		f["name"] = "Nama menu wajib diisi."
	} else if req.Name != nil && utf8.RuneCountInString(*req.Name) > 80 {
		f["name"] = "Nama menu maksimal 80 karakter."
	}
	if req.PriceIDR != nil && *req.PriceIDR < 0 {
		f["price_idr"] = "Harga tidak boleh negatif."
	}
	if req.CostPerPortionIDR != nil && *req.CostPerPortionIDR < 0 {
		f["cost_per_portion_idr"] = "Biaya bahan tidak boleh negatif."
	}
	if req.Capacity != nil && (*req.Capacity < 0 || *req.Capacity > 100000) {
		f["capacity"] = "Kapasitas harus 0–100.000 porsi."
	}
	return f
}

func duplicateName(err error) bool {
	var pgErr *pgconn.PgError
	return errors.As(err, &pgErr) && pgErr.Code == "23505"
}

func (h *Handler) Create(c *gin.Context) {
	t := tenant.From(c)
	var req menuReq
	if err := httpx.BindJSON(c, &req); err != nil {
		httpx.Fail(c, err)
		return
	}
	if f := validate(&req, true); len(f) > 0 {
		httpx.Fail(c, httpx.Validation("Periksa kembali data menu.", f))
		return
	}
	if err := h.checkCategory(c, t.StoreID, &req); err != nil {
		httpx.Fail(c, err)
		return
	}
	active := true
	if req.Active != nil {
		active = *req.Active
	}
	var m Menu
	err := scanMenu(h.Pool.QueryRow(c, `WITH m AS (
			INSERT INTO menus (store_id, name, price_idr, cost_per_portion_idr, capacity, active, category_id)
			VALUES ($1,$2,$3,$4,$5,$6,$7) RETURNING *)
		SELECT `+cols+` FROM m`, t.StoreID, *req.Name, req.PriceIDR, req.CostPerPortionIDR, req.Capacity, active, req.CategoryID), &m)
	if duplicateName(err) {
		httpx.Fail(c, httpx.Validation("Nama menu sudah ada.", map[string]string{"name": "Nama menu sudah dipakai di toko ini."}))
		return
	}
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	m.Aliases = []Alias{}
	_ = audit.Log(c, h.Pool, t.StoreID, t.UserID, "menu.create", map[string]any{"menu_id": m.ID, "name": m.Name})
	c.JSON(http.StatusCreated, m)
}

func (h *Handler) Patch(c *gin.Context) {
	t := tenant.From(c)
	var req menuReq
	if err := httpx.BindJSON(c, &req); err != nil {
		httpx.Fail(c, err)
		return
	}
	if f := validate(&req, false); len(f) > 0 {
		httpx.Fail(c, httpx.Validation("Periksa kembali data menu.", f))
		return
	}
	if err := h.checkCategory(c, t.StoreID, &req); err != nil {
		httpx.Fail(c, err)
		return
	}
	var m Menu
	err := scanMenu(h.Pool.QueryRow(c, `WITH m AS (
			UPDATE menus SET
				name = COALESCE($3, name),
				price_idr = CASE WHEN $7 THEN NULL ELSE COALESCE($4, price_idr) END,
				cost_per_portion_idr = CASE WHEN $8 THEN NULL ELSE COALESCE($5, cost_per_portion_idr) END,
				capacity = CASE WHEN $9 THEN NULL ELSE COALESCE($6, capacity) END,
				active = COALESCE($10, active),
				category_id = CASE WHEN $11 THEN NULL ELSE COALESCE($12::uuid, category_id) END,
				updated_at = now()
			WHERE id=$1 AND store_id=$2 RETURNING *)
		SELECT `+cols+` FROM m`, c.Param("id"), t.StoreID, req.Name, req.PriceIDR, req.CostPerPortionIDR, req.Capacity,
		req.ClearPrice, req.ClearCost, req.ClearCapacity, req.Active, req.ClearCategory, req.CategoryID), &m)
	if errors.Is(err, pgx.ErrNoRows) || isInvalidUUID(err) {
		httpx.Fail(c, httpx.NotFound("Menu tidak ditemukan."))
		return
	}
	if duplicateName(err) {
		httpx.Fail(c, httpx.Validation("Nama menu sudah ada.", map[string]string{"name": "Nama menu sudah dipakai di toko ini."}))
		return
	}
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	m.Aliases = []Alias{}
	_ = audit.Log(c, h.Pool, t.StoreID, t.UserID, "menu.update", map[string]any{"menu_id": m.ID})
	c.JSON(http.StatusOK, m)
}

// Delete: menu yang sudah punya riwayat hanya dinonaktifkan agar histori tidak hilang.
func (h *Handler) Delete(c *gin.Context) {
	t := tenant.From(c)
	id := c.Param("id")
	var records int
	err := h.Pool.QueryRow(c, `SELECT (SELECT count(*) FROM daily_records WHERE menu_id=m.id) FROM menus m WHERE m.id=$1 AND m.store_id=$2`,
		id, t.StoreID).Scan(&records)
	if errors.Is(err, pgx.ErrNoRows) || isInvalidUUID(err) {
		httpx.Fail(c, httpx.NotFound("Menu tidak ditemukan."))
		return
	}
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	result := "deleted"
	if records > 0 {
		_, err = h.Pool.Exec(c, `UPDATE menus SET active=false, updated_at=now() WHERE id=$1 AND store_id=$2`, id, t.StoreID)
		result = "deactivated"
	} else {
		var photo *string
		err = h.Pool.QueryRow(c, `DELETE FROM menus WHERE id=$1 AND store_id=$2 RETURNING photo`, id, t.StoreID).Scan(&photo)
		if err == nil {
			h.Media.Remove(photo)
		}
	}
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	_ = audit.Log(c, h.Pool, t.StoreID, t.UserID, "menu."+result, map[string]any{"menu_id": id})
	c.JSON(http.StatusOK, gin.H{"result": result})
}

// PutPhoto mengunggah/mengganti foto menu (multipart field "photo").
func (h *Handler) PutPhoto(c *gin.Context) {
	t := tenant.From(c)
	var old *string
	err := h.Pool.QueryRow(c, `SELECT photo FROM menus WHERE id=$1 AND store_id=$2`, c.Param("id"), t.StoreID).Scan(&old)
	if errors.Is(err, pgx.ErrNoRows) || isInvalidUUID(err) {
		httpx.Fail(c, httpx.NotFound("Menu tidak ditemukan."))
		return
	}
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	name, err := h.Media.Receive(c)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	var m Menu
	if err := scanMenu(h.Pool.QueryRow(c, `WITH m AS (
			UPDATE menus SET photo=$3, updated_at=now() WHERE id=$1 AND store_id=$2 RETURNING *)
		SELECT `+cols+` FROM m`, c.Param("id"), t.StoreID, name), &m); err != nil {
		h.Media.Remove(&name)
		httpx.Fail(c, err)
		return
	}
	h.Media.Remove(old)
	m.Aliases = []Alias{}
	_ = audit.Log(c, h.Pool, t.StoreID, t.UserID, "menu.photo_update", map[string]any{"menu_id": m.ID})
	c.JSON(http.StatusOK, m)
}

// DeletePhoto menghapus foto menu.
func (h *Handler) DeletePhoto(c *gin.Context) {
	t := tenant.From(c)
	var old *string
	err := h.Pool.QueryRow(c, `SELECT photo FROM menus WHERE id=$1 AND store_id=$2`, c.Param("id"), t.StoreID).Scan(&old)
	if errors.Is(err, pgx.ErrNoRows) || isInvalidUUID(err) {
		httpx.Fail(c, httpx.NotFound("Menu tidak ditemukan."))
		return
	}
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	var m Menu
	if err := scanMenu(h.Pool.QueryRow(c, `WITH m AS (
			UPDATE menus SET photo=NULL, updated_at=now() WHERE id=$1 AND store_id=$2 RETURNING *)
		SELECT `+cols+` FROM m`, c.Param("id"), t.StoreID), &m); err != nil {
		httpx.Fail(c, err)
		return
	}
	h.Media.Remove(old)
	m.Aliases = []Alias{}
	c.JSON(http.StatusOK, m)
}

type aliasReq struct {
	Alias string `json:"alias"`
}

func (h *Handler) AddAlias(c *gin.Context) {
	t := tenant.From(c)
	var req aliasReq
	if err := httpx.BindJSON(c, &req); err != nil {
		httpx.Fail(c, err)
		return
	}
	alias := strings.Join(strings.Fields(req.Alias), " ")
	if alias == "" || utf8.RuneCountInString(alias) > 40 {
		httpx.Fail(c, httpx.Validation("Alias tidak valid.", map[string]string{"alias": "Alias wajib diisi (maks. 40 karakter)."}))
		return
	}
	var a Alias
	err := h.Pool.QueryRow(c, `INSERT INTO menu_aliases (store_id, menu_id, alias)
		SELECT store_id, id, $3 FROM menus WHERE id=$1 AND store_id=$2
		RETURNING id, menu_id, alias`, c.Param("id"), t.StoreID, alias).Scan(&a.ID, &a.MenuID, &a.Alias)
	if errors.Is(err, pgx.ErrNoRows) || isInvalidUUID(err) {
		httpx.Fail(c, httpx.NotFound("Menu tidak ditemukan."))
		return
	}
	if duplicateName(err) {
		httpx.Fail(c, httpx.Validation("Alias sudah dipakai.", map[string]string{"alias": "Alias ini sudah dipakai menu lain."}))
		return
	}
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	c.JSON(http.StatusCreated, a)
}

func (h *Handler) DeleteAlias(c *gin.Context) {
	t := tenant.From(c)
	tag, err := h.Pool.Exec(c, `DELETE FROM menu_aliases WHERE id=$1 AND store_id=$2`, c.Param("id"), t.StoreID)
	if isInvalidUUID(err) || err == nil && tag.RowsAffected() == 0 {
		httpx.Fail(c, httpx.NotFound("Alias tidak ditemukan."))
		return
	}
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	c.Status(http.StatusNoContent)
}

func isInvalidUUID(err error) bool {
	var pgErr *pgconn.PgError
	return errors.As(err, &pgErr) && pgErr.Code == "22P02"
}

// IsInvalidUUID diekspor untuk dipakai paket lain.
func IsInvalidUUID(err error) bool { return isInvalidUUID(err) }

// Resolver mencocokkan nama menu/alias (case-insensitive) ke menu toko.
type Resolver struct {
	byName map[string]Ref
	list   []Ref
}

type Ref struct {
	ID       string
	Name     string
	Active   bool
	ViaAlias bool
}

func normalize(s string) string { return strings.ToLower(strings.Join(strings.Fields(s), " ")) }

func LoadResolver(ctx context.Context, q db.DBTX, storeID string) (*Resolver, error) {
	r := &Resolver{byName: map[string]Ref{}}
	rows, err := q.Query(ctx, `SELECT id, name, active FROM menus WHERE store_id=$1`, storeID)
	if err != nil {
		return nil, err
	}
	for rows.Next() {
		var ref Ref
		if err := rows.Scan(&ref.ID, &ref.Name, &ref.Active); err != nil {
			rows.Close()
			return nil, err
		}
		r.byName[normalize(ref.Name)] = ref
		r.list = append(r.list, ref)
	}
	rows.Close()
	rows, err = q.Query(ctx, `SELECT a.alias, m.id, m.name, m.active FROM menu_aliases a JOIN menus m ON m.id=a.menu_id WHERE a.store_id=$1`, storeID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	for rows.Next() {
		var alias string
		ref := Ref{ViaAlias: true}
		if err := rows.Scan(&alias, &ref.ID, &ref.Name, &ref.Active); err != nil {
			return nil, err
		}
		if _, exists := r.byName[normalize(alias)]; !exists {
			r.byName[normalize(alias)] = ref
		}
	}
	return r, rows.Err()
}

// Resolve mengembalikan menu untuk nama/alias, atau false bila tidak dikenal.
func (r *Resolver) Resolve(name string) (Ref, bool) {
	ref, ok := r.byName[normalize(name)]
	return ref, ok
}

// ByID mencari menu milik toko berdasarkan ID.
func (r *Resolver) ByID(id string) (Ref, bool) {
	for _, ref := range r.list {
		if ref.ID == id {
			return ref, true
		}
	}
	return Ref{}, false
}
