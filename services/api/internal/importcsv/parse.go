// Package importcsv: impor riwayat dari CSV atau Excel (.xlsx) dengan pratinjau, pemetaan kolom,
// validasi per baris, deteksi duplikat, dan commit eksplisit (tidak ada penulisan sebelum konfirmasi).
package importcsv

import (
	"bytes"
	"encoding/csv"
	"errors"
	"fmt"
	"io"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/xuri/excelize/v2"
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
	"stockout":      {"stockout", "stok_habis", "stok_habis_di_hari_itu", "habis_di_hari_itu", "habis", "sold_out"},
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
	Headers    []string
	Rows       [][]string
	RowNumbers []int // nomor baris asli di file (opsional; fallback = i + 2)
}

const MaxRows = 3000

// ReadFile memilih parser sesuai ekstensi file (.csv/.txt atau .xlsx).
func ReadFile(filename string, data []byte) (Table, error) {
	switch strings.ToLower(filepath.Ext(filename)) {
	case ".xlsx":
		return ReadExcel(data)
	case ".csv", ".txt":
		return ReadTable(data)
	case ".xls":
		return Table{}, errors.New("Format .xls lama belum didukung. Simpan ulang file ke .xlsx atau .csv.")
	default:
		return Table{}, errors.New("Format file harus .csv atau .xlsx.")
	}
}

// ReadExcel membaca sheet pertama yang berisi data dari file Excel (.xlsx).
func ReadExcel(data []byte) (Table, error) {
	f, err := excelize.OpenReader(bytes.NewReader(data))
	if err != nil {
		return Table{}, errors.New("File Excel (.xlsx) tidak dapat dibaca atau rusak.")
	}
	defer f.Close()

	var date1904 bool
	if props, err := f.GetWorkbookProps(); err == nil && props.Date1904 != nil {
		date1904 = *props.Date1904
	}
	dateStyles := map[int]bool{}
	isDateStyle := func(styleID int) bool {
		if v, ok := dateStyles[styleID]; ok {
			return v
		}
		res := false
		if st, err := f.GetStyle(styleID); err == nil && st != nil {
			res = isExcelDateFormat(st.NumFmt, st.CustomNumFmt)
		}
		dateStyles[styleID] = res
		return res
	}

	type rawRow struct {
		num  int
		vals []string
	}
	var nonBlank []rawRow
	for _, sheet := range f.GetSheetList() {
		rows, err := f.GetRows(sheet)
		if err != nil {
			return Table{}, fmt.Errorf("Sheet %q tidak dapat dibaca: %v", sheet, err)
		}
		for rIdx, rec := range rows {
			vals := make([]string, len(rec))
			for cIdx, v := range rec {
				v = strings.TrimSpace(v)
				if v != "" {
					if axis, err := excelize.CoordinatesToCellName(cIdx+1, rIdx+1); err == nil {
						if ct, _ := f.GetCellType(sheet, axis); ct == excelize.CellTypeUnset || ct == excelize.CellTypeNumber || ct == excelize.CellTypeDate {
							if sid, err := f.GetCellStyle(sheet, axis); err == nil && isDateStyle(sid) {
								if rawVal, err := f.GetCellValue(sheet, axis, excelize.Options{RawCellValue: true}); err == nil {
									if num, err := strconv.ParseFloat(strings.TrimSpace(rawVal), 64); err == nil {
										if dt, err := excelize.ExcelDateToTime(num, date1904); err == nil {
											v = dt.Format("2006-01-02")
										}
									}
								}
							}
						}
					}
				}
				vals[cIdx] = v
			}
			if !isBlank(vals) {
				nonBlank = append(nonBlank, rawRow{num: rIdx + 1, vals: vals})
			}
		}
		if len(nonBlank) > 0 {
			break
		}
	}
	if len(nonBlank) == 0 {
		return Table{}, errors.New("File Excel kosong atau tidak memiliki data.")
	}

	// Lewati baris judul tunggal (mis. "Laporan Penjualan") bila tepat di bawahnya ada header multi-kolom.
	headIdx := 0
	if countFilled(nonBlank[0].vals) <= 1 {
		limit := min(len(nonBlank), 5)
		for i := 1; i < limit; i++ {
			if countFilled(nonBlank[i].vals) >= 2 {
				headIdx = i
				break
			}
		}
	}
	headers := trimTrailingEmpty(nonBlank[headIdx].vals)
	if len(headers) == 0 {
		return Table{}, errors.New("Header kolom di file Excel kosong.")
	}
	seenHead := map[string]int{}
	for i, h := range headers {
		h = strings.TrimSpace(h)
		if h == "" {
			h = fmt.Sprintf("Kolom %d", i+1)
		}
		if n := seenHead[h]; n > 0 {
			seenHead[h] = n + 1
			h = fmt.Sprintf("%s (%d)", h, n+1)
		} else {
			seenHead[h] = 1
		}
		headers[i] = h
	}

	tb := Table{Headers: headers}
	for _, r := range nonBlank[headIdx+1:] {
		if len(tb.Rows) >= MaxRows {
			return Table{}, fmt.Errorf("Maksimal %d baris per impor. Pecah file menjadi beberapa bagian.", MaxRows)
		}
		row := make([]string, len(headers))
		for i := 0; i < len(headers) && i < len(r.vals); i++ {
			row[i] = r.vals[i]
		}
		if isBlank(row) {
			continue
		}
		tb.Rows = append(tb.Rows, row)
		tb.RowNumbers = append(tb.RowNumbers, r.num)
	}
	return tb, nil
}

func isExcelDateFormat(numFmt int, custom *string) bool {
	if (numFmt >= 14 && numFmt <= 22) || (numFmt >= 45 && numFmt <= 47) {
		return true
	}
	if custom == nil {
		return false
	}
	s := strings.ToLower(*custom)
	return strings.ContainsAny(s, "yd") && strings.Contains(s, "m")
}

func countFilled(rec []string) int {
	n := 0
	for _, v := range rec {
		if strings.TrimSpace(v) != "" {
			n++
		}
	}
	return n
}

func trimTrailingEmpty(rec []string) []string {
	end := len(rec)
	for end > 0 && strings.TrimSpace(rec[end-1]) == "" {
		end--
	}
	out := make([]string, end)
	copy(out, rec[:end])
	return out
}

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

var dateLayouts = []string{
	"2006-01-02", "02/01/2006", "2/1/2006", "02-01-2006", "2-1-2006", "2006/01/02",
	"2006-01-02 15:04:05", "02/01/06", "2/1/06", "02-01-06", "2-1-06",
}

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
	return nil, errors.New("isi ya/tidak atau kosongkan")
}
