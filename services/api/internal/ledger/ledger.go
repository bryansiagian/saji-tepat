// Package ledger: Smart Ledger Scan — foto buku → AI → draft → tinjauan penjual → konfirmasi → rekap.
// Tidak ada penyimpanan otomatis dari hasil AI.
package ledger

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/sajitepat/api/internal/ai"
	"github.com/sajitepat/api/internal/audit"
	"github.com/sajitepat/api/internal/history"
	"github.com/sajitepat/api/internal/httpx"
	"github.com/sajitepat/api/internal/importcsv"
	"github.com/sajitepat/api/internal/ledger/vision"
	"github.com/sajitepat/api/internal/menu"
	"github.com/sajitepat/api/internal/tenant"
)

type Handler struct {
	Pool       *pgxpool.Pool
	Extractor  vision.Extractor // nil = fitur nonaktif
	UploadDir  string
	MaxBytes   int64
	DailyLimit int
	Retention  time.Duration
	Timeout    time.Duration
	// AI menebak kategori untuk menu baru yang terbaca dari foto (nil = aturan kata kunci).
	AI *ai.Assistant
}

// DraftRow: hasil AI yang sudah divalidasi ulang di backend + penanda tinjauan.
type DraftRow struct {
	Index        int      `json:"index"`
	RawText      string   `json:"raw_text"`
	BusinessDate *string  `json:"business_date"`
	MenuText     *string  `json:"menu_text"` // teks menu sesuai bacaan AI
	MenuID       *string  `json:"menu_id"`   // hasil pencocokan ke menu toko
	MenuName     *string  `json:"menu_name"`
	Sold         *int     `json:"sold"`
	Produced     *int     `json:"produced"`
	Wasted       *int     `json:"wasted"`
	Stockout     *bool    `json:"stockout"`
	NeedsReview  bool     `json:"needs_review"`
	Issues       []string `json:"issues"`
	Duplicate    bool     `json:"duplicate"`
	// NewMenu: menu belum terdaftar yang disarankan untuk dibuat, lengkap dengan kategori tebakan AI.
	NewMenu *menu.NewMenu `json:"new_menu,omitempty"`
}

type Scan struct {
	ID           string     `json:"id"`
	Status       string     `json:"status"`
	Provider     string     `json:"provider"`
	ErrorMessage *string    `json:"error_message"`
	Rows         []DraftRow `json:"rows"`
	DurationMs   *int       `json:"duration_ms"`
	HasImage     bool       `json:"has_image"`
	CreatedAt    time.Time  `json:"created_at"`
	FinishedAt   *time.Time `json:"finished_at"`
	ConfirmedAt  *time.Time `json:"confirmed_at"`
	ExpiresAt    time.Time  `json:"expires_at"`
}

type stored struct {
	Rows []DraftRow `json:"rows"`
}

func (h *Handler) enabled() bool { return h.Extractor != nil }

func (h *Handler) usedToday(ctx context.Context, t tenant.Tenant) (int, error) {
	var n int
	err := h.Pool.QueryRow(ctx, `SELECT count(*) FROM ledger_scans WHERE store_id=$1 AND created_at > now() - interval '24 hours'`, t.StoreID).Scan(&n)
	return n, err
}

// Config memberi tahu klien apakah scan tersedia dan sisa kuota harian.
func (h *Handler) Config(c *gin.Context) {
	t := tenant.From(c)
	used, err := h.usedToday(c, t)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	provider := ""
	if h.enabled() {
		provider = h.Extractor.Name()
	}
	c.JSON(http.StatusOK, gin.H{"enabled": h.enabled(), "provider": provider, "daily_limit": h.DailyLimit, "used_last_24h": used,
		"max_upload_mb": h.MaxBytes >> 20, "retention_days": int(h.Retention.Hours() / 24)})
}

var allowedMime = map[string]string{"image/jpeg": ".jpg", "image/png": ".png", "image/webp": ".webp"}

// Create menerima satu foto halaman, menyimpan sementara, lalu memproses di latar belakang (202).
func (h *Handler) Create(c *gin.Context) {
	t := tenant.From(c)
	if !h.enabled() {
		httpx.Fail(c, httpx.Unavailable("VISION_DISABLED", "Fitur scan buku sedang tidak aktif. Gunakan input manual atau CSV."))
		return
	}
	if c.PostForm("consent") != "true" {
		httpx.Fail(c, httpx.Validation("Persetujuan diperlukan.", map[string]string{
			"consent": "Setujui bahwa foto akan diproses oleh layanan AI pihak ketiga."}))
		return
	}
	used, err := h.usedToday(c, t)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	if used >= h.DailyLimit {
		httpx.Fail(c, httpx.TooMany(fmt.Sprintf("Batas %d scan per 24 jam tercapai. Gunakan input manual atau coba besok.", h.DailyLimit)))
		return
	}
	c.Request.Body = http.MaxBytesReader(c.Writer, c.Request.Body, h.MaxBytes+1<<20)
	fh, err := c.FormFile("image")
	if err != nil {
		httpx.Fail(c, httpx.BadRequest("Unggah foto pada field 'image'."))
		return
	}
	if fh.Size > h.MaxBytes {
		httpx.Fail(c, httpx.BadRequest(fmt.Sprintf("Ukuran foto maksimal %d MB.", h.MaxBytes>>20)))
		return
	}
	f, err := fh.Open()
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	defer f.Close()
	data, err := io.ReadAll(io.LimitReader(f, h.MaxBytes))
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	mime := http.DetectContentType(data) // cek isi file, bukan ekstensi
	ext, ok := allowedMime[mime]
	if !ok {
		httpx.Fail(c, httpx.BadRequest("File harus berupa foto JPG, PNG, atau WEBP."))
		return
	}

	var id string
	expires := time.Now().Add(h.Retention)
	if err := h.Pool.QueryRow(c, `INSERT INTO ledger_scans (store_id, provider, status, image_mime, created_by, expires_at)
		VALUES ($1,$2,'processing',$3,$4,$5) RETURNING id`, t.StoreID, h.Extractor.Name(), mime, t.UserID, expires).Scan(&id); err != nil {
		httpx.Fail(c, err)
		return
	}
	dir := filepath.Join(h.UploadDir, t.StoreID)
	path := filepath.Join(dir, id+ext)
	if err := os.MkdirAll(dir, 0o700); err == nil {
		err = os.WriteFile(path, data, 0o600)
	}
	if err != nil {
		_, _ = h.Pool.Exec(c, `UPDATE ledger_scans SET status='failed', error_message='Gagal menyimpan foto.', finished_at=now() WHERE id=$1`, id)
		httpx.Fail(c, err)
		return
	}
	if _, err := h.Pool.Exec(c, `UPDATE ledger_scans SET image_path=$2 WHERE id=$1`, id, path); err != nil {
		httpx.Fail(c, err)
		return
	}
	_ = audit.Log(c, h.Pool, t.StoreID, t.UserID, "ledger_scan.create", map[string]any{"scan_id": id, "provider": h.Extractor.Name()})

	go h.process(t, id, path, mime)

	scan, err := h.load(c, t.StoreID, id)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	c.JSON(http.StatusAccepted, scan)
}

func (h *Handler) process(t tenant.Tenant, id, path, mime string) {
	ctx, cancel := context.WithTimeout(context.Background(), h.Timeout+60*time.Second)
	defer cancel()
	start := time.Now()
	fail := func(msg string) {
		_, err := h.Pool.Exec(ctx, `UPDATE ledger_scans SET status='failed', error_message=$2, finished_at=now(), duration_ms=$3 WHERE id=$1`,
			id, msg, time.Since(start).Milliseconds())
		if err != nil {
			slog.Error("gagal menandai scan gagal", "scan_id", id, "err", err)
		}
	}
	defer func() {
		if r := recover(); r != nil {
			slog.Error("panic saat memproses scan", "scan_id", id, "panic", r)
			fail("Terjadi kesalahan saat membaca foto. Gunakan input manual.")
		}
	}()
	res, err := menu.LoadResolver(ctx, h.Pool, t.StoreID)
	if err != nil {
		fail("Terjadi kesalahan server.")
		return
	}
	names, err := h.menuNames(ctx, t.StoreID)
	if err != nil {
		fail("Terjadi kesalahan server.")
		return
	}
	today := t.Today()
	rows, err := h.Extractor.Extract(ctx, path, mime, vision.Hint{Today: today.Format("2006-01-02"), MenuNames: names})
	if err != nil {
		var ue *vision.UserError
		if errors.As(err, &ue) {
			fail(ue.Msg)
		} else {
			slog.Error("ekstraksi gagal", "scan_id", id, "err", err)
			fail("Foto tidak dapat dibaca. Coba foto ulang dengan cahaya cukup, atau gunakan input manual.")
		}
		return
	}
	existing, err := history.ExistingKeys(ctx, h.Pool, t.StoreID, today.AddDate(-3, 0, 0), today)
	if err != nil {
		fail("Terjadi kesalahan server.")
		return
	}
	draft := Normalize(rows, res, today, existing)
	h.suggestNewMenus(ctx, t, draft, today)
	b, _ := json.Marshal(stored{Rows: draft})
	if _, err := h.Pool.Exec(ctx, `UPDATE ledger_scans SET status='needs_review', result=$2, finished_at=now(), duration_ms=$3
		WHERE id=$1 AND status='processing'`, id, b, time.Since(start).Milliseconds()); err != nil {
		slog.Error("gagal menyimpan hasil scan", "scan_id", id, "err", err)
	}
}

// suggestNewMenus: menu yang tidak dikenal diusulkan sebagai menu baru + kategori (AI, cadangan aturan).
func (h *Handler) suggestNewMenus(ctx context.Context, t tenant.Tenant, draft []DraftRow, today time.Time) {
	names := map[string]string{}
	var order []string
	for _, d := range draft {
		if d.MenuID != nil || d.MenuText == nil {
			continue
		}
		if n := menu.CleanName(*d.MenuText); n != "" {
			if _, ok := names[menu.Key(n)]; !ok {
				names[menu.Key(n)] = n
				order = append(order, n)
			}
		}
	}
	if len(order) == 0 {
		return
	}
	existing, err := menu.CategoryNames(ctx, h.Pool, t.StoreID)
	if err != nil {
		slog.Error("gagal memuat kategori", "err", err)
		return
	}
	cats, _ := h.AI.Categorize(ctx, order, existing)
	for i := range draft {
		d := &draft[i]
		if d.MenuID != nil || d.MenuText == nil {
			continue
		}
		n, ok := names[menu.Key(menu.CleanName(*d.MenuText))]
		if !ok {
			continue
		}
		exists := false
		for _, e := range existing {
			if strings.EqualFold(e, cats[n]) {
				exists = true
			}
		}
		d.NewMenu = &menu.NewMenu{Name: n, Category: cats[n], CategoryExists: exists}
		for j, is := range d.Issues {
			if is == "menu_tidak_dikenal" {
				d.Issues[j] = "menu_baru"
			}
		}
		if d.BusinessDate != nil {
			in := history.Input{MenuID: "new", BusinessDate: *d.BusinessDate, Produced: d.Produced, Sold: d.Sold, Wasted: d.Wasted, Stockout: d.Stockout}
			for _, msg := range history.Validate(&in, today) {
				d.Issues = append(d.Issues, msg)
			}
		}
	}
}

func (h *Handler) menuNames(ctx context.Context, storeID string) ([]string, error) {
	rows, err := h.Pool.Query(ctx, `SELECT name FROM menus WHERE store_id=$1 AND active
		UNION SELECT a.alias || ' (= ' || m.name || ')' FROM menu_aliases a JOIN menus m ON m.id=a.menu_id WHERE a.store_id=$1`, storeID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []string
	for rows.Next() {
		var n string
		if err := rows.Scan(&n); err != nil {
			return nil, err
		}
		out = append(out, n)
	}
	sort.Strings(out)
	return out, rows.Err()
}

// Normalize memvalidasi ulang keluaran AI (tidak dipercaya) dan menandai baris yang perlu ditinjau.
func Normalize(rows []vision.Row, res *menu.Resolver, today time.Time, existing map[string]bool) []DraftRow {
	out := make([]DraftRow, 0, len(rows))
	addIssue := func(d *DraftRow, s string) {
		for _, x := range d.Issues {
			if x == s {
				return
			}
		}
		d.Issues = append(d.Issues, s)
	}
	for i, r := range rows {
		d := DraftRow{Index: i, RawText: r.RawText, MenuText: r.MenuName, Sold: r.Sold, Produced: r.Produced, Wasted: r.Wasted,
			Stockout: r.Stockout, NeedsReview: r.NeedsReview, Issues: append([]string{}, r.Issues...)}
		if r.BusinessDate != nil {
			if ds, ok := importcsv.ParseDateFlexible(*r.BusinessDate); ok {
				d.BusinessDate = &ds
			} else {
				addIssue(&d, "tanggal_tidak_valid")
			}
		} else {
			addIssue(&d, "tanggal_kosong")
		}
		if r.MenuName != nil && strings.TrimSpace(*r.MenuName) != "" {
			if ref, ok := res.Resolve(*r.MenuName); ok {
				id, name := ref.ID, ref.Name
				d.MenuID, d.MenuName = &id, &name
				if ref.ViaAlias {
					addIssue(&d, "menu_dari_alias")
				}
			} else {
				addIssue(&d, "menu_tidak_dikenal")
			}
		} else {
			addIssue(&d, "menu_kosong")
		}
		for _, p := range []**int{&d.Sold, &d.Produced, &d.Wasted} {
			if *p != nil && (**p < 0 || **p > history.MaxPortions) {
				*p = nil
				addIssue(&d, "angka_di_luar_batas")
			}
		}
		if d.Sold == nil {
			addIssue(&d, "terjual_kosong")
		}
		if d.MenuID != nil && d.BusinessDate != nil {
			in := history.Input{MenuID: *d.MenuID, BusinessDate: *d.BusinessDate, Produced: d.Produced, Sold: d.Sold, Wasted: d.Wasted, Stockout: d.Stockout}
			for _, msg := range history.Validate(&in, today) {
				addIssue(&d, msg)
			}
			if existing[*d.MenuID+"|"+*d.BusinessDate] {
				d.Duplicate = true
				addIssue(&d, "sudah_ada_rekap")
			}
		}
		// Hanya penanda informatif yang tidak memaksa tinjauan.
		for _, is := range d.Issues {
			if is != "sisa_bukan_buang" {
				d.NeedsReview = true
			}
		}
		out = append(out, d)
	}
	return out
}

func (h *Handler) load(ctx context.Context, storeID, id string) (Scan, error) {
	var s Scan
	var result []byte
	var path *string
	err := h.Pool.QueryRow(ctx, `SELECT id, status, provider, error_message, result, duration_ms, image_path, created_at, finished_at, confirmed_at, expires_at
		FROM ledger_scans WHERE id=$1 AND store_id=$2`, id, storeID).
		Scan(&s.ID, &s.Status, &s.Provider, &s.ErrorMessage, &result, &s.DurationMs, &path, &s.CreatedAt, &s.FinishedAt, &s.ConfirmedAt, &s.ExpiresAt)
	if errors.Is(err, pgx.ErrNoRows) || menu.IsInvalidUUID(err) {
		return s, httpx.NotFound("Hasil scan tidak ditemukan.")
	}
	if err != nil {
		return s, err
	}
	s.HasImage = path != nil && *path != ""
	s.Rows = []DraftRow{}
	if len(result) > 0 {
		var st stored
		if err := json.Unmarshal(result, &st); err == nil && st.Rows != nil {
			s.Rows = st.Rows
		}
	}
	return s, nil
}

func (h *Handler) Get(c *gin.Context) {
	t := tenant.From(c)
	s, err := h.load(c, t.StoreID, c.Param("id"))
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	c.JSON(http.StatusOK, s)
}

func (h *Handler) List(c *gin.Context) {
	t := tenant.From(c)
	rows, err := h.Pool.Query(c, `SELECT id FROM ledger_scans WHERE store_id=$1 ORDER BY created_at DESC LIMIT 20`, t.StoreID)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	var ids []string
	for rows.Next() {
		var id string
		if err := rows.Scan(&id); err != nil {
			rows.Close()
			httpx.Fail(c, err)
			return
		}
		ids = append(ids, id)
	}
	rows.Close()
	out := []Scan{}
	for _, id := range ids {
		s, err := h.load(c, t.StoreID, id)
		if err != nil {
			httpx.Fail(c, err)
			return
		}
		out = append(out, s)
	}
	c.JSON(http.StatusOK, gin.H{"scans": out})
}

// Image menyajikan foto hanya untuk pemilik toko (tidak dipublikasikan).
func (h *Handler) Image(c *gin.Context) {
	t := tenant.From(c)
	var path, mime *string
	err := h.Pool.QueryRow(c, `SELECT image_path, image_mime FROM ledger_scans WHERE id=$1 AND store_id=$2`, c.Param("id"), t.StoreID).Scan(&path, &mime)
	if errors.Is(err, pgx.ErrNoRows) || menu.IsInvalidUUID(err) || err == nil && (path == nil || *path == "") {
		httpx.Fail(c, httpx.NotFound("Foto tidak tersedia (mungkin sudah dihapus sesuai kebijakan retensi)."))
		return
	}
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	c.Header("Cache-Control", "private, no-store")
	c.Header("Content-Type", *mime)
	c.File(*path)
}

type confirmRow struct {
	Index        *int    `json:"index"` // baris draft asal (nil = baris tambahan manual)
	MenuID       string  `json:"menu_id"`
	BusinessDate string  `json:"business_date"`
	Produced     *int    `json:"produced"`
	Sold         *int    `json:"sold"`
	Wasted       *int    `json:"wasted"`
	Stockout     *bool   `json:"stockout"`
	Note         *string `json:"note"`
	// Menu baru (bila menu_id kosong): dibuat saat konfirmasi beserta kategorinya.
	NewMenuName string `json:"new_menu_name"`
	Category    string `json:"category"`
}

type confirmReq struct {
	Rows            []confirmRow `json:"rows"`
	DuplicateAction string       `json:"duplicate_action"`
}

// Confirm menyimpan baris yang dipilih & dikoreksi penjual sebagai rekap (source=vision_confirmed).
func (h *Handler) Confirm(c *gin.Context) {
	t := tenant.From(c)
	var req confirmReq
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
	if len(req.Rows) == 0 || len(req.Rows) > 200 {
		httpx.Fail(c, httpx.Validation("Pilih minimal satu baris untuk disimpan.", nil))
		return
	}
	scan, err := h.load(c, t.StoreID, c.Param("id"))
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	if scan.Status != "needs_review" {
		httpx.Fail(c, httpx.Conflict("SCAN_NOT_REVIEWABLE", "Scan ini tidak dalam status menunggu tinjauan."))
		return
	}
	res, err := menu.LoadResolver(c, h.Pool, t.StoreID)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	today := t.Today()
	fields := map[string]string{}
	inputs := make([]history.Input, len(req.Rows))
	seen := map[string]int{}
	newMenus := []menu.NewMenu{}
	newOf := map[int]string{} // indeks baris -> Key menu baru
	for i, r := range req.Rows {
		in := history.Input{MenuID: r.MenuID, BusinessDate: r.BusinessDate, Produced: r.Produced, Sold: r.Sold, Wasted: r.Wasted,
			Stockout: r.Stockout, Note: r.Note}
		if r.MenuID == "" && r.NewMenuName != "" {
			if n := menu.CleanName(r.NewMenuName); n != "" {
				newMenus = append(newMenus, menu.NewMenu{Name: n, Category: r.Category})
				newOf[i] = menu.Key(n)
				in.MenuID = "new:" + menu.Key(n) // sementara, untuk validasi
			} else {
				fields[fmt.Sprintf("rows[%d].new_menu_name", i)] = "Nama menu baru tidak valid (maks. 80 karakter)."
			}
		}
		for k, v := range history.Validate(&in, today) {
			fields[fmt.Sprintf("rows[%d].%s", i, k)] = v
		}
		if _, isNew := newOf[i]; r.MenuID != "" && !isNew {
			if _, ok := res.ByID(r.MenuID); !ok {
				fields[fmt.Sprintf("rows[%d].menu_id", i)] = "Menu tidak ditemukan di toko ini."
			}
		}
		if in.Sold == nil {
			fields[fmt.Sprintf("rows[%d].sold", i)] = "Jumlah terjual wajib diisi."
		}
		key := in.MenuID + "|" + in.BusinessDate
		if j, dup := seen[key]; dup {
			fields[fmt.Sprintf("rows[%d].business_date", i)] = fmt.Sprintf("Sama dengan baris %d (menu & tanggal).", j+1)
		}
		seen[key] = i
		inputs[i] = in
	}
	if len(fields) > 0 {
		httpx.Fail(c, httpx.Validation("Sebagian baris belum valid.", fields))
		return
	}

	// Log koreksi: bandingkan draft AI dengan nilai final untuk evaluasi kualitas scan.
	type correction struct {
		Index   *int     `json:"index"`
		Changed []string `json:"changed"`
	}
	var corrections []correction
	draftByIdx := map[int]DraftRow{}
	for _, d := range scan.Rows {
		draftByIdx[d.Index] = d
	}
	confirmedIdx := map[int]bool{}
	for i, r := range req.Rows {
		cr := correction{Index: r.Index, Changed: []string{}}
		if r.Index == nil {
			cr.Changed = append(cr.Changed, "added_manually")
		} else if d, ok := draftByIdx[*r.Index]; ok {
			confirmedIdx[*r.Index] = true
			in := inputs[i]
			if d.MenuID == nil || *d.MenuID != in.MenuID {
				cr.Changed = append(cr.Changed, "menu")
			}
			if d.BusinessDate == nil || *d.BusinessDate != in.BusinessDate {
				cr.Changed = append(cr.Changed, "business_date")
			}
			if !eqInt(d.Sold, in.Sold) {
				cr.Changed = append(cr.Changed, "sold")
			}
			if !eqInt(d.Produced, in.Produced) {
				cr.Changed = append(cr.Changed, "produced")
			}
			if !eqInt(d.Wasted, in.Wasted) {
				cr.Changed = append(cr.Changed, "wasted")
			}
			if !eqBool(d.Stockout, in.Stockout) {
				cr.Changed = append(cr.Changed, "stockout")
			}
		}
		corrections = append(corrections, cr)
	}
	var excluded []int
	for _, d := range scan.Rows {
		if !confirmedIdx[d.Index] {
			excluded = append(excluded, d.Index)
		}
	}

	var created, replaced, skipped, menusCreated int
	err = pgx.BeginFunc(c, h.Pool, func(tx pgx.Tx) error {
		var status string
		if err := tx.QueryRow(c, `SELECT status FROM ledger_scans WHERE id=$1 AND store_id=$2 FOR UPDATE`, scan.ID, t.StoreID).Scan(&status); err != nil {
			return err
		}
		if status != "needs_review" {
			return httpx.Conflict("SCAN_NOT_REVIEWABLE", "Scan ini sudah diproses.")
		}
		if len(newMenus) > 0 {
			made, err := menu.EnsureMenus(c, tx, t.StoreID, newMenus)
			if err != nil {
				return err
			}
			menusCreated = made.MenusCreated
			for i, k := range newOf {
				inputs[i].MenuID = made.IDs[k]
			}
		}
		for _, in := range inputs {
			var exists bool
			if err := tx.QueryRow(c, `SELECT EXISTS(SELECT 1 FROM daily_records WHERE store_id=$1 AND menu_id=$2 AND business_date=$3)`,
				t.StoreID, in.MenuID, in.BusinessDate).Scan(&exists); err != nil {
				return err
			}
			if exists && req.DuplicateAction == "skip" {
				skipped++
				continue
			}
			if _, err := history.Save(c, tx, t.StoreID, t.UserID, "vision_confirmed", in); err != nil {
				return err
			}
			if exists {
				replaced++
			} else {
				created++
			}
		}
		corr, _ := json.Marshal(map[string]any{"rows": corrections, "excluded_draft_rows": excluded,
			"draft_rows": len(scan.Rows), "confirmed_rows": len(inputs)})
		if _, err := tx.Exec(c, `UPDATE ledger_scans SET status='confirmed', corrections=$2, confirmed_at=now() WHERE id=$1`, scan.ID, corr); err != nil {
			return err
		}
		return audit.Log(c, tx, t.StoreID, t.UserID, "ledger_scan.confirm", map[string]any{
			"scan_id": scan.ID, "created": created, "replaced": replaced, "skipped": skipped, "menus_created": menusCreated,
		})
	})
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"scan_id": scan.ID, "created": created, "replaced": replaced, "skipped": skipped, "menus_created": menusCreated})
}

// Discard membuang draft scan dan menghapus fotonya.
func (h *Handler) Discard(c *gin.Context) {
	t := tenant.From(c)
	var path *string
	err := h.Pool.QueryRow(c, `WITH old AS (SELECT id, image_path FROM ledger_scans WHERE id=$1 AND store_id=$2 FOR UPDATE)
		UPDATE ledger_scans s SET status=CASE WHEN s.status='confirmed' THEN s.status ELSE 'discarded' END, image_path=NULL
		FROM old WHERE s.id=old.id RETURNING old.image_path`, c.Param("id"), t.StoreID).Scan(&path)
	if errors.Is(err, pgx.ErrNoRows) || menu.IsInvalidUUID(err) {
		httpx.Fail(c, httpx.NotFound("Hasil scan tidak ditemukan."))
		return
	}
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	if path != nil && *path != "" {
		_ = os.Remove(*path)
	}
	c.Status(http.StatusNoContent)
}

// Maintenance: tandai scan macet (server restart) sebagai gagal, dan hapus foto melewati retensi.
func (h *Handler) Maintenance(ctx context.Context) {
	_, _ = h.Pool.Exec(ctx, `UPDATE ledger_scans SET status='failed', error_message='Proses terhenti. Silakan scan ulang.', finished_at=now()
		WHERE status='processing' AND created_at < now() - $1::interval`, fmt.Sprintf("%d seconds", int(h.Timeout.Seconds())+300))
	rows, err := h.Pool.Query(ctx, `WITH old AS (SELECT id, image_path FROM ledger_scans
			WHERE expires_at < now() AND image_path IS NOT NULL FOR UPDATE)
		UPDATE ledger_scans s SET image_path=NULL FROM old WHERE s.id=old.id RETURNING old.image_path`)
	if err != nil {
		slog.Error("maintenance scan gagal", "err", err)
		return
	}
	defer rows.Close()
	for rows.Next() {
		var p *string
		if rows.Scan(&p) == nil && p != nil {
			_ = os.Remove(*p)
		}
	}
}

func eqInt(a, b *int) bool { return (a == nil && b == nil) || (a != nil && b != nil && *a == *b) }

func eqBool(a, b *bool) bool { return (a == nil && b == nil) || (a != nil && b != nil && *a == *b) }
