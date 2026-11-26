package recommendation

import (
	"testing"
	"time"
)

func ip(v int) *int   { return &v }
func bp(v bool) *bool { return &v }

// target: Kamis 26 Nov 2026
var target = time.Date(2026, 11, 26, 0, 0, 0, 0, time.UTC)

func day(back int) time.Time { return target.AddDate(0, 0, -back) }

func TestColdStartTidakMengarangAngka(t *testing.T) {
	var h []Obs
	for i := 1; i <= 6; i++ {
		h = append(h, Obs{Date: day(i), Sold: ip(40)})
	}
	r := Recommend(h, target, DefaultConfig())
	if r.Method != MethodColdStart || r.Recommended != nil || r.Estimate != nil {
		t.Fatalf("harap cold_start tanpa angka, dapat %+v", r)
	}
	if r.Rationale.ValidDays != 6 || r.Rationale.NeededDays != 7 {
		t.Fatalf("rationale salah: %+v", r.Rationale)
	}
}

func TestHariTutupDanNullTidakDihitung(t *testing.T) {
	var h []Obs
	for i := 1; i <= 6; i++ {
		h = append(h, Obs{Date: day(i), Sold: ip(40)})
	}
	h = append(h, Obs{Date: day(7), IsClosed: true}, Obs{Date: day(8)}) // tutup & tidak diketahui
	r := Recommend(h, target, DefaultConfig())
	if r.Method != MethodColdStart {
		t.Fatalf("hari tutup/null tidak boleh dihitung sebagai data valid: %s", r.Method)
	}
	if r.Rationale.ClosedDays != 1 {
		t.Fatalf("closed days = %d", r.Rationale.ClosedDays)
	}
}

func TestMedianAgregat(t *testing.T) {
	sold := []int{10, 20, 30, 40, 50, 60, 70}
	var h []Obs
	for i, s := range sold {
		h = append(h, Obs{Date: day(i + 1), Sold: ip(s), Stockout: bp(false)})
	}
	r := Recommend(h, target, DefaultConfig())
	if r.Method != MethodMedian {
		t.Fatalf("method = %s", r.Method)
	}
	if *r.Estimate != 40 || *r.Recommended != 40 {
		t.Fatalf("estimate=%v rec=%v", *r.Estimate, *r.Recommended)
	}
}

func TestWeekdayMedianDipakaiBilaCukup(t *testing.T) {
	var h []Obs
	// 4 minggu: Kamis selalu 80, hari lain 30.
	for i := 1; i <= 28; i++ {
		s := 30
		if day(i).Weekday() == time.Thursday {
			s = 80
		}
		h = append(h, Obs{Date: day(i), Sold: ip(s), Stockout: bp(false)})
	}
	r := Recommend(h, target, DefaultConfig())
	if r.Method != MethodWeekday || *r.Recommended != 80 {
		t.Fatalf("harap weekday median 80, dapat %s %v", r.Method, *r.Recommended)
	}
	if r.Rationale.Weekday != "Kamis" {
		t.Fatalf("weekday = %s", r.Rationale.Weekday)
	}
}

func TestStockoutDikeluarkanBilaDataCukup(t *testing.T) {
	var h []Obs
	for i := 1; i <= 10; i++ {
		h = append(h, Obs{Date: day(i), Sold: ip(50), Stockout: bp(false)})
	}
	h = append(h, Obs{Date: day(11), Sold: ip(5), Stockout: bp(true)})
	cfg := DefaultConfig()
	cfg.MinWeekday = 99 // paksa median agregat
	r := Recommend(h, target, cfg)
	if *r.Estimate != 50 || r.Rationale.ExcludedStockoutDays != 1 {
		t.Fatalf("stockout harus dikeluarkan: est=%v excluded=%d", *r.Estimate, r.Rationale.ExcludedStockoutDays)
	}
}

func TestStockoutDipakaiDenganPeringatanBilaDataKurang(t *testing.T) {
	var h []Obs
	for i := 1; i <= 7; i++ {
		so := i <= 2
		h = append(h, Obs{Date: day(i), Sold: ip(40), Stockout: &so})
	}
	r := Recommend(h, target, DefaultConfig())
	if r.Method == MethodColdStart || r.Rationale.ExcludedStockoutDays != 0 || len(r.Rationale.Warnings) == 0 {
		t.Fatalf("harap dipakai + peringatan: %+v", r.Rationale)
	}
}

func TestBufferDanKapasitas(t *testing.T) {
	var h []Obs
	for i := 1; i <= 7; i++ {
		h = append(h, Obs{Date: day(i), Sold: ip(100), Stockout: bp(false)})
	}
	cfg := DefaultConfig()
	cfg.BufferPercent = 10
	r := Recommend(h, target, cfg)
	if *r.Recommended != 110 {
		t.Fatalf("buffer 10%% dari 100 = 110, dapat %d", *r.Recommended)
	}
	cfg.Capacity = ip(90)
	r = Recommend(h, target, cfg)
	if *r.Recommended != 90 || !r.Rationale.CappedByCapacity {
		t.Fatalf("harap dibatasi kapasitas 90, dapat %d", *r.Recommended)
	}
}

func TestTidakMemakaiDataMasaDepan(t *testing.T) {
	var h []Obs
	for i := 1; i <= 7; i++ {
		h = append(h, Obs{Date: day(i), Sold: ip(10), Stockout: bp(false)})
	}
	h = append(h, Obs{Date: target, Sold: ip(999)}, Obs{Date: target.AddDate(0, 0, 1), Sold: ip(999)})
	r := Recommend(h, target, DefaultConfig())
	if *r.Estimate != 10 {
		t.Fatalf("data pada/sesudah target bocor ke estimasi: %v", *r.Estimate)
	}
}

func TestMedianGenap(t *testing.T) {
	if got := Median([]int{4, 1, 3, 2}); got != 2.5 {
		t.Fatalf("median = %v", got)
	}
}

func TestBacktestStabil(t *testing.T) {
	var h []Obs
	for i := 1; i <= 60; i++ {
		h = append(h, Obs{Date: day(i), Sold: ip(40), Stockout: bp(false)})
	}
	res := Backtest(h, target, 28, DefaultConfig())
	eng := res.Scores[0]
	if eng.N == 0 || *eng.MAE != 0 || !eng.Better {
		t.Fatalf("data konstan harus MAE 0: %+v", eng)
	}
}
