// Package report: ringkasan dashboard & ekspor. Terjual ≠ terbuang; tidak terjual ≠ terbuang.
// Penjumlahan hanya atas nilai yang diketahui, dan jumlah nilai diketahui ikut dilaporkan.
package report

import (
	"bytes"
	"encoding/csv"
	"fmt"
	"math"
	"net/http"
	"sort"
	"strconv"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/sajitepat/api/internal/history"
	"github.com/sajitepat/api/internal/httpx"
	"github.com/sajitepat/api/internal/menu"
	"github.com/sajitepat/api/internal/tenant"
)

type Handler struct{ Pool *pgxpool.Pool }

type Totals struct {
	Records        int      `json:"records"`
	Produced       int      `json:"produced"`
	ProducedKnown  int      `json:"produced_known"`
	Sold           int      `json:"sold"`
	SoldKnown      int      `json:"sold_known"`
	Wasted         int      `json:"wasted"`
	WastedKnown    int      `json:"wasted_known"`
	Unsold         int      `json:"unsold"`
	UnsoldKnown    int      `json:"unsold_known"`
	StockoutDays   int      `json:"stockout_days"`
	StockoutKnown  int      `json:"stockout_known"`
	ClosedDays     int      `json:"closed_days"`
	WasteRate      *float64 `json:"waste_rate"`     // wasted / produced (baris yang keduanya diketahui), %
	SellThrough    *float64 `json:"sell_through"`   // sold / produced (baris yang keduanya diketahui), %
	WasteCostIDR   *int64   `json:"waste_cost_idr"` // wasted × biaya per porsi (bila biaya diisi)
	WasteCostKnown int      `json:"waste_cost_known"`
	RevenueIDR     *int64   `json:"revenue_idr"`
	// akumulasi internal untuk rasio
	wrNum, wrDen, stNum, stDen int
}

type DayPoint struct {
	Date         string `json:"date"`
	Produced     *int   `json:"produced"`
	Sold         *int   `json:"sold"`
	Wasted       *int   `json:"wasted"`
	Unsold       *int   `json:"unsold"`
	StockoutMenu int    `json:"stockout_menus"`
	Recorded     int    `json:"recorded_menus"`
}

type MenuTotals struct {
	MenuID   string `json:"menu_id"`
	MenuName string `json:"menu_name"`
	Active   bool   `json:"active"`
	Totals
}

type PlanAccuracy struct {
	Decided    int      `json:"decided"`
	Compared   int      `json:"compared"`
	Overridden int      `json:"overridden"`
	MAE        *float64 `json:"mae_plan_vs_sold"`
	Bias       *float64 `json:"bias_plan_vs_sold"`
}

type Summary struct {
	From         string       `json:"from"`
	To           string       `json:"to"`
	Totals       Totals       `json:"totals"`
	Series       []DayPoint   `json:"series"`
	PerMenu      []MenuTotals `json:"per_menu"`
	Plan         PlanAccuracy `json:"plan"`
	MenusActive  int          `json:"menus_active"`
	RecordsEver  int          `json:"records_ever"`
	LastRecord   *string      `json:"last_record_date"`
	DaysInRange  int          `json:"days_in_range"`
	DaysWithData int          `json:"days_with_data"`
}

func addInt(p **int, v int) {
	if *p == nil {
		x := 0
		*p = &x
	}
	**p += v
}

func (t *Totals) add(produced, sold, wasted *int, stockout *bool, closed bool, cost, price *int64) {
	t.Records++
	if closed {
		t.ClosedDays++
		return
	}
	if produced != nil {
		t.Produced += *produced
		t.ProducedKnown++
	}
	if sold != nil {
		t.Sold += *sold
		t.SoldKnown++
		if price != nil {
			if t.RevenueIDR == nil {
				t.RevenueIDR = new(int64)
			}
			*t.RevenueIDR += int64(*sold) * *price
		}
	}
	if wasted != nil {
		t.Wasted += *wasted
		t.WastedKnown++
		if cost != nil {
			if t.WasteCostIDR == nil {
				t.WasteCostIDR = new(int64)
			}
			*t.WasteCostIDR += int64(*wasted) * *cost
			t.WasteCostKnown++
		}
	}
	if u := history.Unsold(produced, sold); u != nil {
		t.Unsold += *u
		t.UnsoldKnown++
	}
	if stockout != nil {
		t.StockoutKnown++
		if *stockout {
			t.StockoutDays++
		}
	}
	if produced != nil && wasted != nil && *produced > 0 {
		t.wrNum += *wasted
		t.wrDen += *produced
	}
	if produced != nil && sold != nil && *produced > 0 {
		t.stNum += *sold
		t.stDen += *produced
	}
}

func (t *Totals) finish() {
	if t.wrDen > 0 {
		v := math.Round(float64(t.wrNum)/float64(t.wrDen)*1000) / 10
		t.WasteRate = &v
	}
	if t.stDen > 0 {
		v := math.Round(float64(t.stNum)/float64(t.stDen)*1000) / 10
		t.SellThrough = &v
	}
}

func parseRange(c *gin.Context, t tenant.Tenant) (time.Time, time.Time, bool) {
	today := t.Today()
	from, to := today.AddDate(0, 0, -29), today
	if v := c.Query("from"); v != "" {
		d, ok := history.ParseDate(v)
		if !ok {
			httpx.Fail(c, httpx.BadRequest("Parameter from harus YYYY-MM-DD."))
			return from, to, false
		}
		from = d
	}
	if v := c.Query("to"); v != "" {
		d, ok := history.ParseDate(v)
		if !ok {
			httpx.Fail(c, httpx.BadRequest("Parameter to harus YYYY-MM-DD."))
			return from, to, false
		}
		to = d
	}
	if to.Before(from) || to.Sub(from) > 400*24*time.Hour {
		httpx.Fail(c, httpx.BadRequest("Rentang tanggal tidak valid (maks. 400 hari)."))
		return from, to, false
	}
	return from, to, true
}

func (h *Handler) Summary(c *gin.Context) {
	t := tenant.From(c)
	from, to, ok := parseRange(c, t)
	if !ok {
		return
	}
	menuFilter := c.Query("menu_id")
	args := []any{t.StoreID, from, to}
	q := `SELECT d.business_date, d.menu_id, m.name, m.active, d.produced, d.sold, d.wasted, d.stockout, d.is_closed,
			m.cost_per_portion_idr, m.price_idr
		FROM daily_records d JOIN menus m ON m.id=d.menu_id
		WHERE d.store_id=$1 AND d.business_date BETWEEN $2 AND $3`
	if menuFilter != "" {
		q += ` AND d.menu_id=$4`
		args = append(args, menuFilter)
	}
	rows, err := h.Pool.Query(c, q+` ORDER BY d.business_date`, args...)
	if menu.IsInvalidUUID(err) {
		httpx.Fail(c, httpx.BadRequest("menu_id tidak valid."))
		return
	}
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	defer rows.Close()

	s := Summary{From: from.Format("2006-01-02"), To: to.Format("2006-01-02"), Series: []DayPoint{}, PerMenu: []MenuTotals{}}
	byDate := map[string]*DayPoint{}
	byMenu := map[string]*MenuTotals{}
	for rows.Next() {
		var d time.Time
		var mid, mname string
		var active, closed bool
		var produced, sold, wasted *int
		var stockout *bool
		var cost, price *int64
		if err := rows.Scan(&d, &mid, &mname, &active, &produced, &sold, &wasted, &stockout, &closed, &cost, &price); err != nil {
			httpx.Fail(c, err)
			return
		}
		ds := d.Format("2006-01-02")
		s.Totals.add(produced, sold, wasted, stockout, closed, cost, price)
		mt, ok := byMenu[mid]
		if !ok {
			mt = &MenuTotals{MenuID: mid, MenuName: mname, Active: active}
			byMenu[mid] = mt
		}
		mt.Totals.add(produced, sold, wasted, stockout, closed, cost, price)
		dp, ok := byDate[ds]
		if !ok {
			dp = &DayPoint{Date: ds}
			byDate[ds] = dp
		}
		if closed {
			continue
		}
		dp.Recorded++
		if produced != nil {
			addInt(&dp.Produced, *produced)
		}
		if sold != nil {
			addInt(&dp.Sold, *sold)
		}
		if wasted != nil {
			addInt(&dp.Wasted, *wasted)
		}
		if u := history.Unsold(produced, sold); u != nil {
			addInt(&dp.Unsold, *u)
		}
		if stockout != nil && *stockout {
			dp.StockoutMenu++
		}
	}
	rows.Close()
	s.Totals.finish()
	for d := from; !d.After(to); d = d.AddDate(0, 0, 1) {
		s.DaysInRange++
		ds := d.Format("2006-01-02")
		if dp, ok := byDate[ds]; ok {
			s.Series = append(s.Series, *dp)
			if dp.Recorded > 0 {
				s.DaysWithData++
			}
		} else {
			// Hari tanpa catatan dikirim sebagai null (bukan nol) agar grafik tidak menyesatkan.
			s.Series = append(s.Series, DayPoint{Date: ds})
		}
	}
	for _, mt := range byMenu {
		mt.Totals.finish()
		s.PerMenu = append(s.PerMenu, *mt)
	}
	sort.Slice(s.PerMenu, func(i, j int) bool { return s.PerMenu[i].Sold > s.PerMenu[j].Sold })

	if err := h.Pool.QueryRow(c, `SELECT
			(SELECT count(*) FROM menus WHERE store_id=$1 AND active),
			(SELECT count(*) FROM daily_records WHERE store_id=$1),
			(SELECT to_char(max(business_date),'YYYY-MM-DD') FROM daily_records WHERE store_id=$1)`, t.StoreID).
		Scan(&s.MenusActive, &s.RecordsEver, &s.LastRecord); err != nil {
		httpx.Fail(c, err)
		return
	}

	// Akurasi rencana: rencana final vs terjual (hanya hari tanpa stok habis).
	prow, err := h.Pool.Query(c, `SELECT r.final_quantity, r.overridden, d.sold, d.stockout
		FROM recommendations r LEFT JOIN daily_records d
			ON d.store_id=r.store_id AND d.menu_id=r.menu_id AND d.business_date=r.target_date
		WHERE r.store_id=$1 AND r.target_date BETWEEN $2 AND $3 AND r.final_quantity IS NOT NULL`, t.StoreID, from, to)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	defer prow.Close()
	var absSum, errSum float64
	for prow.Next() {
		var final int
		var over bool
		var sold *int
		var so *bool
		if err := prow.Scan(&final, &over, &sold, &so); err != nil {
			httpx.Fail(c, err)
			return
		}
		s.Plan.Decided++
		if over {
			s.Plan.Overridden++
		}
		if sold != nil && (so == nil || !*so) {
			e := float64(final - *sold)
			absSum += math.Abs(e)
			errSum += e
			s.Plan.Compared++
		}
	}
	if s.Plan.Compared > 0 {
		mae := math.Round(absSum/float64(s.Plan.Compared)*10) / 10
		bias := math.Round(errSum/float64(s.Plan.Compared)*10) / 10
		s.Plan.MAE, s.Plan.Bias = &mae, &bias
	}
	c.JSON(http.StatusOK, s)
}

// ExportCSV mengekspor rekap pada rentang tanggal (P1).
func (h *Handler) ExportCSV(c *gin.Context) {
	t := tenant.From(c)
	from, to, ok := parseRange(c, t)
	if !ok {
		return
	}
	rows, err := h.Pool.Query(c, `SELECT d.business_date, m.name, d.sold, d.produced, d.wasted, d.stockout, d.is_closed, d.note, d.source
		FROM daily_records d JOIN menus m ON m.id=d.menu_id
		WHERE d.store_id=$1 AND d.business_date BETWEEN $2 AND $3 ORDER BY d.business_date, lower(m.name)`, t.StoreID, from, to)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	defer rows.Close()
	var buf bytes.Buffer
	buf.WriteString(string(rune(0xFEFF))) // BOM agar Excel membaca UTF-8
	w := csv.NewWriter(&buf)
	_ = w.Write([]string{"business_date", "menu_name", "sold", "produced", "wasted", "unsold", "stockout", "is_closed", "note", "source"})
	for rows.Next() {
		var d time.Time
		var name, source string
		var sold, produced, wasted *int
		var stockout *bool
		var closed bool
		var note *string
		if err := rows.Scan(&d, &name, &sold, &produced, &wasted, &stockout, &closed, &note, &source); err != nil {
			httpx.Fail(c, err)
			return
		}
		_ = w.Write([]string{d.Format("2006-01-02"), name, iv(sold), iv(produced), iv(wasted), iv(history.Unsold(produced, sold)),
			bv(stockout), strconv.FormatBool(closed), sv(note), source})
	}
	w.Flush()
	c.Header("Content-Disposition", fmt.Sprintf(`attachment; filename="sajitepat-rekap-%s_%s.csv"`, from.Format("20060102"), to.Format("20060102")))
	c.Data(http.StatusOK, "text/csv; charset=utf-8", buf.Bytes())
}

func iv(v *int) string {
	if v == nil {
		return ""
	}
	return strconv.Itoa(*v)
}

func bv(v *bool) string {
	if v == nil {
		return ""
	}
	return strconv.FormatBool(*v)
}

func sv(v *string) string {
	if v == nil {
		return ""
	}
	return *v
}
