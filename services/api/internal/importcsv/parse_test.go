package importcsv

import (
	"testing"
	"time"

	"github.com/xuri/excelize/v2"
)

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

func TestReadExcelAndDates(t *testing.T) {
	f := excelize.NewFile()
	defer f.Close()
	sh := f.GetSheetName(0)
	_ = f.SetCellValue(sh, "A1", "Laporan Penjualan Harian") // banner judul tunggal
	// Baris 2 kosong
	head := []string{"Tgl", "Makanan/Minuman", "Stok", "Laku", "Buang", "Status", ""}
	_ = f.SetSheetRow(sh, "A3", &head)

	// Baris 4: cell tanggal bertipe Excel date serial format mm-dd-yy (NumFmt 14) agar dipastikan aman dari terbalik MM/DD.
	dateStyle, err := f.NewStyle(&excelize.Style{NumFmt: 14})
	if err != nil {
		t.Fatal(err)
	}
	d := time.Date(2026, 12, 1, 0, 0, 0, 0, time.UTC)
	_ = f.SetCellValue(sh, "A4", d)
	_ = f.SetCellStyle(sh, "A4", "A4", dateStyle)
	row4Rest := []any{"Mie Gomak", 30, 27, 1, "-"}
	_ = f.SetSheetRow(sh, "B4", &row4Rest)
	row5 := []any{"02/12/2026", "Es Milo", 45, 40, 2, "habis"}
	_ = f.SetSheetRow(sh, "A6", &row5) // sengaja ada baris 5 kosong

	buf, err := f.WriteToBuffer()
	if err != nil {
		t.Fatal(err)
	}
	tb, err := ReadFile("rekap.xlsx", buf.Bytes())
	if err != nil {
		t.Fatal(err)
	}
	if len(tb.Headers) != 6 {
		t.Fatalf("headers = %v (ingin 6, kolom kosong di kanan harus dibuang)", tb.Headers)
	}
	if len(tb.Rows) != 2 {
		t.Fatalf("rows = %d, ingin 2", len(tb.Rows))
	}
	if tb.Rows[0][0] != "2026-12-01" || tb.Rows[0][1] != "Mie Gomak" {
		t.Fatalf("row 0 = %v", tb.Rows[0])
	}
	if tb.RowNumbers[0] != 4 || tb.RowNumbers[1] != 6 {
		t.Fatalf("row numbers = %v, ingin [4 6]", tb.RowNumbers)
	}
	if _, err := ReadFile("lama.xls", []byte("dummy")); err == nil {
		t.Fatal(".xls lama harus ditolak dengan pesan jelas")
	}
	if _, err := ReadFile("dok.pdf", []byte("dummy")); err == nil {
		t.Fatal(".pdf harus ditolak")
	}
}
