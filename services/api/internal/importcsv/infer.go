package importcsv

import (
	"sort"
	"strings"
)

// colStats meringkas isi satu kolom untuk menebak artinya.
type colStats struct {
	header                         string
	filled, dates, nums, bools, tx int
	sum                            float64
	vals                           []int // nilai numerik per baris (-1 = kosong/bukan angka)
	distinct                       map[string]bool
	avgLen                         float64
}

func analyze(t Table, idx int) colStats {
	s := colStats{header: t.Headers[idx], distinct: map[string]bool{}}
	limit := min(len(t.Rows), 300)
	totalLen := 0
	for _, rec := range t.Rows[:limit] {
		v := ""
		if idx < len(rec) {
			v = strings.TrimSpace(rec[idx])
		}
		if v == "" {
			s.vals = append(s.vals, -1)
			continue
		}
		s.filled++
		totalLen += len(v)
		s.distinct[strings.ToLower(v)] = true
		isNum := false
		if _, ok := ParseDateFlexible(v); ok {
			s.dates++
		} else if n, err := ParseCount(v); err == nil && n != nil {
			s.nums++
			s.sum += float64(*n)
			s.vals = append(s.vals, *n)
			isNum = true
		} else if b, err := ParseBool(v); err == nil && b != nil {
			s.bools++
		} else {
			s.tx++
		}
		if !isNum {
			s.vals = append(s.vals, -1)
		}
	}
	if s.filled > 0 {
		s.avgLen = float64(totalLen) / float64(s.filled)
	}
	return s
}

func (s colStats) frac(n int) float64 {
	if s.filled == 0 {
		return 0
	}
	return float64(n) / float64(s.filled)
}

// isSequence: kolom nomor urut/ID (001, 002, 003, …) — bukan jumlah porsi.
func (s colStats) isSequence() bool {
	var prev, n int
	for _, v := range s.vals {
		if v < 0 {
			continue
		}
		if n > 0 && v != prev+1 {
			return false
		}
		prev = v
		n++
	}
	return n >= 3
}

func (s colStats) mean() float64 {
	if s.nums == 0 {
		return 0
	}
	return s.sum / float64(s.nums)
}

// InferMapping melengkapi pemetaan berdasarkan ISI kolom, untuk file yang judul kolomnya
// tidak standar atau urutannya acak. Kolom yang sudah dipetakan tidak diubah.
func InferMapping(t Table, mapping map[string]string) map[string]string {
	out := map[string]string{}
	used := map[string]bool{}
	for k, v := range mapping {
		out[k] = v
		used[v] = true
	}
	var cols []colStats
	for i, h := range t.Headers {
		if !used[h] && strings.TrimSpace(h) != "" {
			cols = append(cols, analyze(t, i))
		}
	}
	take := func(field string, pick func(c colStats) (float64, bool)) {
		if _, done := out[field]; done {
			return
		}
		best, bestScore := -1, 0.0
		for i, c := range cols {
			if used[c.header] {
				continue
			}
			if score, ok := pick(c); ok && score > bestScore {
				best, bestScore = i, score
			}
		}
		if best >= 0 {
			out[field] = cols[best].header
			used[cols[best].header] = true
		}
	}
	take("business_date", func(c colStats) (float64, bool) { return c.frac(c.dates), c.frac(c.dates) >= 0.8 })
	// Nama menu: teks pendek yang berulang (bukan catatan panjang yang hampir selalu unik).
	take("menu_name", func(c colStats) (float64, bool) {
		f := c.frac(c.tx)
		// Nama menu lebih bervariasi daripada kolom kategori (Makanan/Minuman).
		return float64(len(c.distinct)) + f, f >= 0.8 && c.avgLen <= 40 && len(c.distinct) >= 1
	})
	take("category", func(c colStats) (float64, bool) {
		f := c.frac(c.tx)
		// Harus terisi di hampir semua baris (kolom catatan biasanya banyak kosong).
		full := len(c.vals) > 0 && float64(c.filled) >= 0.9*float64(len(c.vals))
		return f, full && f >= 0.8 && c.avgLen <= 25 && len(c.distinct) >= 1 && len(c.distinct) <= 8
	})
	take("stockout", func(c colStats) (float64, bool) { return c.frac(c.bools), c.frac(c.bools) >= 0.8 })

	// Kolom angka porsi (abaikan yang tampak seperti rupiah: rata-rata > 5.000).
	var nums []colStats
	for _, c := range cols {
		if !used[c.header] && c.frac(c.nums) >= 0.8 && c.mean() <= 5000 && !c.isSequence() {
			nums = append(nums, c)
		}
	}
	sort.Slice(nums, func(i, j int) bool { return nums[i].mean() > nums[j].mean() })
	need := []string{}
	for _, f := range []string{"produced", "sold", "wasted"} {
		if _, done := out[f]; !done {
			need = append(need, f)
		}
	}
	assign := func(field string, c colStats) {
		out[field] = c.header
		used[c.header] = true
	}
	_, hasSold := out["sold"]
	switch {
	case len(nums) == 0:
	case len(nums) >= 3 && len(need) == 3:
		// Terbesar = diproduksi, kedua = terjual, terkecil = terbuang.
		assign("produced", nums[0])
		assign("sold", nums[1])
		assign("wasted", nums[len(nums)-1])
	case len(nums) == 1 && !hasSold:
		assign("sold", nums[0])
	case len(nums) >= 2 && !hasSold:
		a, b := nums[0], nums[1] // a rata-rata lebih besar
		if b.mean() >= 0.45*a.mean() {
			assign("produced", a) // pasangan diproduksi ≥ terjual
			assign("sold", b)
		} else {
			assign("sold", a) // nilai kecil = terbuang
			assign("wasted", b)
		}
	default:
		// "sold" sudah ada: sisanya diisi sesuai besar relatif terhadap terjual.
		for _, c := range nums {
			if _, done := out["produced"]; !done && c.mean() >= 0.45*meanOf(t, out["sold"]) {
				assign("produced", c)
			} else if _, done := out["wasted"]; !done {
				assign("wasted", c)
			}
		}
	}
	take("note", func(c colStats) (float64, bool) { return c.frac(c.tx), c.frac(c.tx) >= 0.3 })
	return out
}

func meanOf(t Table, header string) float64 {
	for i, h := range t.Headers {
		if h == header {
			return analyze(t, i).mean()
		}
	}
	return 0
}
