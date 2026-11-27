package recommendation

import (
	"math"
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
	v1 := DefaultConfig()
	v1.TrendAdjust = false // uji median murni (stat-v1)
	r := Recommend(h, target, v1)
	if r.Method != MethodMedian {
		t.Fatalf("method = %s", r.Method)
	}
	if *r.Estimate != 40 || *r.Recommended != 40 {
		t.Fatalf("estimate=%v rec=%v", *r.Estimate, *r.Recommended)
	}
	// Data ini terus turun (70 → 10): stat-v2 harus mengoreksi ke bawah.
	r2 := Recommend(h, target, DefaultConfig())
	if !r2.Rationale.TrendApplied || *r2.Estimate >= 40 {
		t.Fatalf("stat-v2 harus mendeteksi penurunan: %+v", r2.Rationale)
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

// ---------- stat-v2: koreksi tren & hari tanpa input ----------

// seri membuat histori 70 hari sebelum `end` (eksklusif) dengan pola mingguan:
// Jumat & Sabtu lebih ramai. level(d) mengatur tingkat penjualan pada tanggal d.
func seri(end time.Time, level func(d time.Time) float64) []Obs {
	pola := map[time.Weekday]float64{time.Friday: 1.4, time.Saturday: 1.2}
	var h []Obs
	for i := 70; i >= 1; i-- {
		d := end.AddDate(0, 0, -i)
		f, ok := pola[d.Weekday()]
		if !ok {
			f = 1
		}
		h = append(h, Obs{Date: d, Sold: ip(int(math.Round(level(d) * f))), Stockout: bp(false)})
	}
	return h
}

func TestTrenTurunMendadakDisesuaikanDalamHitunganHari(t *testing.T) {
	drop := target.AddDate(0, 0, -30) // penjualan turun 40% mulai 30 hari sebelum target
	level := func(d time.Time) float64 {
		if d.Before(drop) {
			return 50
		}
		return 30
	}
	all := seri(target.AddDate(0, 0, 1), level)
	v1 := DefaultConfig()
	v1.TrendAdjust = false
	// Uji setiap hari mulai 4 hari setelah penurunan: estimasi harus dekat level baru.
	for k := 4; k <= 29; k++ {
		tgt := drop.AddDate(0, 0, k)
		r := Recommend(all, tgt, DefaultConfig())
		want := 30.0
		if f := map[time.Weekday]float64{time.Friday: 1.4, time.Saturday: 1.2}[tgt.Weekday()]; f > 0 {
			want *= f
		}
		if got := *r.Estimate; math.Abs(got-want)/want > 0.15 {
			t.Fatalf("hari ke-%d setelah turun (%s): estimasi %.1f, harap ≈%.0f (rationale: %s)", k, HariName(tgt), got, want, r.Rationale.Summary)
		}
		if k == 7 {
			old := Recommend(all, tgt, v1)
			if math.Abs(*old.Estimate-want)/want < 0.3 {
				t.Fatalf("skenario uji tidak membuktikan apa pun: v1 sudah dekat (%.1f)", *old.Estimate)
			}
			if !r.Rationale.TrendApplied || r.Rationale.TrendPercent == nil || *r.Rationale.TrendPercent > -30 {
				t.Fatalf("harap koreksi tren turun ±40%%, dapat %+v", r.Rationale)
			}
		}
	}
}

func TestDataStabilTidakDikoreksi(t *testing.T) {
	noise := []float64{0, 2, -1, 3, -2, 1, -3}
	i := 0
	h := seri(target, func(time.Time) float64 { i++; return 50 + noise[i%len(noise)] })
	r := Recommend(h, target, DefaultConfig())
	v1 := DefaultConfig()
	v1.TrendAdjust = false
	old := Recommend(h, target, v1)
	if r.Rationale.TrendApplied || *r.Estimate != *old.Estimate {
		t.Fatalf("data stabil tidak boleh dikoreksi: v2=%v v1=%v %+v", *r.Estimate, *old.Estimate, r.Rationale)
	}
	if r.Rationale.TrendFactor == nil {
		t.Fatal("faktor tren tetap dihitung untuk ditampilkan")
	}
}

func TestSatuHariAnehTidakMemicuKoreksi(t *testing.T) {
	h := seri(target, func(time.Time) float64 { return 50 })
	h[len(h)-1].Sold = ip(10) // kemarin sangat sepi (mis. hujan deras)
	r := Recommend(h, target, DefaultConfig())
	if r.Rationale.TrendApplied {
		t.Fatalf("satu hari aneh tidak boleh menggeser rekomendasi: %+v", r.Rationale)
	}
}

func TestHariTanpaInputDianggapLiburLaluJadiHariKerjaSetelahDiisi(t *testing.T) {
	var h []Obs
	for i := 2; i <= 20; i++ {
		if i == 5 || i == 6 {
			continue // tidak diinput → libur
		}
		h = append(h, Obs{Date: day(i), Sold: ip(40)})
	}
	// Kemarin (day 1) belum diinput.
	r := Recommend(h, target, DefaultConfig())
	if r.Rationale.NoInputDays != 3 || r.Rationale.ClosedDays != 3 {
		t.Fatalf("harap 3 hari tanpa input dianggap libur, dapat no_input=%d closed=%d", r.Rationale.NoInputDays, r.Rationale.ClosedDays)
	}
	if r.Rationale.ValidDays != 17 {
		t.Fatalf("valid days = %d", r.Rationale.ValidDays)
	}
	// Besoknya penjual mengisi rekap kemarin → kemarin jadi hari kerja.
	h = append(h, Obs{Date: day(1), Sold: ip(44)})
	r = Recommend(h, target, DefaultConfig())
	if r.Rationale.NoInputDays != 2 || r.Rationale.ValidDays != 18 {
		t.Fatalf("setelah diisi: no_input=%d valid=%d", r.Rationale.NoInputDays, r.Rationale.ValidDays)
	}
	// Hari sebelum rekap pertama tidak dihitung sebagai libur.
	if r.Rationale.ClosedDays != 2 {
		t.Fatalf("closed days = %d", r.Rationale.ClosedDays)
	}
}
