package importcsv

import (
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"path/filepath"
	"sort"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/xuri/excelize/v2"

	"github.com/sajitepat/api/internal/ai"
	"github.com/sajitepat/api/internal/audit"
	"github.com/sajitepat/api/internal/history"
	"github.com/sajitepat/api/internal/httpx"
	"github.com/sajitepat/api/internal/menu"
	"github.com/sajitepat/api/internal/tenant"
)

type Handler struct {
	Pool     *pgxpool.Pool
	MaxBytes int64
	// AI menebak kategori menu baru & mengenali kolom yang tidak standar (nil = hanya aturan).
	AI *ai.Assistant
}

// stagedInput adalah baris valid di staging. NewMenu terisi bila menunya akan dibuat saat Simpan.
type stagedInput struct {
	history.Input
	NewMenu string `json:"new_menu,omitempty"`
}

type RowError struct {
	Field   string `json:"field"`
	Message string `json:"message"`
}

type PreviewRow struct {
	RowNumber        int                     `json:"row_number"`
	Raw              map[string]string       `json:"raw"`
	Parsed           *history.Input          `json:"parsed"`
	MenuName         string                  `json:"menu_name"`
	NewMenu          bool                    `json:"new_menu"` // menu belum terdaftar, akan dibuat saat Simpan
	Errors           []RowError              `json:"errors"`
	Duplicate        bool                    `json:"duplicate"`
	DuplicateChanged bool                    `json:"duplicate_changed,omitempty"`
	Existing         *history.ExistingRecord `json:"existing_record,omitempty"`
}

type Summary struct {
	Total             int `json:"total"`
	Valid             int `json:"valid"`
	Invalid           int `json:"invalid"`
	Duplicates        int `json:"duplicates"`
	DuplicatesChanged int `json:"duplicates_changed,omitempty"`
	DuplicatesSame    int `json:"duplicates_same,omitempty"`
	Created           int `json:"created,omitempty"`
	Replaced          int `json:"replaced,omitempty"`
	Skipped           int `json:"skipped,omitempty"`
	// Diisi saat commit: menu & kategori yang dibuat otomatis.
	MenusCreated      int `json:"menus_created,omitempty"`
	CategoriesCreated int `json:"categories_created,omitempty"`
}

type PreviewResponse struct {
	ImportID      string            `json:"import_id"`
	Filename      string            `json:"filename"`
	Headers       []string          `json:"headers"`
	Mapping       map[string]string `json:"mapping"`
	MissingFields []string          `json:"missing_fields"`
	UnknownMenus  []string          `json:"unknown_menus"`
	// NewMenus: menu yang akan ditambahkan otomatis beserta saran kategorinya.
	NewMenus []menu.NewMenu `json:"new_menus"`
	// AutoMapped: field yang kolomnya dikenali dari isi/AI (bukan dari judul kolom standar).
	AutoMapped []string `json:"auto_mapped"`
	// AISource: "agy"/"gemini" bila AI dipakai, "aturan" bila memakai aturan kata kunci.
	AISource string       `json:"ai_source"`
	Rows     []PreviewRow `json:"rows"`
	Summary       Summary           `json:"summary"`
}

// Template mengunduh contoh file CSV atau Excel (?format=xlsx) dalam bahasa Indonesia yang mudah diisi.
func (h *Handler) Template(c *gin.Context) {
	today := tenant.From(c).Today()
	d3 := today.AddDate(0, 0, -3).Format("02/01/2006")
	d2 := today.AddDate(0, 0, -2).Format("02/01/2006")
	d1 := today.AddDate(0, 0, -1).Format("02/01/2006")

	if strings.EqualFold(c.Query("format"), "xlsx") {
		f := excelize.NewFile()
		defer f.Close()
		sheet := f.GetSheetName(0)
		_ = f.SetSheetName(sheet, "Rekap Penjualan")
		sheet = "Rekap Penjualan"

		headStyle, _ := f.NewStyle(&excelize.Style{
			Font:      &excelize.Font{Bold: true, Color: "#FFFFFF", Size: 11},
			Fill:      excelize.Fill{Type: "pattern", Color: []string{"#1E7A4E"}, Pattern: 1},
			Alignment: &excelize.Alignment{Vertical: "center", Horizontal: "left"},
		})
		guideHeadStyle, _ := f.NewStyle(&excelize.Style{
			Font: &excelize.Font{Bold: true, Color: "#0F5135", Size: 11},
			Fill: excelize.Fill{Type: "pattern", Color: []string{"#EAF4EE"}, Pattern: 1},
		})

		rows := [][]any{
			{"Tanggal", "Nama Menu", "Kategori", "Diproduksi", "Terjual", "Terbuang", "Stok Habis", "Catatan"},
			{d3, "Nasi Goreng", "Makanan", 50, 45, 3, "Tidak", ""},
			{d2, "Es Teh Manis", "Minuman", 60, 55, 0, "Tidak", ""},
			{d1, "Mie Ayam", "Makanan", 40, 40, 0, "Ya", "habis di hari itu"},
			{d3, "Ayam Geprek", "Makanan", nil, 30, nil, nil, "hanya catat yang terjual"},
		}
		for rIdx, row := range rows {
			axis, _ := excelize.CoordinatesToCellName(1, rIdx+1)
			_ = f.SetSheetRow(sheet, axis, &row)
		}
		_ = f.SetRowHeight(sheet, 1, 24)
		_ = f.SetCellStyle(sheet, "A1", "H1", headStyle)
		for col, width := range map[string]float64{
			"A": 15, "B": 22, "C": 14, "D": 14, "E": 12, "F": 12, "G": 13, "H": 28,
		} {
			_ = f.SetColWidth(sheet, col, col, width)
		}

		// Sheet kedua: panduan singkat berbahasa Indonesia (tidak dibaca saat impor data).
		guide := "Panduan Pengisian"
		_, _ = f.NewSheet(guide)
		guideRows := [][]any{
			{"Kolom", "Wajib?", "Cara Mengisi"},
			{"Tanggal", "Wajib", "Tanggal jualan, contoh: 27/11/2026 atau 2026-11-27"},
			{"Nama Menu", "Wajib", "Nama makanan/minuman, contoh: Nasi Goreng"},
			{"Kategori", "Opsional", "Contoh: Makanan atau Minuman (menu baru otomatis masuk ke kategori ini)"},
			{"Diproduksi", "Opsional", "Jumlah porsi yang dimasak/disiapkan hari itu (kosongkan jika tidak dicatat)"},
			{"Terjual", "Wajib", "Jumlah porsi yang laku terjual (bilangan bulat, contoh: 45)"},
			{"Terbuang", "Opsional", "Porsi yang benar-benar dibuang/basi (sisa layak tidak perlu dimasukkan)"},
			{"Stok Habis", "Opsional", "Isi Ya jika stok menu habis di hari itu, Tidak jika masih ada sisa, atau kosongkan"},
			{"Catatan", "Opsional", "Catatan bebas, misalnya: hujan deras atau ada pesanan acara"},
			{"Tips", "-", "Kamu juga boleh mengunggah file Excel catatanmu sendiri tanpa format baku ini — AI akan membacanya otomatis."},
		}
		for rIdx, row := range guideRows {
			axis, _ := excelize.CoordinatesToCellName(1, rIdx+1)
			_ = f.SetSheetRow(guide, axis, &row)
		}
		_ = f.SetCellStyle(guide, "A1", "C1", guideHeadStyle)
		_ = f.SetColWidth(guide, "A", "A", 16)
		_ = f.SetColWidth(guide, "B", "B", 12)
		_ = f.SetColWidth(guide, "C", "C", 74)

		buf, err := f.WriteToBuffer()
		if err != nil {
			httpx.Fail(c, err)
			return
		}
		c.Header("Content-Disposition", `attachment; filename="template-sajitepat.xlsx"`)
		c.Data(http.StatusOK, "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", buf.Bytes())
		return
	}

	c.Header("Content-Disposition", `attachment; filename="template-sajitepat.csv"`)
	csvBody := fmt.Sprintf(
		"\xef\xbb\xbfTanggal,Nama Menu,Kategori,Diproduksi,Terjual,Terbuang,Stok Habis,Catatan\n"+
			"%s,Nasi Goreng,Makanan,50,45,3,Tidak,\n"+
			"%s,Es Teh Manis,Minuman,60,55,0,Tidak,\n"+
			"%s,Mie Ayam,Makanan,40,40,0,Ya,habis di hari itu\n"+
			"%s,Ayam Geprek,Makanan,,30,,,hanya catat yang terjual\n",
		d3, d2, d1, d3,
	)
	c.Data(http.StatusOK, "text/csv; charset=utf-8", []byte(csvBody))
}

// Preview mem-parsing CSV atau Excel (.xlsx), memvalidasi, lalu menyimpan ke staging (bukan ke rekap).
func (h *Handler) Preview(c *gin.Context) {
	t := tenant.From(c)
	c.Request.Body = http.MaxBytesReader(c.Writer, c.Request.Body, h.MaxBytes+1<<20)
	fh, err := c.FormFile("file")
	if err != nil {
		httpx.Fail(c, httpx.BadRequest("Unggah file CSV atau Excel (.xlsx) pada field 'file'."))
		return
	}
	if fh.Size > h.MaxBytes {
		httpx.Fail(c, httpx.BadRequest("Ukuran file terlalu besar."))
		return
	}
	f, err := fh.Open()
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	data, err := io.ReadAll(io.LimitReader(f, h.MaxBytes))
	f.Close()
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	table, err := ReadFile(fh.Filename, data)
	if err != nil {
		httpx.Fail(c, httpx.BadRequest(err.Error()))
		return
	}
	mapping := AutoMapping(table.Headers)
	if raw := c.PostForm("mapping"); raw != "" {
		var custom map[string]string
		if err := json.Unmarshal([]byte(raw), &custom); err != nil {
			httpx.Fail(c, httpx.BadRequest("Format mapping tidak valid."))
			return
		}
		for k, v := range custom {
			if !contains(Fields, k) {
				continue
			}
			if v == "" {
				delete(mapping, k)
			} else if contains(table.Headers, v) {
				mapping[k] = v
			}
		}
	}

	userMapped := c.PostForm("mapping") != ""
	aiSource := ""
	autoMapped := []string{}
	if !userMapped {
		before := map[string]bool{}
		for k := range mapping {
			before[k] = true
		}
		// Judul kolom tidak standar: minta AI dulu (bila aktif), lalu tebak dari isi kolom.
		// AI membaca file bila ada kolom yang judulnya tidak dikenali alias standar
		// (CSV tiap penjual berbeda). Template standar tidak perlu AI agar tetap cepat.
		known := map[string]bool{}
		for _, v := range mapping {
			known[v] = true
		}
		unknownCols := false
		for _, hd := range table.Headers {
			if strings.TrimSpace(hd) != "" && !known[hd] {
				unknownCols = true
			}
		}
		if unknownCols && h.AI != nil && h.AI.Provider != nil {
			sample := table.Rows[:min(len(table.Rows), 8)]
			if got, src := h.AI.MapColumns(c, table.Headers, sample); got != nil {
				used := map[string]bool{}
				for _, v := range mapping {
					used[v] = true
				}
				for k, v := range got {
					if _, ok := mapping[k]; !ok && !used[v] {
						mapping[k] = v
						used[v] = true
					}
				}
				aiSource = src
			}
		}
		mapping = InferMapping(table, mapping)
		for _, f := range Fields {
			if _, ok := mapping[f]; ok && !before[f] {
				autoMapped = append(autoMapped, f)
			}
		}
	}
	autoMenus := c.PostForm("auto_menus") != "false"

	resp := PreviewResponse{Filename: filepath.Base(fh.Filename), Headers: table.Headers, Mapping: mapping,
		MissingFields: []string{}, UnknownMenus: []string{}, NewMenus: []menu.NewMenu{}, AutoMapped: autoMapped, Rows: []PreviewRow{}}
	for _, f := range Required {
		if _, ok := mapping[f]; !ok {
			resp.MissingFields = append(resp.MissingFields, f)
		}
	}

	res, err := menu.LoadResolver(c, h.Pool, t.StoreID)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	today := t.Today()
	existing, err := history.ExistingRecords(c, h.Pool, t.StoreID, today.AddDate(-3, 0, 0), today)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	colIdx := map[string]int{}
	for i, hd := range table.Headers {
		colIdx[hd] = i
	}
	cell := func(rec []string, field string) string {
		hd, ok := mapping[field]
		if !ok {
			return ""
		}
		if i := colIdx[hd]; i < len(rec) {
			return strings.TrimSpace(rec[i])
		}
		return ""
	}
	unknown := map[string]bool{}
	newMenus := map[string]string{} // Key -> nama (ejaan pertama yang ditemui)
	var newOrder []string
	newMenuOf := map[int]string{} // nomor baris -> nama menu baru
	fileCats := map[string]map[string]int{} // Key menu baru -> kategori di file -> jumlah
	seen := map[string]int{}
	for i, rec := range table.Rows {
		rowNum := i + 2
		if i < len(table.RowNumbers) && table.RowNumbers[i] > 0 {
			rowNum = table.RowNumbers[i]
		}
		row := PreviewRow{RowNumber: rowNum, Raw: map[string]string{}, Errors: []RowError{}}
		for j, hd := range table.Headers {
			if j < len(rec) {
				row.Raw[hd] = rec[j]
			}
		}
		addErr := func(field, msg string) { row.Errors = append(row.Errors, RowError{field, msg}) }
		if len(resp.MissingFields) > 0 {
			addErr("mapping", "Kolom wajib belum dipetakan.")
			resp.Rows = append(resp.Rows, row)
			continue
		}
		in := history.Input{}
		if d, ok := ParseDateFlexible(cell(rec, "business_date")); ok {
			in.BusinessDate = d
		} else {
			in.BusinessDate = cell(rec, "business_date")
			if in.BusinessDate != "" {
				addErr("business_date", "Format tanggal tidak dikenali (pakai YYYY-MM-DD atau DD/MM/YYYY).")
			}
		}
		row.MenuName = cell(rec, "menu_name")
		if row.MenuName == "" {
			addErr("menu_name", "Nama menu kosong.")
		} else if ref, ok := res.Resolve(row.MenuName); ok {
			in.MenuID = ref.ID
			row.MenuName = ref.Name
		} else if name := menu.CleanName(row.MenuName); autoMenus && name != "" {
			// Menu belum terdaftar: akan dibuat otomatis saat Simpan (kategori disarankan AI).
			k := menu.Key(name)
			if _, ok := newMenus[k]; !ok {
				newMenus[k] = name
				newOrder = append(newOrder, k)
			}
			if cat := strings.TrimSpace(cell(rec, "category")); cat != "" {
				if fileCats[k] == nil {
					fileCats[k] = map[string]int{}
				}
				fileCats[k][strings.Join(strings.Fields(cat), " ")]++
			}
			row.MenuName = newMenus[k]
			row.NewMenu = true
			newMenuOf[row.RowNumber] = row.MenuName
			in.MenuID = "new:" + k // penanda sementara untuk validasi & deteksi duplikat
		} else {
			unknown[row.MenuName] = true
			addErr("menu_name", fmt.Sprintf("Menu \"%s\" belum terdaftar. Tambahkan menu atau alias terlebih dahulu.", row.MenuName))
		}
		var perr error
		if in.Sold, perr = ParseCount(cell(rec, "sold")); perr != nil {
			addErr("sold", "Terjual "+perr.Error()+".")
		} else if in.Sold == nil {
			addErr("sold", "Jumlah terjual wajib diisi.")
		}
		if in.Produced, perr = ParseCount(cell(rec, "produced")); perr != nil {
			addErr("produced", "Diproduksi "+perr.Error()+".")
		}
		if in.Wasted, perr = ParseCount(cell(rec, "wasted")); perr != nil {
			addErr("wasted", "Terbuang "+perr.Error()+".")
		}
		if in.Stockout, perr = ParseBool(cell(rec, "stockout")); perr != nil {
			addErr("stockout", "Stok habis: "+perr.Error()+".")
		}
		if n := cell(rec, "note"); n != "" {
			in.Note = &n
		}
		if len(row.Errors) == 0 {
			fe := history.Validate(&in, today)
			keys := make([]string, 0, len(fe))
			for k := range fe {
				keys = append(keys, k)
			}
			sort.Strings(keys)
			for _, k := range keys {
				addErr(k, fe[k])
			}
		}
		if len(row.Errors) == 0 {
			key := in.MenuID + "|" + in.BusinessDate
			if prev, dup := seen[key]; dup {
				addErr("business_date", fmt.Sprintf("Duplikat dengan baris %d di file yang sama.", prev))
			} else {
				seen[key] = row.RowNumber
				if rec, dup := existing[key]; dup {
					row.Duplicate = true
					recCopy := rec
					row.Existing = &recCopy
					row.DuplicateChanged = !history.SameValues(rec, in)
				}
			}
		}
		if len(row.Errors) == 0 {
			if row.NewMenu {
				in.MenuID = ""
			}
			row.Parsed = &in
		}
		resp.Rows = append(resp.Rows, row)
	}
	// Tampilkan rapi: urut tanggal lalu nama menu, walau isi file acak.
	sort.SliceStable(resp.Rows, func(i, j int) bool {
		a, b := resp.Rows[i], resp.Rows[j]
		da, db := "", ""
		if a.Parsed != nil {
			da = a.Parsed.BusinessDate
		}
		if b.Parsed != nil {
			db = b.Parsed.BusinessDate
		}
		if (da == "") != (db == "") {
			return da == "" // baris bermasalah di atas agar mudah dicek
		}
		if da != db {
			return da < db
		}
		return strings.ToLower(a.MenuName) < strings.ToLower(b.MenuName)
	})
	if len(newOrder) > 0 {
		names := make([]string, 0, len(newOrder))
		for _, k := range newOrder {
			names = append(names, newMenus[k])
		}
		existingCats, err := menu.CategoryNames(c, h.Pool, t.StoreID)
		if err != nil {
			httpx.Fail(c, err)
			return
		}
		// Kategori dari kolom file (mis. "Makanan"/"Minuman") diutamakan; sisanya ditebak AI.
		cats := map[string]string{}
		var guess []string
		for _, n := range names {
			best, bestN := "", 0
			for v, cnt := range fileCats[menu.Key(n)] {
				if cnt > bestN || cnt == bestN && v < best {
					best, bestN = v, cnt
				}
			}
			if cat := ai.CleanCategory(best, existingCats); cat != "" {
				cats[n] = cat
			} else {
				guess = append(guess, n)
			}
		}
		if len(guess) > 0 {
			got, src := h.AI.Categorize(c, guess, existingCats)
			for n, cat := range got {
				cats[n] = cat
			}
			if aiSource == "" || src != ai.SourceRules {
				aiSource = src
			}
		}
		for _, n := range names {
			cat := cats[n]
			exists := false
			for _, e := range existingCats {
				if strings.EqualFold(e, cat) {
					exists = true
				}
			}
			resp.NewMenus = append(resp.NewMenus, menu.NewMenu{Name: n, Category: cat, CategoryExists: exists})
		}
	}
	resp.AISource = aiSource
	for _, r := range resp.Rows {
		resp.Summary.Total++
		if len(r.Errors) > 0 {
			resp.Summary.Invalid++
		} else {
			resp.Summary.Valid++
			if r.Duplicate {
				resp.Summary.Duplicates++
				if r.DuplicateChanged {
					resp.Summary.DuplicatesChanged++
				} else {
					resp.Summary.DuplicatesSame++
				}
			}
		}
	}
	for name := range unknown {
		resp.UnknownMenus = append(resp.UnknownMenus, name)
	}
	sort.Strings(resp.UnknownMenus)

	mapJSON, _ := json.Marshal(mapping)
	sumJSON, _ := json.Marshal(resp.Summary)
	newJSON, _ := json.Marshal(resp.NewMenus)
	err = pgx.BeginFunc(c, h.Pool, func(tx pgx.Tx) error {
		if err := tx.QueryRow(c, `INSERT INTO imports (store_id, type, status, filename, mapping, summary, created_by, new_menus)
			VALUES ($1,'csv','preview',$2,$3,$4,$5,$6) RETURNING id`, t.StoreID, resp.Filename, mapJSON, sumJSON, t.UserID, newJSON).
			Scan(&resp.ImportID); err != nil {
			return err
		}
		batch := &pgx.Batch{}
		for _, r := range resp.Rows {
			raw, _ := json.Marshal(r.Raw)
			var parsed []byte
			if r.Parsed != nil {
				parsed, _ = json.Marshal(stagedInput{Input: *r.Parsed, NewMenu: newMenuOf[r.RowNumber]})
			}
			errs, _ := json.Marshal(r.Errors)
			batch.Queue(`INSERT INTO import_rows (import_id, row_number, raw, parsed, errors, duplicate) VALUES ($1,$2,$3,$4,$5,$6)`,
				resp.ImportID, r.RowNumber, raw, parsed, errs, r.Duplicate)
		}
		return tx.SendBatch(c, batch).Close()
	})
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	c.JSON(http.StatusOK, resp)
}

type commitReq struct {
	DuplicateAction string `json:"duplicate_action"` // skip | replace
	// NewMenus: kategori final pilihan penjual untuk menu baru (opsional; default saran pratinjau).
	NewMenus []menu.NewMenu `json:"new_menus"`
}

// Commit menyimpan baris valid. Idempoten: commit kedua mengembalikan ringkasan yang sama.
func (h *Handler) Commit(c *gin.Context) {
	t := tenant.From(c)
	var req commitReq
	if err := httpx.BindJSON(c, &req); err != nil {
		httpx.Fail(c, err)
		return
	}
	if req.DuplicateAction == "" {
		req.DuplicateAction = "skip"
	}
	if req.DuplicateAction != "skip" && req.DuplicateAction != "replace" {
		httpx.Fail(c, httpx.Validation("Pilihan duplikat tidak valid.", map[string]string{"duplicate_action": "Pilih skip atau replace."}))
		return
	}
	importID := c.Param("id")
	var sum Summary
	var alreadyDone bool
	err := pgx.BeginFunc(c, h.Pool, func(tx pgx.Tx) error {
		var status string
		var sumRaw, newRaw []byte
		err := tx.QueryRow(c, `SELECT status, summary, new_menus FROM imports WHERE id=$1 AND store_id=$2 FOR UPDATE`, importID, t.StoreID).
			Scan(&status, &sumRaw, &newRaw)
		if errors.Is(err, pgx.ErrNoRows) || menu.IsInvalidUUID(err) {
			return httpx.NotFound("Impor tidak ditemukan.")
		}
		if err != nil {
			return err
		}
		_ = json.Unmarshal(sumRaw, &sum)
		switch status {
		case "committed":
			alreadyDone = true
			return nil
		case "cancelled":
			return httpx.Conflict("IMPORT_CANCELLED", "Impor ini sudah dibatalkan. Unggah ulang file.")
		}
		// Buat menu & kategori baru (kategori boleh diubah penjual sebelum Simpan).
		var planned []menu.NewMenu
		_ = json.Unmarshal(newRaw, &planned)
		override := map[string]string{}
		for _, nm := range req.NewMenus {
			override[menu.Key(nm.Name)] = nm.Category
		}
		for i := range planned {
			if cat, ok := override[menu.Key(planned[i].Name)]; ok {
				planned[i].Category = cat
			}
		}
		created, err := menu.EnsureMenus(c, tx, t.StoreID, planned)
		if err != nil {
			return err
		}
		sum.MenusCreated, sum.CategoriesCreated = created.MenusCreated, created.CategoriesCreated
		res, err := menu.LoadResolver(c, tx, t.StoreID)
		if err != nil {
			return err
		}
		rows, err := tx.Query(c, `SELECT parsed FROM import_rows WHERE import_id=$1 AND parsed IS NOT NULL ORDER BY row_number`, importID)
		if err != nil {
			return err
		}
		var inputs []history.Input
		for rows.Next() {
			var raw []byte
			if err := rows.Scan(&raw); err != nil {
				rows.Close()
				return err
			}
			var st stagedInput
			if err := json.Unmarshal(raw, &st); err != nil {
				rows.Close()
				return err
			}
			if st.NewMenu != "" {
				st.MenuID = created.IDs[menu.Key(st.NewMenu)]
			}
			inputs = append(inputs, st.Input)
		}
		rows.Close()
		if len(inputs) == 0 {
			return httpx.Validation("Tidak ada baris valid untuk disimpan.", nil)
		}
		today := t.Today()
		for _, in := range inputs {
			if _, ok := res.ByID(in.MenuID); !ok {
				sum.Skipped++
				continue
			}
			if fe := history.Validate(&in, today); len(fe) > 0 {
				sum.Skipped++
				continue
			}
			var exists bool
			if err := tx.QueryRow(c, `SELECT EXISTS(SELECT 1 FROM daily_records WHERE store_id=$1 AND menu_id=$2 AND business_date=$3)`,
				t.StoreID, in.MenuID, in.BusinessDate).Scan(&exists); err != nil {
				return err
			}
			if exists && req.DuplicateAction == "skip" {
				sum.Skipped++
				continue
			}
			act, err := history.Save(c, tx, t.StoreID, t.UserID, "csv", in)
			if err != nil {
				return err
			}
			switch act {
			case "created":
				sum.Created++
			case "updated":
				sum.Replaced++
			case "unchanged":
				sum.Skipped++
			}
		}
		sumJSON, _ := json.Marshal(sum)
		if _, err := tx.Exec(c, `UPDATE imports SET status='committed', summary=$2, committed_at=now() WHERE id=$1`, importID, sumJSON); err != nil {
			return err
		}
		return audit.Log(c, tx, t.StoreID, t.UserID, "import.commit", map[string]any{
			"import_id": importID, "created": sum.Created, "replaced": sum.Replaced, "skipped": sum.Skipped,
			"duplicate_action": req.DuplicateAction, "menus_created": sum.MenusCreated, "categories_created": sum.CategoriesCreated,
		})
	})
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"import_id": importID, "status": "committed", "already_committed": alreadyDone, "summary": sum})
}

func (h *Handler) Cancel(c *gin.Context) {
	t := tenant.From(c)
	tag, err := h.Pool.Exec(c, `UPDATE imports SET status='cancelled' WHERE id=$1 AND store_id=$2 AND status='preview'`, c.Param("id"), t.StoreID)
	if menu.IsInvalidUUID(err) || err == nil && tag.RowsAffected() == 0 {
		httpx.Fail(c, httpx.NotFound("Impor tidak ditemukan atau sudah diproses."))
		return
	}
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	c.Status(http.StatusNoContent)
}

type ImportItem struct {
	ID          string          `json:"id"`
	Filename    *string         `json:"filename"`
	Status      string          `json:"status"`
	Summary     json.RawMessage `json:"summary"`
	CreatedAt   time.Time       `json:"created_at"`
	CommittedAt *time.Time      `json:"committed_at"`
}

func (h *Handler) List(c *gin.Context) {
	t := tenant.From(c)
	rows, err := h.Pool.Query(c, `SELECT id, filename, status, summary, created_at, committed_at FROM imports
		WHERE store_id=$1 ORDER BY created_at DESC LIMIT 30`, t.StoreID)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	defer rows.Close()
	out := []ImportItem{}
	for rows.Next() {
		var it ImportItem
		if err := rows.Scan(&it.ID, &it.Filename, &it.Status, &it.Summary, &it.CreatedAt, &it.CommittedAt); err != nil {
			httpx.Fail(c, err)
			return
		}
		out = append(out, it)
	}
	c.JSON(http.StatusOK, gin.H{"imports": out})
}

func contains(list []string, v string) bool {
	for _, x := range list {
		if x == v {
			return true
		}
	}
	return false
}
