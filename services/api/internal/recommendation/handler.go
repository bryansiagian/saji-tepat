package recommendation

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/gin-gonic/gin"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/sajitepat/api/internal/audit"
	"github.com/sajitepat/api/internal/db"
	"github.com/sajitepat/api/internal/history"
	"github.com/sajitepat/api/internal/httpx"
	"github.com/sajitepat/api/internal/menu"
	"github.com/sajitepat/api/internal/tenant"
)

type Handler struct{ Pool *pgxpool.Pool }

type Actual struct {
	Produced *int  `json:"produced"`
	Sold     *int  `json:"sold"`
	Wasted   *int  `json:"wasted"`
	Stockout *bool `json:"stockout"`
	IsClosed bool  `json:"is_closed"`
}

type Item struct {
	ID             string          `json:"id"`
	MenuID         string          `json:"menu_id"`
	MenuName       string          `json:"menu_name"`
	CategoryID     *string         `json:"category_id"`
	CategoryName   *string         `json:"category_name"`
	TargetDate     string          `json:"target_date"`
	Method         string          `json:"method"`
	ModelVersion   string          `json:"model_version"`
	Predicted      *float64        `json:"predicted"`
	Recommended    *int            `json:"recommended"`
	FinalQuantity  *int            `json:"final_quantity"`
	Overridden     bool            `json:"overridden"`
	OverrideReason *string         `json:"override_reason"`
	Rationale      json.RawMessage `json:"rationale"`
	GeneratedAt    time.Time       `json:"generated_at"`
	DecidedAt      *time.Time      `json:"decided_at"`
	Actual         *Actual         `json:"actual"`
}

type menuCfg struct {
	ID, Name string
	Capacity *int
}

// loadHistory memuat observasi menu dalam rentang [from, to).
func loadHistory(ctx context.Context, q db.DBTX, storeID, menuID string, from, to time.Time) ([]Obs, error) {
	rows, err := q.Query(ctx, `SELECT business_date, sold, produced, stockout, is_closed FROM daily_records
		WHERE store_id=$1 AND menu_id=$2 AND business_date >= $3 AND business_date < $4`, storeID, menuID, from, to)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []Obs
	for rows.Next() {
		var o Obs
		if err := rows.Scan(&o.Date, &o.Sold, &o.Produced, &o.Stockout, &o.IsClosed); err != nil {
			return nil, err
		}
		o.Date = time.Date(o.Date.Year(), o.Date.Month(), o.Date.Day(), 0, 0, 0, 0, time.UTC)
		out = append(out, o)
	}
	return out, rows.Err()
}

// List menghasilkan (atau memuat) rekomendasi untuk semua menu aktif pada tanggal target.
// Rekomendasi yang sudah diputuskan penjual tidak dihitung ulang (snapshot tetap).
func (h *Handler) List(c *gin.Context) {
	t := tenant.From(c)
	today := t.Today()
	target := today
	if v := c.Query("date"); v != "" {
		d, ok := history.ParseDate(v)
		if !ok {
			httpx.Fail(c, httpx.BadRequest("Parameter date harus YYYY-MM-DD."))
			return
		}
		target = d
	}
	if target.Before(today.AddDate(0, 0, -90)) || target.After(today.AddDate(0, 0, 14)) {
		httpx.Fail(c, httpx.BadRequest("Tanggal rencana harus antara 90 hari lalu dan 14 hari ke depan."))
		return
	}
	var buffer int
	if err := h.Pool.QueryRow(c, `SELECT buffer_percent FROM stores WHERE id=$1`, t.StoreID).Scan(&buffer); err != nil {
		httpx.Fail(c, err)
		return
	}
	rows, err := h.Pool.Query(c, `SELECT id, name, capacity FROM menus WHERE store_id=$1 AND active ORDER BY lower(name)`, t.StoreID)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	var menus []menuCfg
	for rows.Next() {
		var m menuCfg
		if err := rows.Scan(&m.ID, &m.Name, &m.Capacity); err != nil {
			rows.Close()
			httpx.Fail(c, err)
			return
		}
		menus = append(menus, m)
	}
	rows.Close()

	cfg := DefaultConfig()
	cfg.BufferPercent = buffer
	for _, m := range menus {
		hist, err := loadHistory(c, h.Pool, t.StoreID, m.ID, target.AddDate(0, 0, -cfg.LookbackDays), target)
		if err != nil {
			httpx.Fail(c, err)
			return
		}
		mc := cfg
		mc.Capacity = m.Capacity
		res := Recommend(hist, target, mc)
		rat, _ := json.Marshal(res.Rationale)
		// Hitung ulang hanya bila belum diputuskan penjual.
		if _, err := h.Pool.Exec(c, `INSERT INTO recommendations
				(store_id, menu_id, target_date, method, model_version, predicted, recommended, rationale)
			VALUES ($1,$2,$3,$4,$5,$6,$7,$8)
			ON CONFLICT (store_id, menu_id, target_date) DO UPDATE SET
				method=EXCLUDED.method, model_version=EXCLUDED.model_version, predicted=EXCLUDED.predicted,
				recommended=EXCLUDED.recommended, rationale=EXCLUDED.rationale, generated_at=now()
			WHERE recommendations.final_quantity IS NULL`,
			t.StoreID, m.ID, target, res.Method, res.ModelVersion, res.Estimate, res.Recommended, rat); err != nil {
			httpx.Fail(c, err)
			return
		}
	}

	items, err := h.query(c, t.StoreID, `r.target_date=$2 AND m.active`, target)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"date": target.Format("2006-01-02"), "weekday": HariName(target), "buffer_percent": buffer, "items": items})
}

func (h *Handler) query(ctx context.Context, storeID, where string, args ...any) ([]Item, error) {
	rows, err := h.Pool.Query(ctx, `SELECT r.id, r.menu_id, m.name, r.target_date, r.method, r.model_version, r.predicted::float8,
			r.recommended, r.final_quantity, r.overridden, r.override_reason, r.rationale, r.generated_at, r.decided_at,
			d.id IS NOT NULL, d.produced, d.sold, d.wasted, d.stockout, COALESCE(d.is_closed, false),
			m.category_id, k.name
		FROM recommendations r
		JOIN menus m ON m.id = r.menu_id
		LEFT JOIN menu_categories k ON k.id = m.category_id
		LEFT JOIN daily_records d ON d.store_id = r.store_id AND d.menu_id = r.menu_id AND d.business_date = r.target_date
		WHERE r.store_id=$1 AND `+where+` ORDER BY k.sort_order NULLS LAST, lower(m.name)`, append([]any{storeID}, args...)...)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []Item{}
	for rows.Next() {
		var it Item
		var d time.Time
		var hasActual bool
		var a Actual
		if err := rows.Scan(&it.ID, &it.MenuID, &it.MenuName, &d, &it.Method, &it.ModelVersion, &it.Predicted, &it.Recommended,
			&it.FinalQuantity, &it.Overridden, &it.OverrideReason, &it.Rationale, &it.GeneratedAt, &it.DecidedAt,
			&hasActual, &a.Produced, &a.Sold, &a.Wasted, &a.Stockout, &a.IsClosed,
			&it.CategoryID, &it.CategoryName); err != nil {
			return nil, err
		}
		it.TargetDate = d.Format("2006-01-02")
		if hasActual {
			it.Actual = &a
		}
		out = append(out, it)
	}
	return out, rows.Err()
}

type decideReq struct {
	Quantity *int   `json:"quantity"`
	Reason   string `json:"reason"`
}

// Decide menyimpan keputusan penjual: menerima rekomendasi atau override dengan alasan.
// Nilai historis tidak diubah.
func (h *Handler) Decide(c *gin.Context) {
	t := tenant.From(c)
	var req decideReq
	if err := httpx.BindJSON(c, &req); err != nil {
		httpx.Fail(c, err)
		return
	}
	req.Reason = strings.TrimSpace(req.Reason)
	var recommended *int
	var method string
	err := h.Pool.QueryRow(c, `SELECT recommended, method FROM recommendations WHERE id=$1 AND store_id=$2`, c.Param("id"), t.StoreID).
		Scan(&recommended, &method)
	if errors.Is(err, pgx.ErrNoRows) || menu.IsInvalidUUID(err) {
		httpx.Fail(c, httpx.NotFound("Rekomendasi tidak ditemukan."))
		return
	}
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	qty := recommended
	if req.Quantity != nil {
		qty = req.Quantity
	}
	fields := map[string]string{}
	if qty == nil {
		fields["quantity"] = "Isi jumlah rencana produksi (belum ada rekomendasi otomatis)."
	} else if *qty < 0 || *qty > history.MaxPortions {
		fields["quantity"] = "Jumlah harus 0–100.000 porsi."
	}
	overridden := qty != nil && (recommended == nil || *qty != *recommended)
	if overridden && recommended != nil && req.Reason == "" {
		fields["reason"] = "Tuliskan alasan mengubah rekomendasi (mis. ada acara, libur)."
	}
	if utf8.RuneCountInString(req.Reason) > 300 {
		fields["reason"] = "Alasan maksimal 300 karakter."
	}
	if len(fields) > 0 {
		httpx.Fail(c, httpx.Validation("Keputusan belum dapat disimpan.", fields))
		return
	}
	var reason *string
	if req.Reason != "" {
		reason = &req.Reason
	}
	if _, err := h.Pool.Exec(c, `UPDATE recommendations SET final_quantity=$3, overridden=$4, override_reason=$5,
			decided_at=now(), decided_by=$6 WHERE id=$1 AND store_id=$2`,
		c.Param("id"), t.StoreID, *qty, overridden, reason, t.UserID); err != nil {
		httpx.Fail(c, err)
		return
	}
	_ = audit.Log(c, h.Pool, t.StoreID, t.UserID, "recommendation.decide", map[string]any{
		"recommendation_id": c.Param("id"), "recommended": recommended, "final": *qty, "overridden": overridden, "method": method,
	})
	items, err := h.query(c, t.StoreID, `r.id=$2`, c.Param("id"))
	if err != nil || len(items) == 0 {
		httpx.Fail(c, err)
		return
	}
	c.JSON(http.StatusOK, items[0])
}

// Reset membatalkan keputusan agar rekomendasi dihitung ulang.
func (h *Handler) Reset(c *gin.Context) {
	t := tenant.From(c)
	tag, err := h.Pool.Exec(c, `UPDATE recommendations SET final_quantity=NULL, overridden=false, override_reason=NULL,
		decided_at=NULL, decided_by=NULL WHERE id=$1 AND store_id=$2`, c.Param("id"), t.StoreID)
	if menu.IsInvalidUUID(err) || err == nil && tag.RowsAffected() == 0 {
		httpx.Fail(c, httpx.NotFound("Rekomendasi tidak ditemukan."))
		return
	}
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	c.Status(http.StatusNoContent)
}

// Backtest membandingkan mesin statistik dengan baseline sederhana pada data toko (P1).
func (h *Handler) Backtest(c *gin.Context) {
	t := tenant.From(c)
	menuID := c.Query("menu_id")
	var name string
	err := h.Pool.QueryRow(c, `SELECT name FROM menus WHERE id=$1 AND store_id=$2`, menuID, t.StoreID).Scan(&name)
	if errors.Is(err, pgx.ErrNoRows) || menu.IsInvalidUUID(err) {
		httpx.Fail(c, httpx.NotFound("Menu tidak ditemukan."))
		return
	}
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	days := 28
	if v := c.Query("days"); v == "14" || v == "28" || v == "56" {
		days = map[string]int{"14": 14, "28": 28, "56": 56}[v]
	}
	today := t.Today()
	cfg := DefaultConfig()
	hist, err := loadHistory(c, h.Pool, t.StoreID, menuID, today.AddDate(0, 0, -(days+cfg.LookbackDays)), today)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	res := Backtest(hist, today, days, cfg)
	c.JSON(http.StatusOK, gin.H{"menu_id": menuID, "menu_name": name, "result": res})
}
