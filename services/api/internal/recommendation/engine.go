// Package recommendation: mesin rekomendasi produksi statistik (deterministik, dapat dijelaskan).
//
// Mode:
//   - cold_start: data valid < MinTotal → tidak mengarang angka; penjual mengisi rencana manual.
//   - statistical_weekday_median: pola hari-dalam-pekan yang sama (bila sampel cukup).
//   - statistical_median: median penjualan terbaru (fallback agregat).
//
// stat-v2 menambahkan KOREKSI TREN: penjualan beberapa hari kerja terakhir dibandingkan dengan
// pola normalnya (median hari yang sama dari periode sebelumnya). Bila penjualan sedang naik/turun
// secara konsisten, estimasi ikut disesuaikan dalam hitungan hari, bukan menunggu berminggu-minggu
// sampai median hari yang sama ikut berubah.
//
// Hari libur: hari tutup yang ditandai, dan hari TANPA INPUT sama sekali, dianggap libur dan tidak
// dipakai. Status "tanpa input" tidak disimpan — begitu rekap tanggal itu diisi (kapan pun),
// hari itu otomatis menjadi hari kerja pada perhitungan berikutnya.
//
// Hari stok habis adalah BATAS BAWAH permintaan: dikeluarkan bila data non-stockout masih cukup,
// jika tidak dipakai dengan peringatan.
package recommendation

import (
	"fmt"
	"math"
	"sort"
	"time"
)

const ModelVersion = "stat-v2"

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

	// Koreksi tren (stat-v2). TrendAdjust=false → perilaku stat-v1 (dipakai sebagai pembanding backtest).
	TrendAdjust    bool
	TrendDays      int     // jumlah hari kerja terakhir yang dibandingkan dengan pola normal
	TrendMaxAge    int     // hari kerja terakhir harus berada dalam N hari kalender sebelum target
	TrendMinChange float64 // perubahan minimal (mis. 0.15 = 15%) agar koreksi dipakai; di bawahnya dianggap noise
	TrendMin       float64 // batas bawah faktor tren
	TrendMax       float64 // batas atas faktor tren
}

func DefaultConfig() Config {
	return Config{
		MinTotal: 7, MinWeekday: 3, LookbackDays: 56, RecentN: 14, WeekdayN: 6,
		TrendAdjust: true, TrendDays: 5, TrendMaxAge: 14, TrendMinChange: 0.15, TrendMin: 0.4, TrendMax: 1.6,
	}
}

type UsedValue struct {
	Date     string `json:"date"`
	Sold     int    `json:"sold"`
	Stockout bool   `json:"stockout"`
}

// TrendDay: satu hari kerja terbaru beserta angka "normal" untuk hari itu.
type TrendDay struct {
	Date     string  `json:"date"`
	Sold     int     `json:"sold"`
	Expected float64 `json:"expected"`
	Ratio    float64 `json:"ratio"`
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
	ClosedDays           int         `json:"closed_days"`   // total hari libur (ditandai tutup + tanpa input)
	NoInputDays          int         `json:"no_input_days"` // bagian dari ClosedDays: hari tanpa rekap sama sekali
	// Koreksi tren (stat-v2)
	BaseEstimate *float64   `json:"base_estimate"` // pola normal sebelum koreksi tren
	TrendFactor  *float64   `json:"trend_factor"`  // penjualan terbaru ÷ pola normal (nil = tidak bisa dihitung)
	TrendPercent *int       `json:"trend_percent"` // (faktor − 1) × 100
	TrendApplied bool       `json:"trend_applied"` // true bila faktor dipakai pada estimasi
	TrendDays    []TrendDay `json:"trend_days"`    // hari kerja terbaru yang dibandingkan
	Warnings     []string   `json:"warnings"`
	Formula      string     `json:"formula"`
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

func dateKey(d time.Time) string { return d.Format("2006-01-02") }

// Recommend menghitung rekomendasi untuk target (tanggal lokal toko) dari histori sebelum target.
func Recommend(history []Obs, target time.Time, cfg Config) Result {
	from := target.AddDate(0, 0, -cfg.LookbackDays)
	r := Rationale{
		NeededDays:    cfg.MinTotal,
		WindowFrom:    dateKey(from),
		WindowTo:      dateKey(target.AddDate(0, 0, -1)),
		Weekday:       HariName(target),
		BufferPercent: cfg.BufferPercent,
		Capacity:      cfg.Capacity,
		Warnings:      []string{},
		ValuesUsed:    []UsedValue{},
		TrendDays:     []TrendDay{},
	}

	var valid []Obs
	recorded := map[string]bool{}
	var first time.Time
	for _, o := range history {
		if o.Date.Before(from) || !o.Date.Before(target) {
			continue // hanya data sebelum tanggal target (tanpa kebocoran masa depan)
		}
		recorded[dateKey(o.Date)] = true
		if first.IsZero() || o.Date.Before(first) {
			first = o.Date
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
	// Hari tanpa input (sejak rekap pertama dalam jendela) dianggap libur.
	if !first.IsZero() {
		for d := first; d.Before(target); d = d.AddDate(0, 0, 1) {
			if !recorded[dateKey(d)] {
				r.NoInputDays++
			}
		}
		r.ClosedDays += r.NoInputDays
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
		return Result{Method: MethodColdStart, Rationale: r, ModelVersion: version(cfg)}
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

	sameDay := filterWeekday(pool, target.Weekday())
	weekdayMode := len(sameDay) >= cfg.MinWeekday
	var used []Obs
	if weekdayMode {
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
		r.ValuesUsed = append(r.ValuesUsed, UsedValue{Date: dateKey(o.Date), Sold: *o.Sold, Stockout: o.Stockout != nil && *o.Stockout})
	}
	r.ObservationsUsed = len(used)
	est := Median(vals)
	mean := round2(float64(sum) / float64(len(vals)))
	mn, mx := minMax(vals)
	r.Mean, r.Min, r.Max = &mean, &mn, &mx

	// ---------- Koreksi tren (stat-v2) ----------
	trendNote := ""
	if cfg.TrendAdjust {
		if t, ok := trend(pool, target, est, weekdayMode, cfg); ok {
			pct := int(math.Round((t.factor - 1) * 100))
			f := round2(t.factor)
			r.TrendFactor, r.TrendPercent, r.TrendDays = &f, &pct, t.days
			if math.Abs(t.factor-1) >= cfg.TrendMinChange {
				base := round2(est)
				r.BaseEstimate = &base
				r.TrendApplied = true
				applied := math.Max(cfg.TrendMin, math.Min(cfg.TrendMax, t.factor))
				if applied != t.factor {
					r.Warnings = append(r.Warnings, fmt.Sprintf(
						"Perubahan penjualan sangat besar (%+d%%); koreksi dibatasi %+d%%. Periksa apakah ada kondisi khusus.",
						pct, int(math.Round((applied-1)*100))))
					fa := round2(applied)
					r.TrendFactor = &fa
				}
				est = round2(est * applied)
				dir := "di bawah"
				if t.factor > 1 {
					dir = "di atas"
				}
				trendNote = fmt.Sprintf(" Penjualan %d hari kerja terakhir %d%% %s biasanya, jadi estimasi ikut disesuaikan.",
					len(t.days), abs(pct), dir)
			}
		}
	}
	r.Estimate = &est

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
		r.Warnings = append(r.Warnings, fmt.Sprintf("Data terakhir tanggal %s sudah lebih dari 14 hari lalu.", dateKey(latest)))
	}

	if r.TrendApplied {
		basis := "biasanya " + fmtNum(*r.BaseEstimate) + " porsi"
		if r.Method == MethodWeekday {
			basis = fmt.Sprintf("biasanya hari %s laku %s porsi", r.Weekday, fmtNum(*r.BaseEstimate))
		}
		r.Summary = fmt.Sprintf("Estimasi %s porsi: %s.%s", fmtNum(est), basis, trendNote)
		r.Formula = fmt.Sprintf("round(%s × %s × (1 + %d%%)) = %d", fmtNum(*r.BaseEstimate), fmtFactor(*r.TrendFactor), cfg.BufferPercent, int(math.Round(withBuffer)))
	} else {
		basis := "median " + fmt.Sprint(len(used)) + " hari penjualan terbaru"
		if r.Method == MethodWeekday {
			basis = fmt.Sprintf("median %d hari %s terakhir", len(used), r.Weekday)
		}
		r.Summary = fmt.Sprintf("Estimasi %s porsi dari %s.", fmtNum(est), basis)
		r.Formula = fmt.Sprintf("round(%s × (1 + %d%%)) = %d", fmtNum(est), cfg.BufferPercent, int(math.Round(withBuffer)))
	}
	if r.CappedByCapacity {
		r.Formula += fmt.Sprintf(" → dibatasi kapasitas %d", rec)
	}
	return Result{Method: r.Method, Estimate: &est, Recommended: &rec, Rationale: r, ModelVersion: version(cfg)}
}

func version(cfg Config) string {
	if cfg.TrendAdjust {
		return ModelVersion
	}
	return "stat-v1"
}

type trendResult struct {
	factor float64 // level penjualan terbaru ÷ level yang tersirat dari pola normal
	days   []TrendDay
}

// trend membandingkan penjualan hari kerja terbaru dengan pola normal (estimasi stat-v1 = base).
//
// Setiap hari terbaru "dinormalkan" dengan indeks hari (mis. Jumat biasanya 1,4× hari di
// sekitarnya), lalu diambil mediannya = level sekarang. Faktor = level sekarang ÷ (base ÷ indeks
// target). Estimasi terkoreksi = base × faktor = indeks target × level sekarang, sehingga tidak
// bergantung pada median lama yang sedang "setengah berubah" (tidak ada perubahan yang dihitung dua kali).
func trend(pool []Obs, target time.Time, base float64, weekdayMode bool, cfg Config) (trendResult, bool) {
	if cfg.TrendDays < 3 || len(pool) < cfg.TrendDays || base <= 0 {
		return trendResult{}, false
	}
	recent := pool[:cfg.TrendDays] // pool terurut terbaru → terlama
	if target.Sub(recent[len(recent)-1].Date) > time.Duration(cfg.TrendMaxAge)*24*time.Hour {
		return trendResult{}, false // data terbaru sudah terlalu lama untuk menggambarkan kondisi sekarang
	}
	idx := func(time.Weekday) (float64, bool) { return 1, true }
	if weekdayMode {
		wi := weekdayIndex(pool, cfg)
		idx = func(wd time.Weekday) (float64, bool) { v, ok := wi[wd]; return v, ok }
	}
	ti, ok := idx(target.Weekday())
	if !ok {
		return trendResult{}, false
	}
	usual := base / ti // level "biasanya" yang tersirat dari estimasi normal
	var ratios []float64
	var days []TrendDay
	for i := len(recent) - 1; i >= 0; i-- { // urut lama → baru untuk ditampilkan
		o := recent[i]
		di, ok := idx(o.Date.Weekday())
		if !ok {
			continue
		}
		exp := usual * di
		ratio := float64(*o.Sold) / exp
		ratios = append(ratios, ratio)
		days = append(days, TrendDay{Date: dateKey(o.Date), Sold: *o.Sold, Expected: round2(exp), Ratio: round2(ratio)})
	}
	if len(ratios) < 3 {
		return trendResult{}, false
	}
	return trendResult{factor: medianF(ratios), days: days}, true
}

// weekdayIndex: seberapa ramai tiap hari dibanding hari-hari di sekitarnya (jendela ±3 hari).
// Karena dibandingkan dengan tetangga dekatnya, indeks ini tidak ikut bergeser saat level
// penjualan keseluruhan naik/turun.
func weekdayIndex(pool []Obs, cfg Config) map[time.Weekday]float64 {
	ratios := map[time.Weekday][]float64{}
	for _, o := range pool { // terbaru → terlama
		wd := o.Date.Weekday()
		if len(ratios[wd]) >= cfg.WeekdayN {
			continue
		}
		var win []int
		for _, p := range pool {
			if diff := p.Date.Sub(o.Date); diff <= 3*24*time.Hour && diff >= -3*24*time.Hour {
				win = append(win, *p.Sold)
			}
		}
		if len(win) < 3 { // termasuk hari itu sendiri; jendela pendek tetap dipakai bila ada celah libur/stok habis
			continue
		}
		if lvl := Median(win); lvl > 0 {
			ratios[wd] = append(ratios[wd], float64(*o.Sold)/lvl)
		}
	}
	out := map[time.Weekday]float64{}
	for wd, rs := range ratios {
		if len(rs) >= cfg.MinWeekday {
			if m := medianF(rs); m > 0 {
				out[wd] = m
			}
		}
	}
	return out
}

func filterWeekday(obs []Obs, wd time.Weekday) []Obs {
	var out []Obs
	for _, o := range obs {
		if o.Date.Weekday() == wd {
			out = append(out, o)
		}
	}
	return out
}

func soldOf(obs []Obs) []int {
	out := make([]int, len(obs))
	for i, o := range obs {
		out[i] = *o.Sold
	}
	return out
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

func medianF(v []float64) float64 {
	s := append([]float64(nil), v...)
	sort.Float64s(s)
	n := len(s)
	if n%2 == 1 {
		return s[n/2]
	}
	return (s[n/2-1] + s[n/2]) / 2
}

func minMax(v []int) (int, int) {
	mn, mx := v[0], v[0]
	for _, x := range v[1:] {
		mn, mx = min(mn, x), max(mx, x)
	}
	return mn, mx
}

func abs(x int) int {
	if x < 0 {
		return -x
	}
	return x
}

func round2(f float64) float64 { return math.Round(f*100) / 100 }

func fmtNum(f float64) string {
	if f == math.Trunc(f) {
		return fmt.Sprintf("%.0f", f)
	}
	return fmt.Sprintf("%.1f", f)
}

func fmtFactor(f float64) string { return fmt.Sprintf("%.2f", f) }
