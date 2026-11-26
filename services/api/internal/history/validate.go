// Package history mengelola rekap harian per menu (produced/sold/wasted/stockout).
package history

import (
	"fmt"
	"strings"
	"time"
	"unicode/utf8"
)

const MaxPortions = 100000

// Input adalah satu rekap menu-per-hari. Pointer nil = tidak diketahui (BUKAN nol).
type Input struct {
	MenuID       string  `json:"menu_id"`
	BusinessDate string  `json:"business_date"`
	Produced     *int    `json:"produced"`
	Sold         *int    `json:"sold"`
	Wasted       *int    `json:"wasted"`
	Stockout     *bool   `json:"stockout"`
	IsClosed     bool    `json:"is_closed"`
	Note         *string `json:"note"`
}

// ParseDate menerima format YYYY-MM-DD.
func ParseDate(s string) (time.Time, bool) {
	d, err := time.Parse("2006-01-02", strings.TrimSpace(s))
	return d, err == nil
}

// Validate memeriksa aturan bisnis porsi. today = tanggal lokal toko hari ini.
// Mengembalikan map field -> pesan (kosong bila valid).
func Validate(in *Input, today time.Time) map[string]string {
	f := map[string]string{}
	if strings.TrimSpace(in.MenuID) == "" {
		f["menu_id"] = "Menu wajib dipilih."
	}
	d, ok := ParseDate(in.BusinessDate)
	switch {
	case strings.TrimSpace(in.BusinessDate) == "":
		f["business_date"] = "Tanggal wajib diisi."
	case !ok:
		f["business_date"] = "Format tanggal harus YYYY-MM-DD."
	case d.After(today):
		f["business_date"] = "Tanggal tidak boleh di masa depan."
	case d.Before(today.AddDate(-3, 0, 0)):
		f["business_date"] = "Tanggal terlalu lama (maksimal 3 tahun ke belakang)."
	default:
		in.BusinessDate = d.Format("2006-01-02")
	}
	check := func(name, label string, v *int) {
		if v == nil {
			return
		}
		if *v < 0 {
			f[name] = label + " tidak boleh negatif."
		} else if *v > MaxPortions {
			f[name] = fmt.Sprintf("%s terlalu besar (maks. %d porsi).", label, MaxPortions)
		}
	}
	check("produced", "Jumlah diproduksi", in.Produced)
	check("sold", "Jumlah terjual", in.Sold)
	check("wasted", "Jumlah terbuang", in.Wasted)
	if len(f) > 0 {
		return f
	}
	if in.Sold != nil && in.Produced != nil && *in.Sold > *in.Produced {
		f["sold"] = fmt.Sprintf("Terjual (%d) tidak boleh melebihi diproduksi (%d).", *in.Sold, *in.Produced)
	}
	if in.Wasted != nil && in.Produced != nil {
		if *in.Wasted > *in.Produced {
			f["wasted"] = fmt.Sprintf("Terbuang (%d) tidak boleh melebihi diproduksi (%d).", *in.Wasted, *in.Produced)
		} else if in.Sold != nil && *in.Sold <= *in.Produced && *in.Wasted > *in.Produced-*in.Sold {
			f["wasted"] = fmt.Sprintf("Terbuang (%d) tidak boleh melebihi sisa tidak terjual (%d).", *in.Wasted, *in.Produced-*in.Sold)
		}
	}
	if in.IsClosed {
		if pos(in.Produced) || pos(in.Sold) || pos(in.Wasted) {
			f["is_closed"] = "Hari tutup tidak boleh memiliki produksi/penjualan."
		}
		if in.Stockout != nil && *in.Stockout {
			f["stockout"] = "Hari tutup tidak bisa ditandai stok habis."
		}
	} else if in.Produced == nil && in.Sold == nil && in.Wasted == nil && in.Stockout == nil {
		f["sold"] = "Isi minimal satu angka (mis. terjual), atau tandai sebagai hari tutup."
	}
	if in.Note != nil {
		n := strings.TrimSpace(*in.Note)
		if n == "" {
			in.Note = nil
		} else if utf8.RuneCountInString(n) > 500 {
			f["note"] = "Catatan maksimal 500 karakter."
		} else {
			in.Note = &n
		}
	}
	return f
}

func pos(v *int) bool { return v != nil && *v > 0 }

// Unsold = produced - sold, hanya bila keduanya diketahui.
func Unsold(produced, sold *int) *int {
	if produced == nil || sold == nil {
		return nil
	}
	v := max(*produced-*sold, 0)
	return &v
}

// RemainingNonWasted = produced - sold - wasted, hanya bila ketiganya diketahui.
func RemainingNonWasted(produced, sold, wasted *int) *int {
	if produced == nil || sold == nil || wasted == nil {
		return nil
	}
	v := *produced - *sold - *wasted
	return &v
}
