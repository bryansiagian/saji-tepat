// Package recommendation: mesin rekomendasi produksi statistik (deterministik, dapat dijelaskan).
//
// Mode:
//   - cold_start: data valid < MinTotal → tidak mengarang angka; penjual mengisi rencana manual.
//   - statistical_weekday_median: median penjualan hari-dalam-pekan yang sama (bila sampel cukup).
//   - statistical_median: median penjualan terbaru (fallback agregat).
//
// Hari tutup dan hari tanpa angka terjual tidak dipakai. Hari stok habis adalah BATAS BAWAH
// permintaan: dikeluarkan bila data non-stockout masih cukup, jika tidak dipakai dengan peringatan.
package recommendation

import (
	"fmt"
	"math"
	"sort"
	"time"
)

const ModelVersion = "stat-v1"

const (
	MethodColdStart = "cold_start"
	MethodWeekday   = "statistical_weekday_median"
	MethodMedian    = "statistical_median"
)

// Obs adalah satu rekap historis menu per tanggal.
type Obs struct {
	Date     time.Time
	Sold     *int
	Produced *int
	Stockout *bool
	IsClosed bool
}

type Config struct {
	MinTotal      int // minimum hari valid untuk statistik total
	MinWeekday    int // minimum observasi weekday yang sama
	LookbackDays  int
	RecentN       int // jumlah observasi terbaru untuk median agregat
	WeekdayN      int // jumlah observasi weekday terbaru
	BufferPercent int
	Capacity      *int
}

func DefaultConfig() Config {
	return Config{MinTotal: 7, MinWeekday: 3, LookbackDays: 56, RecentN: 14, WeekdayN: 6}
}

type UsedValue struct {
	Date     string `json:"date"`
	Sold     int    `json:"sold"`
	Stockout bool   `json:"stockout"`
}

type Rationale struct {
	Method               string      `json:"method"`
	Summary              string      `json:"summary"`
	ValidDays            int         `json:"valid_days"`
	NeededDays           int         `json:"needed_days"`
	ObservationsUsed     int         `json:"observations_used"`
	WindowFrom           string      `json:"window_from"`
	WindowTo             string      `json:"window_to"`
	Weekday              string      `json:"weekday"`
	ValuesUsed           []UsedValue `json:"values_used"`
	Estimate             *float64    `json:"estimate"`
	Mean                 *float64    `json:"mean"`
	Min                  *int        `json:"min"`
	Max                  *int        `json:"max"`
	BufferPercent        int         `json:"buffer_percent"`
	BufferPortions       int         `json:"buffer_portions"`
	Capacity             *int        `json:"capacity"`
	CappedByCapacity     bool        `json:"capped_by_capacity"`
	StockoutDays         int         `json:"stockout_days"`
	ExcludedStockoutDays int         `json:"excluded_stockout_days"`
	UnknownStockoutDays  int         `json:"unknown_stockout_days"`
	ClosedDays           int         `json:"closed_days"`
	Warnings             []string    `json:"warnings"`
	Formula              string      `json:"formula"`
}

type Result struct {
	Method       string
	Estimate     *float64
	Recommended  *int
	Rationale    Rationale
	ModelVersion string
}

var hariID = [...]string{"Minggu", "Senin", "Selasa", "Rabu", "Kamis", "Jumat", "Sabtu"}

func HariName(d time.Time) string { return hariID[d.Weekday()] }

// Recommend menghitung rekomendasi untuk target (tanggal lokal toko) dari histori sebelum target.
func Recommend(history []Obs, target time.Time, cfg Config) Result {
	from := target.AddDate(0, 0, -cfg.LookbackDays)
	r := Rationale{
		NeededDays:    cfg.MinTotal,
		WindowFrom:    from.Format("2006-01-02"),
		WindowTo:      target.AddDate(0, 0, -1).Format("2006-01-02"),
		Weekday:       HariName(target),
		BufferPercent: cfg.BufferPercent,
		Capacity:      cfg.Capacity,
		Warnings:      []string{},
		ValuesUsed:    []UsedValue{},
	}

	var valid []Obs
	for _, o := range history {
		if o.Date.Before(from) || !o.Date.Before(target) {
			continue // hanya data sebelum tanggal target (tanpa kebocoran masa depan)
		}
		if o.IsClosed {
			r.ClosedDays++
			continue
		}
		if o.Sold == nil {
			continue
		}
		valid = append(valid, o)
	}
	sort.Slice(valid, func(i, j int) bool { return valid[i].Date.After(valid[j].Date) })
	r.ValidDays = len(valid)
	for _, o := range valid {
		switch {
		case o.Stockout == nil:
			r.UnknownStockoutDays++
		case *o.Stockout:
			r.StockoutDays++
		}
	}

	if len(valid) < cfg.MinTotal {
		r.Method = MethodColdStart
		r.Summary = fmt.Sprintf("Butuh lebih banyak data: baru %d dari minimal %d hari penjualan valid dalam %d hari terakhir. Gunakan rencana manual.",
			len(valid), cfg.MinTotal, cfg.LookbackDays)
		r.Formula = "Tidak ada estimasi — rencana produksi diisi manual oleh penjual."
		return Result{Method: MethodColdStart, Rationale: r, ModelVersion: ModelVersion}
	}

	pool := valid
	var nonStock []Obs
	for _, o := range valid {
		if o.Stockout == nil || !*o.Stockout {
			nonStock = append(nonStock, o)
		}
	}
	if r.StockoutDays > 0 {
		if len(nonStock) >= cfg.MinTotal {
			pool = nonStock
			r.ExcludedStockoutDays = r.StockoutDays
			r.Warnings = append(r.Warnings, fmt.Sprintf(
				"%d hari stok habis tidak dipakai karena angka terjualnya hanya batas bawah permintaan.", r.StockoutDays))
		} else {
			r.Warnings = append(r.Warnings, fmt.Sprintf(
				"%d hari stok habis tetap dipakai karena data lain belum cukup; permintaan sebenarnya kemungkinan lebih tinggi dari estimasi.", r.StockoutDays))
		}
	}

	var used []Obs
	var sameDay []Obs
	for _, o := range pool {
		if o.Date.Weekday() == target.Weekday() {
			sameDay = append(sameDay, o)
		}
	}
	if len(sameDay) >= cfg.MinWeekday {
		r.Method = MethodWeekday
		used = sameDay[:min(len(sameDay), cfg.WeekdayN)]
	} else {
		r.Method = MethodMedian
		used = pool[:min(len(pool), cfg.RecentN)]
		if len(sameDay) > 0 {
			r.Warnings = append(r.Warnings, fmt.Sprintf(
				"Pola hari %s belum dipakai (baru %d dari %d data); memakai median semua hari.", r.Weekday, len(sameDay), cfg.MinWeekday))
		}
	}

	vals := make([]int, len(used))
	sum := 0
	for i, o := range used {
		vals[i] = *o.Sold
		sum += *o.Sold
		r.ValuesUsed = append(r.ValuesUsed, UsedValue{Date: o.Date.Format("2006-01-02"), Sold: *o.Sold, Stockout: o.Stockout != nil && *o.Stockout})
	}
	r.ObservationsUsed = len(used)
	est := Median(vals)
	mean := round2(float64(sum) / float64(len(vals)))
	mn, mx := minMax(vals)
	r.Estimate, r.Mean, r.Min, r.Max = &est, &mean, &mn, &mx

	withBuffer := est * (1 + float64(cfg.BufferPercent)/100)
	rec := int(math.Round(withBuffer))
	r.BufferPortions = rec - int(math.Round(est))
	if rec < 0 {
		rec = 0
	}
	if cfg.Capacity != nil && rec > *cfg.Capacity {
		rec = *cfg.Capacity
		r.CappedByCapacity = true
		r.Warnings = append(r.Warnings, fmt.Sprintf("Rekomendasi dibatasi kapasitas produksi %d porsi.", *cfg.Capacity))
	}

	if mean > 0 {
		var ss float64
		for _, v := range vals {
			ss += (float64(v) - mean) * (float64(v) - mean)
		}
		if cv := math.Sqrt(ss/float64(len(vals))) / mean; cv > 0.5 {
			r.Warnings = append(r.Warnings, "Penjualan sangat bervariasi; pertimbangkan kondisi khusus (acara, libur, cuaca).")
		}
	}
	if r.UnknownStockoutDays*2 > r.ValidDays {
		r.Warnings = append(r.Warnings, "Status stok habis tidak diketahui pada sebagian besar hari; jika sering habis, permintaan bisa lebih tinggi.")
	}
	if latest := valid[0].Date; target.Sub(latest) > 14*24*time.Hour {
		r.Warnings = append(r.Warnings, fmt.Sprintf("Data terakhir tanggal %s sudah lebih dari 14 hari lalu.", latest.Format("2006-01-02")))
	}

	basis := "median " + fmt.Sprint(len(used)) + " hari penjualan terbaru"
	if r.Method == MethodWeekday {
		basis = fmt.Sprintf("median %d hari %s terakhir", len(used), r.Weekday)
	}
	r.Summary = fmt.Sprintf("Estimasi %s porsi dari %s.", fmtNum(est), basis)
	r.Formula = fmt.Sprintf("round(%s × (1 + %d%%)) = %d", fmtNum(est), cfg.BufferPercent, int(math.Round(withBuffer)))
	if r.CappedByCapacity {
		r.Formula += fmt.Sprintf(" → dibatasi kapasitas %d", rec)
	}
	return Result{Method: r.Method, Estimate: &est, Recommended: &rec, Rationale: r, ModelVersion: ModelVersion}
}

// Median dari slice int (tidak mengubah input).
func Median(v []int) float64 {
	if len(v) == 0 {
		return 0
	}
	s := append([]int(nil), v...)
	sort.Ints(s)
	n := len(s)
	if n%2 == 1 {
		return float64(s[n/2])
	}
	return float64(s[n/2-1]+s[n/2]) / 2
}

func minMax(v []int) (int, int) {
	mn, mx := v[0], v[0]
	for _, x := range v[1:] {
		mn, mx = min(mn, x), max(mx, x)
	}
	return mn, mx
}

func round2(f float64) float64 { return math.Round(f*100) / 100 }

func fmtNum(f float64) string {
	if f == math.Trunc(f) {
		return fmt.Sprintf("%.0f", f)
	}
	return fmt.Sprintf("%.1f", f)
}
