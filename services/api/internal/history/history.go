package history

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/sajitepat/api/internal/audit"
	"github.com/sajitepat/api/internal/db"
	"github.com/sajitepat/api/internal/httpx"
	"github.com/sajitepat/api/internal/menu"
	"github.com/sajitepat/api/internal/tenant"
)

type Record struct {
	ID                 string    `json:"id"`
	MenuID             string    `json:"menu_id"`
	MenuName           string    `json:"menu_name"`
	BusinessDate       string    `json:"business_date"`
	Produced           *int      `json:"produced"`
	Sold               *int      `json:"sold"`
	Wasted             *int      `json:"wasted"`
	Stockout           *bool     `json:"stockout"`
	IsClosed           bool      `json:"is_closed"`
	Note               *string   `json:"note"`
	Source             string    `json:"source"`
	Unsold             *int      `json:"unsold"`
	RemainingNonWasted *int      `json:"remaining_non_wasted"`
	UpdatedAt          time.Time `json:"updated_at"`
}

type Handler struct{ Pool *pgxpool.Pool }

func (h *Handler) List(c *gin.Context) {
	t := tenant.From(c)
	today := t.Today()
	from, to := today.AddDate(0, 0, -30), today
	if v := c.Query("from"); v != "" {
		d, ok := ParseDate(v)
		if !ok {
			httpx.Fail(c, httpx.BadRequest("Parameter from harus YYYY-MM-DD."))
			return
		}
		from = d
	}
	if v := c.Query("to"); v != "" {
		d, ok := ParseDate(v)
		if !ok {
			httpx.Fail(c, httpx.BadRequest("Parameter to harus YYYY-MM-DD."))
			return
		}
		to = d
	}
	if to.Before(from) || to.Sub(from) > 400*24*time.Hour {
		httpx.Fail(c, httpx.BadRequest("Rentang tanggal tidak valid (maks. 400 hari)."))
		return
	}
	args := []any{t.StoreID, from, to}
	q := `SELECT d.id, d.menu_id, m.name, d.business_date, d.produced, d.sold, d.wasted, d.stockout, d.is_closed, d.note, d.source, d.updated_at
		FROM daily_records d JOIN menus m ON m.id = d.menu_id
		WHERE d.store_id=$1 AND d.business_date BETWEEN $2 AND $3`
	if mid := c.Query("menu_id"); mid != "" {
		q += ` AND d.menu_id=$4`
		args = append(args, mid)
	}
	q += ` ORDER BY d.business_date DESC, lower(m.name)`
	rows, err := h.Pool.Query(c, q, args...)
	if menu.IsInvalidUUID(err) {
		httpx.Fail(c, httpx.BadRequest("menu_id tidak valid."))
		return
	}
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	defer rows.Close()
	out := []Record{}
	for rows.Next() {
		var r Record
		var d time.Time
		if err := rows.Scan(&r.ID, &r.MenuID, &r.MenuName, &d, &r.Produced, &r.Sold, &r.Wasted, &r.Stockout, &r.IsClosed, &r.Note, &r.Source, &r.UpdatedAt); err != nil {
			httpx.Fail(c, err)
			return
		}
		r.BusinessDate = d.Format("2006-01-02")
		r.Unsold = Unsold(r.Produced, r.Sold)
		r.RemainingNonWasted = RemainingNonWasted(r.Produced, r.Sold, r.Wasted)
		out = append(out, r)
	}
	c.JSON(http.StatusOK, gin.H{"records": out, "from": from.Format("2006-01-02"), "to": to.Format("2006-01-02")})
}

type upsertReq struct {
	Records []Input `json:"records"`
}

// Upsert menyimpan banyak rekap (grid manual / rekap harian) dalam satu transaksi.
// Semua baris divalidasi dulu; jika ada yang salah, tidak ada yang disimpan.
func (h *Handler) Upsert(c *gin.Context) {
	t := tenant.From(c)
	var req upsertReq
	if err := httpx.BindJSON(c, &req); err != nil {
		httpx.Fail(c, err)
		return
	}
	if len(req.Records) == 0 || len(req.Records) > 1000 {
		httpx.Fail(c, httpx.BadRequest("Kirim 1–1000 baris rekap."))
		return
	}
	res, err := menu.LoadResolver(c, h.Pool, t.StoreID)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	today := t.Today()
	fields := map[string]string{}
	seen := map[string]int{}
	for i := range req.Records {
		in := &req.Records[i]
		for k, v := range Validate(in, today) {
			fields[fmt.Sprintf("records[%d].%s", i, k)] = v
		}
		if in.MenuID != "" {
			if _, ok := res.ByID(in.MenuID); !ok {
				fields[fmt.Sprintf("records[%d].menu_id", i)] = "Menu tidak ditemukan di toko ini."
			}
		}
		key := in.MenuID + "|" + in.BusinessDate
		if j, dup := seen[key]; dup {
			fields[fmt.Sprintf("records[%d].business_date", i)] = fmt.Sprintf("Duplikat dengan baris %d (menu & tanggal sama).", j+1)
		}
		seen[key] = i
	}
	if len(fields) > 0 {
		httpx.Fail(c, httpx.Validation("Sebagian data rekap belum valid.", fields))
		return
	}
	var created, updated int
	err = pgx.BeginFunc(c, h.Pool, func(tx pgx.Tx) error {
		for _, in := range req.Records {
			action, err := Save(c, tx, t.StoreID, t.UserID, "manual", in)
			if err != nil {
				return err
			}
			if action == "created" {
				created++
			} else if action == "updated" {
				updated++
			}
		}
		return nil
	})
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"created": created, "updated": updated})
}

func (h *Handler) Delete(c *gin.Context) {
	t := tenant.From(c)
	var menuID string
	var d time.Time
	err := h.Pool.QueryRow(c, `DELETE FROM daily_records WHERE id=$1 AND store_id=$2 RETURNING menu_id, business_date`,
		c.Param("id"), t.StoreID).Scan(&menuID, &d)
	if errors.Is(err, pgx.ErrNoRows) || menu.IsInvalidUUID(err) {
		httpx.Fail(c, httpx.NotFound("Rekap tidak ditemukan."))
		return
	}
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	_ = audit.Log(c, h.Pool, t.StoreID, t.UserID, "daily_record.delete", map[string]any{
		"menu_id": menuID, "business_date": d.Format("2006-01-02"),
	})
	c.Status(http.StatusNoContent)
}

type ExistingRecord struct {
	Produced *int  `json:"produced"`
	Sold     *int  `json:"sold"`
	Wasted   *int  `json:"wasted"`
	Stockout *bool `json:"stockout"`
	IsClosed bool  `json:"is_closed"`
}

// SameValues mengembalikan true bila seluruh angka & status input sama persis dengan rekap yang sudah ada.
func SameValues(old ExistingRecord, in Input) bool {
	return eqInt(old.Produced, in.Produced) &&
		eqInt(old.Sold, in.Sold) &&
		eqInt(old.Wasted, in.Wasted) &&
		eqBool(old.Stockout, in.Stockout) &&
		old.IsClosed == in.IsClosed
}

type snapshot struct {
	Produced, Sold, Wasted *int
	Stockout               *bool
	IsClosed               bool
	Source                 string
}

// Save meng-upsert satu rekap yang SUDAH divalidasi, dan mencatat nilai lama ke audit bila menimpa.
// Mengembalikan "created", "updated", atau "unchanged".
func Save(ctx context.Context, tx db.DBTX, storeID, userID, source string, in Input) (string, error) {
	var old snapshot
	err := tx.QueryRow(ctx, `SELECT produced, sold, wasted, stockout, is_closed, source FROM daily_records
		WHERE store_id=$1 AND menu_id=$2 AND business_date=$3 FOR UPDATE`, storeID, in.MenuID, in.BusinessDate).
		Scan(&old.Produced, &old.Sold, &old.Wasted, &old.Stockout, &old.IsClosed, &old.Source)
	exists := err == nil
	if err != nil && !errors.Is(err, pgx.ErrNoRows) {
		return "", err
	}
	if exists && eqInt(old.Produced, in.Produced) && eqInt(old.Sold, in.Sold) && eqInt(old.Wasted, in.Wasted) &&
		eqBool(old.Stockout, in.Stockout) && old.IsClosed == in.IsClosed {
		// Angka sama: hanya catatan yang mungkin berubah bila diisi.
		if in.Note != nil {
			_, err := tx.Exec(ctx, `UPDATE daily_records SET note=$4, updated_by=$5, updated_at=now()
				WHERE store_id=$1 AND menu_id=$2 AND business_date=$3`, storeID, in.MenuID, in.BusinessDate, in.Note, userID)
			return "unchanged", err
		}
		return "unchanged", nil
	}
	_, err = tx.Exec(ctx, `INSERT INTO daily_records
			(store_id, menu_id, business_date, produced, sold, wasted, stockout, is_closed, note, source, created_by, updated_by)
		VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$11)
		ON CONFLICT (store_id, menu_id, business_date) DO UPDATE SET
			produced=EXCLUDED.produced, sold=EXCLUDED.sold, wasted=EXCLUDED.wasted, stockout=EXCLUDED.stockout,
			is_closed=EXCLUDED.is_closed, note=EXCLUDED.note, source=EXCLUDED.source,
			updated_by=EXCLUDED.updated_by, updated_at=now()`,
		storeID, in.MenuID, in.BusinessDate, in.Produced, in.Sold, in.Wasted, in.Stockout, in.IsClosed, in.Note, source, userID)
	if err != nil {
		return "", err
	}
	meta := map[string]any{
		"menu_id": in.MenuID, "business_date": in.BusinessDate, "source": source,
		"new": map[string]any{"produced": in.Produced, "sold": in.Sold, "wasted": in.Wasted, "stockout": in.Stockout, "is_closed": in.IsClosed},
	}
	action := "created"
	if exists {
		action = "updated"
		meta["old"] = map[string]any{"produced": old.Produced, "sold": old.Sold, "wasted": old.Wasted, "stockout": old.Stockout,
			"is_closed": old.IsClosed, "source": old.Source}
	}
	return action, audit.Log(ctx, tx, storeID, userID, "daily_record."+action, meta)
}

// ExistingRecords memuat ringkasan nilai rekap yang sudah ada per "menu_id|YYYY-MM-DD".
func ExistingRecords(ctx context.Context, q db.DBTX, storeID string, from, to time.Time) (map[string]ExistingRecord, error) {
	rows, err := q.Query(ctx, `SELECT menu_id, business_date, produced, sold, wasted, stockout, is_closed
		FROM daily_records WHERE store_id=$1 AND business_date BETWEEN $2 AND $3`,
		storeID, from, to)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := map[string]ExistingRecord{}
	for rows.Next() {
		var mid string
		var d time.Time
		var rec ExistingRecord
		if err := rows.Scan(&mid, &d, &rec.Produced, &rec.Sold, &rec.Wasted, &rec.Stockout, &rec.IsClosed); err != nil {
			return nil, err
		}
		out[mid+"|"+d.Format("2006-01-02")] = rec
	}
	return out, rows.Err()
}

// ExistingKeys memeriksa apakah sudah ada rekap untuk menu+tanggal (deteksi duplikat impor).
func ExistingKeys(ctx context.Context, q db.DBTX, storeID string, from, to time.Time) (map[string]bool, error) {
	recs, err := ExistingRecords(ctx, q, storeID, from, to)
	if err != nil {
		return nil, err
	}
	out := make(map[string]bool, len(recs))
	for k := range recs {
		out[k] = true
	}
	return out, nil
}

func eqInt(a, b *int) bool {
	return (a == nil && b == nil) || (a != nil && b != nil && *a == *b)
}

func eqBool(a, b *bool) bool {
	return (a == nil && b == nil) || (a != nil && b != nil && *a == *b)
}
