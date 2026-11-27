package recommendation

import (
	"math"
	"sort"
	"time"
)

// Backtest walk-forward: untuk setiap hari uji, prediksi HANYA memakai data sebelum hari itu,
// lalu dibandingkan dengan baseline sederhana. Hari stok habis/tutup/tanpa angka tidak dinilai
// karena nilai aktualnya bukan permintaan penuh.

type MethodScore struct {
	Name   string   `json:"name"`
	Label  string   `json:"label"`
	N      int      `json:"n"`
	MAE    *float64 `json:"mae"`
	WAPE   *float64 `json:"wape"`
	Bias   *float64 `json:"bias"`
	Better bool     `json:"better_than_baselines"`
}

type BacktestPoint struct {
	Date   string   `json:"date"`
	Actual int      `json:"actual"`
	Engine *int     `json:"engine"`
	V1     *int     `json:"stat_v1"`
	Naive  *int     `json:"naive_last"`
	Mean7  *float64 `json:"mean_7"`
}

type BacktestResult struct {
	Days   int             `json:"days"`
	From   string          `json:"from"`
	To     string          `json:"to"`
	Scores []MethodScore   `json:"scores"`
	Points []BacktestPoint `json:"points"`
	Note   string          `json:"note"`
}

func Backtest(history []Obs, today time.Time, days int, cfg Config) BacktestResult {
	cfg.BufferPercent = 0 // nilai akurasi estimasi permintaan, bukan buffer
	cfg.Capacity = nil
	sorted := append([]Obs(nil), history...)
	sort.Slice(sorted, func(i, j int) bool { return sorted[i].Date.Before(sorted[j].Date) })
	start := today.AddDate(0, 0, -days)
	res := BacktestResult{Days: days, From: start.Format("2006-01-02"), To: today.AddDate(0, 0, -1).Format("2006-01-02"),
		Points: []BacktestPoint{}}

	type acc struct {
		absErr, err, actual float64
		n                   int
	}
	var eng, v1, naive, mean7 acc
	v1cfg := cfg
	v1cfg.TrendAdjust = false
	add := func(a *acc, pred float64, actual int) {
		e := pred - float64(actual)
		a.absErr += math.Abs(e)
		a.err += e
		a.actual += float64(actual)
		a.n++
	}

	for _, o := range sorted {
		if o.Date.Before(start) || !o.Date.Before(today) || o.IsClosed || o.Sold == nil || (o.Stockout != nil && *o.Stockout) {
			continue
		}
		r := Recommend(sorted, o.Date, cfg)
		if r.Estimate == nil {
			continue // cold start: tidak ada prediksi untuk dinilai
		}
		var prev []int
		for i := len(sorted) - 1; i >= 0 && len(prev) < 7; i-- {
			p := sorted[i]
			if p.Date.Before(o.Date) && !p.IsClosed && p.Sold != nil {
				prev = append(prev, *p.Sold)
			}
		}
		if len(prev) == 0 {
			continue
		}
		var s int
		for _, v := range prev {
			s += v
		}
		m7 := round2(float64(s) / float64(len(prev)))
		engPred := int(math.Round(*r.Estimate))
		v1Pred := int(math.Round(*Recommend(sorted, o.Date, v1cfg).Estimate))
		nv := prev[0]
		add(&eng, float64(engPred), *o.Sold)
		add(&v1, float64(v1Pred), *o.Sold)
		add(&naive, float64(nv), *o.Sold)
		add(&mean7, m7, *o.Sold)
		res.Points = append(res.Points, BacktestPoint{Date: o.Date.Format("2006-01-02"), Actual: *o.Sold, Engine: &engPred, V1: &v1Pred, Naive: &nv, Mean7: &m7})
	}

	score := func(name, label string, a acc) MethodScore {
		ms := MethodScore{Name: name, Label: label, N: a.n}
		if a.n > 0 {
			mae, bias := round2(a.absErr/float64(a.n)), round2(a.err/float64(a.n))
			ms.MAE, ms.Bias = &mae, &bias
			if a.actual > 0 {
				w := round2(a.absErr / a.actual * 100)
				ms.WAPE = &w
			}
		}
		return ms
	}
	se := score("engine", "SajiTepat stat-v2 (pola hari + koreksi tren)", eng)
	s1 := score("stat_v1", "Versi lama stat-v1 (median hari sama saja)", v1)
	sn := score("naive_last", "Baseline: sama dengan hari terakhir", naive)
	sm := score("mean_7", "Baseline: rata-rata 7 hari", mean7)
	if se.MAE != nil && s1.MAE != nil && sn.MAE != nil && sm.MAE != nil {
		se.Better = *se.MAE <= *s1.MAE && *se.MAE <= *sn.MAE && *se.MAE <= *sm.MAE
	}
	res.Scores = []MethodScore{se, s1, sn, sm}
	switch {
	case eng.n == 0:
		res.Note = "Belum ada hari yang bisa dinilai (data belum cukup atau semua hari stok habis)."
	case eng.n < 14:
		res.Note = "Sampel uji masih sedikit; hasil belum dapat disimpulkan."
	default:
		res.Note = "Hasil uji mundur pada data toko ini saja; bukan jaminan akurasi di masa depan."
	}
	return res
}
