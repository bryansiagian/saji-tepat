package report

import (
	"fmt"
	"net/http"
	"sort"
	"time"
	"unicode/utf8"

	"github.com/gin-gonic/gin"
	"github.com/xuri/excelize/v2"

	"github.com/sajitepat/api/internal/history"
	"github.com/sajitepat/api/internal/httpx"
	"github.com/sajitepat/api/internal/tenant"
)

type exportRow struct {
	date     time.Time
	menuID   string
	menuName string
	active   bool
	produced *int
	sold     *int
	wasted   *int
	stockout *bool
	closed   bool
	note     *string
	source   string
	cost     *int64
	price    *int64
}

type xlsxStyles struct {
	title, subtitle, header, cell, cellAlt, date, dateAlt, num, numAlt, numBold, numBoldAlt, center, centerAlt, closed, totalLabel, totalNum, totalMoney, pct, pctAlt, money, moneyAlt int
}

func makeStyles(f *excelize.File) (xlsxStyles, error) {
	borderThin := []excelize.Border{
		{Type: "left", Color: "E2E8E4", Style: 1},
		{Type: "right", Color: "E2E8E4", Style: 1},
		{Type: "top", Color: "E2E8E4", Style: 1},
		{Type: "bottom", Color: "E2E8E4", Style: 1},
	}
	borderTotal := []excelize.Border{
		{Type: "top", Color: "1E7A4E", Style: 2},
		{Type: "bottom", Color: "1E7A4E", Style: 2},
		{Type: "left", Color: "D3EADC", Style: 1},
		{Type: "right", Color: "D3EADC", Style: 1},
	}
	fillAlt := excelize.Fill{Type: "pattern", Color: []string{"F7FAF8"}, Pattern: 1}
	fillWhite := excelize.Fill{Type: "pattern", Color: []string{"FFFFFF"}, Pattern: 1}
	fillTotal := excelize.Fill{Type: "pattern", Color: []string{"EAF4EE"}, Pattern: 1}

	newSt := func(s *excelize.Style) (int, error) { return f.NewStyle(s) }
	var st xlsxStyles
	var err error
	if st.title, err = newSt(&excelize.Style{Font: &excelize.Font{Bold: true, Size: 14, Color: "0F5135"}}); err != nil {
		return st, err
	}
	if st.subtitle, err = newSt(&excelize.Style{Font: &excelize.Font{Size: 10, Color: "5A6660"}}); err != nil {
		return st, err
	}
	if st.header, err = newSt(&excelize.Style{
		Font:      &excelize.Font{Bold: true, Size: 10, Color: "FFFFFF"},
		Fill:      excelize.Fill{Type: "pattern", Color: []string{"1E7A4E"}, Pattern: 1},
		Alignment: &excelize.Alignment{Horizontal: "center", Vertical: "center", WrapText: true},
		Border:    borderThin,
	}); err != nil {
		return st, err
	}
	rowStyle := func(fill excelize.Fill, hAlign string, bold bool, numFmt string, color string) (int, error) {
		return newSt(&excelize.Style{
			Font:         &excelize.Font{Bold: bold, Size: 10, Color: color},
			Fill:         fill,
			Alignment:    &excelize.Alignment{Horizontal: hAlign, Vertical: "center"},
			Border:       borderThin,
			CustomNumFmt: strPtr(numFmt),
		})
	}
	st.cell, _ = rowStyle(fillWhite, "left", false, "", "18231E")
	st.cellAlt, _ = rowStyle(fillAlt, "left", false, "", "18231E")
	st.date, _ = rowStyle(fillWhite, "center", false, "dd/mm/yyyy", "18231E")
	st.dateAlt, _ = rowStyle(fillAlt, "center", false, "dd/mm/yyyy", "18231E")
	st.num, _ = rowStyle(fillWhite, "right", false, "#,##0", "18231E")
	st.numAlt, _ = rowStyle(fillAlt, "right", false, "#,##0", "18231E")
	st.numBold, _ = rowStyle(fillWhite, "right", true, "#,##0", "0F5135")
	st.numBoldAlt, _ = rowStyle(fillAlt, "right", true, "#,##0", "0F5135")
	st.center, _ = rowStyle(fillWhite, "center", false, "", "46534C")
	st.centerAlt, _ = rowStyle(fillAlt, "center", false, "", "46534C")
	st.closed, _ = rowStyle(fillWhite, "center", false, "", "7B857F")
	st.pct, _ = rowStyle(fillWhite, "right", false, "0.0\"%\"", "18231E")
	st.pctAlt, _ = rowStyle(fillAlt, "right", false, "0.0\"%\"", "18231E")
	st.money, _ = rowStyle(fillWhite, "right", false, "\"Rp \"#,##0", "18231E")
	st.moneyAlt, _ = rowStyle(fillAlt, "right", false, "\"Rp \"#,##0", "18231E")

	st.totalLabel, _ = newSt(&excelize.Style{
		Font:      &excelize.Font{Bold: true, Size: 10, Color: "0F5135"},
		Fill:      fillTotal,
		Alignment: &excelize.Alignment{Horizontal: "left", Vertical: "center"},
		Border:    borderTotal,
	})
	st.totalNum, _ = newSt(&excelize.Style{
		Font:         &excelize.Font{Bold: true, Size: 10, Color: "0F5135"},
		Fill:         fillTotal,
		Alignment:    &excelize.Alignment{Horizontal: "right", Vertical: "center"},
		Border:       borderTotal,
		CustomNumFmt: strPtr("#,##0"),
	})
	st.totalMoney, _ = newSt(&excelize.Style{
		Font:         &excelize.Font{Bold: true, Size: 10, Color: "0F5135"},
		Fill:         fillTotal,
		Alignment:    &excelize.Alignment{Horizontal: "right", Vertical: "center"},
		Border:       borderTotal,
		CustomNumFmt: strPtr("\"Rp \"#,##0"),
	})
	return st, nil
}

func strPtr(s string) *string {
	if s == "" {
		return nil
	}
	return &s
}

func sourceLabel(s string) string {
	switch s {
	case "manual":
		return "Manual"
	case "vision_confirmed":
		return "Scan AI"
	case "csv":
		return "CSV"
	default:
		return s
	}
}

func stockoutLabel(v *bool) string {
	if v == nil {
		return "—"
	}
	if *v {
		return "Ya"
	}
	return "Tidak"
}

// ExportXLSX mengekspor rekap harian + ringkasan per menu dalam format Excel (.xlsx) yang rapi.
func (h *Handler) ExportXLSX(c *gin.Context) {
	t := tenant.From(c)
	from, to, ok := parseRange(c, t)
	if !ok {
		return
	}
	var storeName string
	_ = h.Pool.QueryRow(c, `SELECT name FROM stores WHERE id=$1`, t.StoreID).Scan(&storeName)

	qRows, err := h.Pool.Query(c, `SELECT d.business_date, d.menu_id, m.name, m.active, d.produced, d.sold, d.wasted,
			d.stockout, d.is_closed, d.note, d.source, m.cost_per_portion_idr, m.price_idr
		FROM daily_records d JOIN menus m ON m.id=d.menu_id
		WHERE d.store_id=$1 AND d.business_date BETWEEN $2 AND $3
		ORDER BY d.business_date, lower(m.name)`, t.StoreID, from, to)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	defer qRows.Close()

	var list []exportRow
	byMenu := map[string]*MenuTotals{}
	for qRows.Next() {
		var r exportRow
		if err := qRows.Scan(&r.date, &r.menuID, &r.menuName, &r.active, &r.produced, &r.sold, &r.wasted,
			&r.stockout, &r.closed, &r.note, &r.source, &r.cost, &r.price); err != nil {
			httpx.Fail(c, err)
			return
		}
		list = append(list, r)
		mt, exists := byMenu[r.menuID]
		if !exists {
			mt = &MenuTotals{MenuID: r.menuID, MenuName: r.menuName, Active: r.active}
			byMenu[r.menuID] = mt
		}
		mt.Totals.add(r.produced, r.sold, r.wasted, r.stockout, r.closed, r.cost, r.price)
	}
	qRows.Close()

	var perMenu []MenuTotals
	for _, mt := range byMenu {
		mt.Totals.finish()
		perMenu = append(perMenu, *mt)
	}
	sort.Slice(perMenu, func(i, j int) bool { return perMenu[i].Sold > perMenu[j].Sold })

	f := excelize.NewFile()
	defer f.Close()

	st, err := makeStyles(f)
	if err != nil {
		httpx.Fail(c, err)
		return
	}

	const sheetDaily = "Rekap Harian"
	const sheetSummary = "Ringkasan per Menu"
	_ = f.SetSheetName("Sheet1", sheetDaily)
	_, _ = f.NewSheet(sheetSummary)

	writeHeaderBanner := func(sheet, title string) {
		_ = f.SetCellValue(sheet, "A1", title)
		_ = f.SetCellStyle(sheet, "A1", "A1", st.title)
		_ = f.SetRowHeight(sheet, 1, 24)
		_ = f.SetCellValue(sheet, "A2", fmt.Sprintf("Periode: %s – %s", from.Format("02/01/2006"), to.Format("02/01/2006")))
		_ = f.SetCellStyle(sheet, "A2", "A2", st.subtitle)
		_ = f.SetRowHeight(sheet, 2, 18)
	}

	// ---------- Sheet 1: Rekap Harian ----------
	titleDaily := "Laporan Rekap Penjualan"
	if storeName != "" {
		titleDaily += " — " + storeName
	}
	writeHeaderBanner(sheetDaily, titleDaily)

	headersDaily := []string{"Tanggal", "Menu", "Diproduksi", "Terjual", "Terbuang", "Sisa", "Stok Habis", "Status", "Sumber", "Catatan"}
	for idx, hd := range headersDaily {
		cell, _ := excelize.CoordinatesToCellName(idx+1, 4)
		_ = f.SetCellValue(sheetDaily, cell, hd)
		_ = f.SetCellStyle(sheetDaily, cell, cell, st.header)
	}
	_ = f.SetRowHeight(sheetDaily, 4, 26)
	_ = f.SetPanes(sheetDaily, &excelize.Panes{Freeze: true, Split: false, XSplit: 0, YSplit: 4, TopLeftCell: "A5", ActivePane: "bottomLeft"})

	maxMenuLen, maxNoteLen := 18, 18
	for i, r := range list {
		row := 5 + i
		alt := i%2 == 1
		pick := func(a, b int) int {
			if alt {
				return b
			}
			return a
		}
		_ = f.SetRowHeight(sheetDaily, row, 21)

		_ = f.SetCellValue(sheetDaily, fmt.Sprintf("A%d", row), r.date)
		_ = f.SetCellStyle(sheetDaily, fmt.Sprintf("A%d", row), fmt.Sprintf("A%d", row), pick(st.date, st.dateAlt))

		_ = f.SetCellValue(sheetDaily, fmt.Sprintf("B%d", row), r.menuName)
		_ = f.SetCellStyle(sheetDaily, fmt.Sprintf("B%d", row), fmt.Sprintf("B%d", row), pick(st.cell, st.cellAlt))
		if l := utf8.RuneCountInString(r.menuName); l > maxMenuLen {
			maxMenuLen = l
		}

		setIntCell := func(col string, val *int, bold bool) {
			addr := fmt.Sprintf("%s%d", col, row)
			if r.closed || val == nil {
				_ = f.SetCellValue(sheetDaily, addr, "—")
				_ = f.SetCellStyle(sheetDaily, addr, addr, pick(st.center, st.centerAlt))
				return
			}
			_ = f.SetCellValue(sheetDaily, addr, *val)
			if bold {
				_ = f.SetCellStyle(sheetDaily, addr, addr, pick(st.numBold, st.numBoldAlt))
			} else {
				_ = f.SetCellStyle(sheetDaily, addr, addr, pick(st.num, st.numAlt))
			}
		}

		setIntCell("C", r.produced, false)
		setIntCell("D", r.sold, true)
		setIntCell("E", r.wasted, false)
		setIntCell("F", history.Unsold(r.produced, r.sold), false)

		if r.closed {
			_ = f.SetCellValue(sheetDaily, fmt.Sprintf("G%d", row), "—")
			_ = f.SetCellValue(sheetDaily, fmt.Sprintf("H%d", row), "Tutup")
			_ = f.SetCellStyle(sheetDaily, fmt.Sprintf("G%d", row), fmt.Sprintf("H%d", row), st.closed)
		} else {
			_ = f.SetCellValue(sheetDaily, fmt.Sprintf("G%d", row), stockoutLabel(r.stockout))
			_ = f.SetCellStyle(sheetDaily, fmt.Sprintf("G%d", row), fmt.Sprintf("G%d", row), pick(st.center, st.centerAlt))
			_ = f.SetCellValue(sheetDaily, fmt.Sprintf("H%d", row), "Dijual")
			_ = f.SetCellStyle(sheetDaily, fmt.Sprintf("H%d", row), fmt.Sprintf("H%d", row), pick(st.center, st.centerAlt))
		}

		_ = f.SetCellValue(sheetDaily, fmt.Sprintf("I%d", row), sourceLabel(r.source))
		_ = f.SetCellStyle(sheetDaily, fmt.Sprintf("I%d", row), fmt.Sprintf("I%d", row), pick(st.center, st.centerAlt))

		note := ""
		if r.note != nil {
			note = *r.note
			if l := utf8.RuneCountInString(note); l > maxNoteLen {
				maxNoteLen = l
			}
		}
		_ = f.SetCellValue(sheetDaily, fmt.Sprintf("J%d", row), note)
		_ = f.SetCellStyle(sheetDaily, fmt.Sprintf("J%d", row), fmt.Sprintf("J%d", row), pick(st.cell, st.cellAlt))
	}

	if len(list) > 0 {
		last := 4 + len(list)
		tot := last + 1
		_ = f.SetRowHeight(sheetDaily, tot, 24)
		_ = f.SetCellValue(sheetDaily, fmt.Sprintf("A%d", tot), "Total")
		_ = f.SetCellValue(sheetDaily, fmt.Sprintf("B%d", tot), fmt.Sprintf("%d catatan", len(list)))
		_ = f.SetCellStyle(sheetDaily, fmt.Sprintf("A%d", tot), fmt.Sprintf("B%d", tot), st.totalLabel)
		for _, col := range []string{"C", "D", "E", "F"} {
			addr := fmt.Sprintf("%s%d", col, tot)
			_ = f.SetCellFormula(sheetDaily, addr, fmt.Sprintf("SUM(%s5:%s%d)", col, col, last))
			_ = f.SetCellStyle(sheetDaily, addr, addr, st.totalNum)
		}
		_ = f.SetCellStyle(sheetDaily, fmt.Sprintf("G%d", tot), fmt.Sprintf("J%d", tot), st.totalLabel)
	}

	_ = f.SetColWidth(sheetDaily, "A", "A", 14)
	_ = f.SetColWidth(sheetDaily, "B", "B", float64(min(maxMenuLen+4, 38)))
	_ = f.SetColWidth(sheetDaily, "C", "F", 13)
	_ = f.SetColWidth(sheetDaily, "G", "I", 13)
	_ = f.SetColWidth(sheetDaily, "J", "J", float64(min(maxNoteLen+4, 44)))

	// ---------- Sheet 2: Ringkasan per Menu ----------
	titleSum := "Ringkasan per Menu"
	if storeName != "" {
		titleSum += " — " + storeName
	}
	writeHeaderBanner(sheetSummary, titleSum)

	headersSum := []string{"Menu", "Diproduksi", "Terjual", "Terbuang", "% Terbuang", "Stok Habis", "Perkiraan Omzet", "Biaya Terbuang"}
	for idx, hd := range headersSum {
		cell, _ := excelize.CoordinatesToCellName(idx+1, 4)
		_ = f.SetCellValue(sheetSummary, cell, hd)
		_ = f.SetCellStyle(sheetSummary, cell, cell, st.header)
	}
	_ = f.SetRowHeight(sheetSummary, 4, 26)
	_ = f.SetPanes(sheetSummary, &excelize.Panes{Freeze: true, Split: false, XSplit: 0, YSplit: 4, TopLeftCell: "A5", ActivePane: "bottomLeft"})

	maxSumMenu := 20
	for i, mt := range perMenu {
		row := 5 + i
		alt := i%2 == 1
		pick := func(a, b int) int {
			if alt {
				return b
			}
			return a
		}
		_ = f.SetRowHeight(sheetSummary, row, 21)

		_ = f.SetCellValue(sheetSummary, fmt.Sprintf("A%d", row), mt.MenuName)
		_ = f.SetCellStyle(sheetSummary, fmt.Sprintf("A%d", row), fmt.Sprintf("A%d", row), pick(st.cell, st.cellAlt))
		if l := utf8.RuneCountInString(mt.MenuName); l > maxSumMenu {
			maxSumMenu = l
		}

		setSumInt := func(col string, known int, val int, bold bool) {
			addr := fmt.Sprintf("%s%d", col, row)
			if known == 0 {
				_ = f.SetCellValue(sheetSummary, addr, "—")
				_ = f.SetCellStyle(sheetSummary, addr, addr, pick(st.center, st.centerAlt))
				return
			}
			_ = f.SetCellValue(sheetSummary, addr, val)
			if bold {
				_ = f.SetCellStyle(sheetSummary, addr, addr, pick(st.numBold, st.numBoldAlt))
			} else {
				_ = f.SetCellStyle(sheetSummary, addr, addr, pick(st.num, st.numAlt))
			}
		}

		setSumInt("B", mt.ProducedKnown, mt.Produced, false)
		setSumInt("C", mt.SoldKnown, mt.Sold, true)
		setSumInt("D", mt.WastedKnown, mt.Wasted, false)

		pctAddr := fmt.Sprintf("E%d", row)
		if mt.WasteRate == nil {
			_ = f.SetCellValue(sheetSummary, pctAddr, "—")
			_ = f.SetCellStyle(sheetSummary, pctAddr, pctAddr, pick(st.center, st.centerAlt))
		} else {
			_ = f.SetCellValue(sheetSummary, pctAddr, *mt.WasteRate)
			_ = f.SetCellStyle(sheetSummary, pctAddr, pctAddr, pick(st.pct, st.pctAlt))
		}

		_ = f.SetCellValue(sheetSummary, fmt.Sprintf("F%d", row), mt.StockoutDays)
		_ = f.SetCellStyle(sheetSummary, fmt.Sprintf("F%d", row), fmt.Sprintf("F%d", row), pick(st.num, st.numAlt))

		setMoney := func(col string, val *int64) {
			addr := fmt.Sprintf("%s%d", col, row)
			if val == nil {
				_ = f.SetCellValue(sheetSummary, addr, "—")
				_ = f.SetCellStyle(sheetSummary, addr, addr, pick(st.center, st.centerAlt))
				return
			}
			_ = f.SetCellValue(sheetSummary, addr, *val)
			_ = f.SetCellStyle(sheetSummary, addr, addr, pick(st.money, st.moneyAlt))
		}
		setMoney("G", mt.RevenueIDR)
		setMoney("H", mt.WasteCostIDR)
	}

	if len(perMenu) > 0 {
		last := 4 + len(perMenu)
		tot := last + 1
		_ = f.SetRowHeight(sheetSummary, tot, 24)
		_ = f.SetCellValue(sheetSummary, fmt.Sprintf("A%d", tot), "Total")
		_ = f.SetCellStyle(sheetSummary, fmt.Sprintf("A%d", tot), fmt.Sprintf("A%d", tot), st.totalLabel)
		for _, col := range []string{"B", "C", "D", "F"} {
			addr := fmt.Sprintf("%s%d", col, tot)
			_ = f.SetCellFormula(sheetSummary, addr, fmt.Sprintf("SUM(%s5:%s%d)", col, col, last))
			_ = f.SetCellStyle(sheetSummary, addr, addr, st.totalNum)
		}
		_ = f.SetCellStyle(sheetSummary, fmt.Sprintf("E%d", tot), fmt.Sprintf("E%d", tot), st.totalLabel)
		for _, col := range []string{"G", "H"} {
			addr := fmt.Sprintf("%s%d", col, tot)
			_ = f.SetCellFormula(sheetSummary, addr, fmt.Sprintf("SUM(%s5:%s%d)", col, col, last))
			_ = f.SetCellStyle(sheetSummary, addr, addr, st.totalMoney)
		}
	}

	_ = f.SetColWidth(sheetSummary, "A", "A", float64(min(maxSumMenu+4, 38)))
	_ = f.SetColWidth(sheetSummary, "B", "F", 14)
	_ = f.SetColWidth(sheetSummary, "G", "H", 20)

	buf, err := f.WriteToBuffer()
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	c.Header("Content-Disposition", fmt.Sprintf(`attachment; filename="sajitepat-rekap-%s_%s.xlsx"`, from.Format("20060102"), to.Format("20060102")))
	c.Data(http.StatusOK, "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", buf.Bytes())
}
