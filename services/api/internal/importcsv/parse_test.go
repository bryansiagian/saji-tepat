package importcsv

import "testing"

func TestReadTableSemicolonAndMapping(t *testing.T) {
	data := []byte("\xef\xbb\xbfTanggal;Menu;Terjual;Dibuat\n01/11/2026;Nasi Goreng;45;50\n\n02/11/2026;NG;52;\n")
	tb, err := ReadTable(data)
	if err != nil {
		t.Fatal(err)
	}
	if len(tb.Rows) != 2 {
		t.Fatalf("rows = %d", len(tb.Rows))
	}
	m := AutoMapping(tb.Headers)
	for f, want := range map[string]string{"business_date": "Tanggal", "menu_name": "Menu", "sold": "Terjual", "produced": "Dibuat"} {
		if m[f] != want {
			t.Fatalf("mapping %s = %q, harap %q", f, m[f], want)
		}
	}
}

func TestParseCountNullVsZero(t *testing.T) {
	if v, err := ParseCount(""); v != nil || err != nil {
		t.Fatal("kosong harus nil (tidak diketahui)")
	}
	if v, _ := ParseCount("0"); v == nil || *v != 0 {
		t.Fatal("0 harus 0")
	}
	if v, _ := ParseCount("1.200"); v == nil || *v != 1200 {
		t.Fatal("pemisah ribuan")
	}
	if _, err := ParseCount("1.5"); err == nil {
		t.Fatal("desimal harus ditolak")
	}
	if _, err := ParseCount("Rp45rb"); err == nil {
		t.Fatal("teks rupiah harus ditolak")
	}
}

func TestParseDateFlexible(t *testing.T) {
	for in, want := range map[string]string{"2026-11-01": "2026-11-01", "01/11/2026": "2026-11-01", "1/11/2026": "2026-11-01", "05-11-2026": "2026-11-05"} {
		if got, ok := ParseDateFlexible(in); !ok || got != want {
			t.Fatalf("%s → %s (%v)", in, got, ok)
		}
	}
	if _, ok := ParseDateFlexible("besok"); ok {
		t.Fatal("tanggal tidak valid harus ditolak")
	}
}

func TestParseBool(t *testing.T) {
	if v, _ := ParseBool(""); v != nil {
		t.Fatal("kosong = tidak diketahui")
	}
	if v, _ := ParseBool("ya"); v == nil || !*v {
		t.Fatal("ya = true")
	}
	if v, _ := ParseBool("false"); v == nil || *v {
		t.Fatal("false = false")
	}
	if _, err := ParseBool("mungkin"); err == nil {
		t.Fatal("nilai asing harus error")
	}
}

func TestParseBoolStatusWords(t *testing.T) {
	for in, want := range map[string]bool{"Habis": true, "Sold Out": true, "Terjual": false, "Tersedia": false, "Sisa": false} {
		v, err := ParseBool(in)
		if err != nil || v == nil || *v != want {
			t.Errorf("%q: %v %v, harap %v", in, v, err, want)
		}
	}
	if _, err := ParseBool("mungkin"); err == nil {
		t.Error("kata tak dikenal harus tetap error")
	}
}
