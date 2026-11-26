package history

import (
	"testing"
	"time"
)

func ip(v int) *int   { return &v }
func bp(v bool) *bool { return &v }

var today = time.Date(2026, 11, 26, 0, 0, 0, 0, time.UTC)

func TestValidate(t *testing.T) {
	cases := []struct {
		name      string
		in        Input
		wantField string // "" = valid
	}{
		{"valid lengkap", Input{MenuID: "m", BusinessDate: "2026-11-20", Produced: ip(50), Sold: ip(45), Wasted: ip(3), Stockout: bp(false)}, ""},
		{"hanya sold boleh", Input{MenuID: "m", BusinessDate: "2026-11-20", Sold: ip(10)}, ""},
		{"sold nol valid (beda dengan null)", Input{MenuID: "m", BusinessDate: "2026-11-20", Sold: ip(0)}, ""},
		{"sold > produced ditolak", Input{MenuID: "m", BusinessDate: "2026-11-20", Produced: ip(40), Sold: ip(45)}, "sold"},
		{"wasted > sisa ditolak", Input{MenuID: "m", BusinessDate: "2026-11-20", Produced: ip(50), Sold: ip(45), Wasted: ip(6)}, "wasted"},
		{"wasted = sisa boleh", Input{MenuID: "m", BusinessDate: "2026-11-20", Produced: ip(50), Sold: ip(45), Wasted: ip(5)}, ""},
		{"wasted > produced ditolak", Input{MenuID: "m", BusinessDate: "2026-11-20", Produced: ip(5), Wasted: ip(6)}, "wasted"},
		{"negatif ditolak", Input{MenuID: "m", BusinessDate: "2026-11-20", Sold: ip(-1)}, "sold"},
		{"tanggal kosong ditolak", Input{MenuID: "m", Sold: ip(1)}, "business_date"},
		{"tanggal masa depan ditolak", Input{MenuID: "m", BusinessDate: "2026-11-27", Sold: ip(1)}, "business_date"},
		{"format tanggal salah", Input{MenuID: "m", BusinessDate: "20/11/2026", Sold: ip(1)}, "business_date"},
		{"semua kosong ditolak", Input{MenuID: "m", BusinessDate: "2026-11-20"}, "sold"},
		{"hari tutup valid", Input{MenuID: "m", BusinessDate: "2026-11-22", IsClosed: true}, ""},
		{"hari tutup dengan penjualan ditolak", Input{MenuID: "m", BusinessDate: "2026-11-22", IsClosed: true, Sold: ip(3)}, "is_closed"},
		{"menu wajib", Input{BusinessDate: "2026-11-20", Sold: ip(1)}, "menu_id"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			in := tc.in
			f := Validate(&in, today)
			if tc.wantField == "" && len(f) > 0 {
				t.Fatalf("harap valid, dapat %v", f)
			}
			if tc.wantField != "" {
				if _, ok := f[tc.wantField]; !ok {
					t.Fatalf("harap error pada %q, dapat %v", tc.wantField, f)
				}
			}
		})
	}
}

func TestDerived(t *testing.T) {
	if Unsold(nil, ip(3)) != nil {
		t.Fatal("unsold harus nil bila produced tidak diketahui")
	}
	if got := *Unsold(ip(50), ip(45)); got != 5 {
		t.Fatalf("unsold = %d", got)
	}
	if RemainingNonWasted(ip(50), ip(45), nil) != nil {
		t.Fatal("remaining harus nil bila wasted tidak diketahui")
	}
	if got := *RemainingNonWasted(ip(50), ip(45), ip(3)); got != 2 {
		t.Fatalf("remaining = %d", got)
	}
}
