// Package importcsv: impor riwayat dari CSV dengan pratinjau, pemetaan kolom, validasi per baris,
// deteksi duplikat, dan commit eksplisit (tidak ada penulisan sebelum konfirmasi).
package importcsv

import (
	"bytes"
	"encoding/csv"
	"errors"
	"fmt"
	"io"
	"regexp"
	"strconv"
	"strings"
	"time"
	"unicode/utf8"
)

// Field target yang dikenali sistem.
// "category" bukan data rekap: dipakai sebagai kategori untuk menu baru yang dibuat dari file.
var Fields = []string{"business_date", "menu_name", "sold", "produced", "wasted", "stockout", "note", "category"}

var Required = []string{"business_date", "menu_name", "sold"}

// headerAliases: nama kolom yang umum dipakai penjual (dinormalisasi lowercase, spasi → _).
var headerAliases = map[string][]string{
	"business_date": {"business_date", "tanggal", "tgl", "date", "hari_tanggal"},
	"menu_name":     {"menu_name", "menu", "nama_menu", "item", "produk", "makanan"},
	"sold":          {"sold", "terjual", "jual", "laku", "qty_terjual", "porsi_terjual"},
	"produced":      {"produced", "diproduksi", "produksi", "dibuat", "masak", "porsi_dibuat"},
	"wasted":        {"wasted", "terbuang", "buang", "dibuang", "waste"},
	"stockout":      {"stockout", "stok_habis", "habis", "sold_out"},
	"note":          {"note", "catatan", "keterangan", "ket"},
	"category":      {"category", "kategori", "jenis_menu", "kelompok_menu", "golongan"},
}

func normHeader(s string) string {
	s = strings.ToLower(strings.TrimSpace(strings.TrimPrefix(s, string(rune(0xFEFF)))))
	return strings.Join(strings.FieldsFunc(s, func(r rune) bool { return r == ' ' || r == '-' || r == '_' }), "_")
}

// AutoMapping memetakan field → nama header asli berdasarkan alias.
func AutoMapping(headers []string) map[string]string {
	m := map[string]string{}
	for _, f := range Fields {
		for _, h := range headers {
			n := normHeader(h)
			for _, a := range headerAliases[f] {
				if n == a {
					if _, done := m[f]; !done {
						m[f] = h
					}
				}
			}
		}
	}
	return m
}

type Table struct {
	Headers []string
	Rows    [][]string
}

const MaxRows = 3000

// ReadTable membaca CSV dengan delimiter koma atau titik koma (Excel Indonesia).
func ReadTable(data []byte) (Table, error) {
	data = bytes.TrimPrefix(data, []byte("\xef\xbb\xbf"))
	if !utf8.Valid(data) {
		return Table{}, errors.New("File harus berupa teks CSV berenkode UTF-8.")
	}
	firstLine, _, _ := bytes.Cut(data, []byte("\n"))
	delim := ','
	if bytes.Count(firstLine, []byte(";")) > bytes.Count(firstLine, []byte(",")) {
		delim = ';'
	}
	r := csv.NewReader(bytes.NewReader(data))
	r.Comma = delim
	r.FieldsPerRecord = -1
	r.TrimLeadingSpace = true
	var t Table
	for i := 0; ; i++ {
		rec, err := r.Read()
		if err == io.EOF {
			break
		}
		if err != nil {
			return Table{}, fmt.Errorf("CSV tidak dapat dibaca pada baris %d: %v", i+1, err)
		}
		if i == 0 {
			t.Headers = rec
			continue
		}
		if isBlank(rec) {
			continue
		}
		if len(t.Rows) >= MaxRows {
			return Table{}, fmt.Errorf("Maksimal %d baris per impor. Pecah file menjadi beberapa bagian.", MaxRows)
		}
		t.Rows = append(t.Rows, rec)
	}
	if len(t.Headers) == 0 {
		return Table{}, errors.New("File CSV kosong.")
	}
	return t, nil
}

func isBlank(rec []string) bool {
	for _, v := range rec {
		if strings.TrimSpace(v) != "" {
			return false
		}
	}
	return true
}

var dateLayouts = []string{"2006-01-02", "02/01/2006", "2/1/2006", "02-01-2006", "2-1-2006", "2006/01/02"}

// ParseDateFlexible menerima YYYY-MM-DD atau DD/MM/YYYY (format Indonesia).
func ParseDateFlexible(s string) (string, bool) {
	s = strings.TrimSpace(s)
	for _, l := range dateLayouts {
		if d, err := time.Parse(l, s); err == nil {
			return d.Format("2006-01-02"), true
		}
	}
	return "", false
}

var thousands = regexp.MustCompile(`^\d{1,3}(\.\d{3})+$`)

// ParseCount: kosong → nil (tidak diketahui), angka bulat ≥ 0, desimal ditolak.
func ParseCount(s string) (*int, error) {
	s = strings.TrimSpace(s)
	if s == "" || s == "-" {
		return nil, nil
	}
	if thousands.MatchString(s) {
		s = strings.ReplaceAll(s, ".", "") // pemisah ribuan "1.200"
	}
	v, err := strconv.Atoi(s)
	if err != nil {
		return nil, errors.New("harus berupa bilangan bulat porsi")
	}
	return &v, nil
}

// ParseBool: kosong → nil (tidak diketahui).
func ParseBool(s string) (*bool, error) {
	switch strings.ToLower(strings.TrimSpace(s)) {
	case "":
		return nil, nil
	case "true", "ya", "y", "yes", "1", "habis", "stok habis", "sold out", "soldout", "habis terjual":
		b := true
		return &b, nil
	// Kolom "Status" dari file penjual: kata-kata ini berarti stok TIDAK habis.
	case "false", "tidak", "t", "no", "n", "0", "tidak habis", "belum habis", "terjual", "ada", "tersedia", "sisa", "masih ada", "normal":
		b := false
		return &b, nil
	}
	return nil, errors.New("isi true/false atau ya/tidak")
}
