package app

// Integration test end-to-end terhadap PostgreSQL sungguhan (TEST_DATABASE_URL).
// PERINGATAN: skema public pada database tes dihapus & dibuat ulang.

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"os"
	"regexp"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/sajitepat/api/internal/auth"
	"github.com/sajitepat/api/internal/config"
	"github.com/sajitepat/api/internal/db"
	"github.com/sajitepat/api/internal/ledger/vision"
	"github.com/sajitepat/api/internal/mailer"
	"github.com/sajitepat/api/internal/tenant"
	"github.com/sajitepat/api/migrations"
	"github.com/xuri/excelize/v2"
)

type client struct {
	t     *testing.T
	h     http.Handler
	token string
}

func (c *client) do(method, path string, body any) (int, map[string]any) {
	c.t.Helper()
	var rdr *bytes.Reader
	if body != nil {
		b, _ := json.Marshal(body)
		rdr = bytes.NewReader(b)
	} else {
		rdr = bytes.NewReader(nil)
	}
	req := httptest.NewRequest(method, path, rdr)
	req.Header.Set("Content-Type", "application/json")
	return c.send(req)
}

func (c *client) send(req *http.Request) (int, map[string]any) {
	if c.token != "" {
		req.Header.Set("Authorization", "Bearer "+c.token)
	}
	w := httptest.NewRecorder()
	c.h.ServeHTTP(w, req)
	out := map[string]any{}
	_ = json.Unmarshal(w.Body.Bytes(), &out)
	return w.Code, out
}

func (c *client) upload(path, field, filename string, content []byte, extra map[string]string) (int, map[string]any) {
	var buf bytes.Buffer
	mw := multipart.NewWriter(&buf)
	fw, _ := mw.CreateFormFile(field, filename)
	_, _ = fw.Write(content)
	for k, v := range extra {
		_ = mw.WriteField(k, v)
	}
	mw.Close()
	req := httptest.NewRequest(http.MethodPost, path, &buf)
	req.Header.Set("Content-Type", mw.FormDataContentType())
	return c.send(req)
}

func expect(t *testing.T, got, want int, body map[string]any, step string) {
	t.Helper()
	if got != want {
		t.Fatalf("%s: status %d, harap %d. body=%v", step, got, want, body)
	}
}

// captureMailer menyimpan kode OTP terakhir per email (pengganti SMTP saat tes).
type captureMailer struct {
	mu    sync.Mutex
	codes map[string]string
}

var otpRe = regexp.MustCompile(`\b(\d{6})\b`)

func (m *captureMailer) Send(_ context.Context, msg mailer.Message) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.codes[msg.To] = otpRe.FindStringSubmatch(msg.Text)[1]
	return nil
}

func (m *captureMailer) code(email string) string {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.codes[email]
}

var testMail = &captureMailer{codes: map[string]string{}}

func setup(t *testing.T) http.Handler { return setupApp(t).Router }

func setupApp(t *testing.T) *App {
	config.LoadDotEnv("../../.env")
	url := os.Getenv("TEST_DATABASE_URL")
	if url == "" {
		t.Skip("TEST_DATABASE_URL belum diset")
	}
	ctx := context.Background()
	pool, err := db.Connect(ctx, url)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(pool.Close)
	if _, err := pool.Exec(ctx, `DROP SCHEMA public CASCADE; CREATE SCHEMA public;`); err != nil {
		t.Fatal(err)
	}
	if err := db.Migrate(ctx, pool, migrations.FS); err != nil {
		t.Fatal(err)
	}
	cfg := config.Config{AppEnv: "test", JWTSecret: strings.Repeat("x", 40), TokenTTL: time.Hour,
		CORSAllowedOrigins: []string{"*"}, UploadDir: t.TempDir(), MaxUploadBytes: 5 << 20,
		VisionDailyLimit: 5, VisionImageRetention: time.Hour, VisionTimeout: 10 * time.Second}
	a := New(cfg, pool, &vision.Mock{})
	a.Auth.Mailer = testMail
	return a
}

func register(t *testing.T, h http.Handler, email string) *client {
	c := &client{t: t, h: h}
	code, body := c.do("POST", "/api/v1/auth/register/otp", map[string]any{"email": email})
	expect(t, code, 200, body, "minta OTP "+email)
	code, body = c.do("POST", "/api/v1/auth/register", map[string]any{
		"name": "Penjual " + email, "email": email, "password": "rahasia123", "store_name": "Toko " + email,
		"otp": testMail.code(email)})
	expect(t, code, 201, body, "register "+email)
	c.token = body["token"].(string)
	return c
}

func TestEndToEnd(t *testing.T) {
	h := setup(t)
	tz := tenant.Tenant{StoreTZ: "Asia/Jakarta"}
	today := tz.Today()
	ds := func(back int) string { return today.AddDate(0, 0, -back).Format("2006-01-02") }

	a := register(t, h, "a@contoh.id")
	b := register(t, h, "b@contoh.id")

	// Auth
	anon := &client{t: t, h: h}
	code, body := anon.do("POST", "/api/v1/auth/register/otp", map[string]any{"email": "A@contoh.id"})
	expect(t, code, 422, body, "email duplikat (case-insensitive)")
	code, body = anon.do("POST", "/api/v1/auth/login", map[string]any{"email": "a@contoh.id", "password": "salah-sekali"})
	expect(t, code, 401, body, "login salah")
	code, body = anon.do("GET", "/api/v1/menus", nil)
	expect(t, code, 401, body, "tanpa token")

	// Menu + isolasi tenant
	code, body = a.do("POST", "/api/v1/menus", map[string]any{"name": "Nasi Goreng", "price_idr": 15000, "cost_per_portion_idr": 7000})
	expect(t, code, 201, body, "buat menu")
	menuID := body["id"].(string)
	code, body = a.do("POST", "/api/v1/menus", map[string]any{"name": "  nasi   goreng "})
	expect(t, code, 422, body, "nama menu duplikat")
	code, body = a.do("POST", "/api/v1/menus/"+menuID+"/aliases", map[string]any{"alias": "NG"})
	expect(t, code, 201, body, "alias")

	code, body = b.do("GET", "/api/v1/menus", nil)
	expect(t, code, 200, body, "B list menu")
	if n := len(body["menus"].([]any)); n != 0 {
		t.Fatalf("B melihat %d menu milik A", n)
	}
	code, body = b.do("PATCH", "/api/v1/menus/"+menuID, map[string]any{"name": "Dibajak"})
	expect(t, code, 404, body, "B ubah menu A")
	code, body = b.do("DELETE", "/api/v1/menus/"+menuID, nil)
	expect(t, code, 404, body, "B hapus menu A")
	code, body = b.do("PUT", "/api/v1/daily-records", map[string]any{"records": []any{
		map[string]any{"menu_id": menuID, "business_date": ds(1), "sold": 1}}})
	expect(t, code, 422, body, "B tulis rekap ke menu A")

	// Rekap manual: semua-atau-tidak-sama-sekali
	code, body = a.do("PUT", "/api/v1/daily-records", map[string]any{"records": []any{
		map[string]any{"menu_id": menuID, "business_date": ds(1), "sold": 10, "produced": 20},
		map[string]any{"menu_id": menuID, "business_date": ds(2), "sold": 30, "produced": 20},
	}})
	expect(t, code, 422, body, "sold > produced")
	var recs []any
	for i := 1; i <= 9; i++ {
		recs = append(recs, map[string]any{"menu_id": menuID, "business_date": ds(i), "sold": 40, "produced": 45, "wasted": 2, "stockout": false})
	}
	code, body = a.do("PUT", "/api/v1/daily-records", map[string]any{"records": recs})
	expect(t, code, 200, body, "rekap 9 hari")
	if body["created"].(float64) != 9 {
		t.Fatalf("created = %v", body["created"])
	}
	code, body = b.do("GET", "/api/v1/daily-records?from="+ds(30)+"&to="+ds(0), nil)
	expect(t, code, 200, body, "B list rekap")
	if n := len(body["records"].([]any)); n != 0 {
		t.Fatalf("B melihat %d rekap milik A", n)
	}

	// CSV: preview tidak menulis; duplikat; menu tak dikenal; commit idempoten
	csv := fmt.Sprintf("tanggal;menu;terjual;diproduksi\n%s;NG;41;\n%s;Nasi Goreng;33;35\n%s;Bakso;10;\n%s;Nasi Goreng;50;40\n",
		ds(1), ds(12), ds(12), ds(13))
	code, body = a.upload("/api/v1/imports/csv/preview", "file", "riwayat.csv", []byte(csv), map[string]string{"auto_menus": "false"})
	expect(t, code, 200, body, "csv preview")
	sum := body["summary"].(map[string]any)
	if sum["valid"].(float64) != 2 || sum["invalid"].(float64) != 2 || sum["duplicates"].(float64) != 1 {
		t.Fatalf("summary preview salah: %v", sum)
	}
	if um := body["unknown_menus"].([]any); len(um) != 1 || um[0] != "Bakso" {
		t.Fatalf("unknown menus: %v", um)
	}
	importID := body["import_id"].(string)
	code, body = b.do("POST", "/api/v1/imports/"+importID+"/commit", map[string]any{"duplicate_action": "replace"})
	expect(t, code, 404, body, "B commit impor A")
	code, body = a.do("POST", "/api/v1/imports/"+importID+"/commit", map[string]any{"duplicate_action": "skip"})
	expect(t, code, 200, body, "commit")
	s2 := body["summary"].(map[string]any)
	if s2["created"].(float64) != 1 || s2["skipped"].(float64) != 1 {
		t.Fatalf("commit summary: %v", s2)
	}
	code, body = a.do("POST", "/api/v1/imports/"+importID+"/commit", map[string]any{"duplicate_action": "replace"})
	expect(t, code, 200, body, "commit ulang (idempoten)")
	if body["already_committed"] != true {
		t.Fatal("commit kedua harus idempoten")
	}

	// Rekomendasi: 10 hari valid → statistik
	code, body = a.do("GET", "/api/v1/recommendations?date="+ds(0), nil)
	expect(t, code, 200, body, "rekomendasi")
	items := body["items"].([]any)
	it := items[0].(map[string]any)
	if it["method"] == "cold_start" || it["recommended"] == nil {
		t.Fatalf("harap statistik: %v", it)
	}
	recID := it["id"].(string)
	code, body = a.do("POST", "/api/v1/recommendations/"+recID+"/override", map[string]any{"quantity": 99})
	expect(t, code, 422, body, "override tanpa alasan")
	code, body = b.do("POST", "/api/v1/recommendations/"+recID+"/override", map[string]any{"quantity": 1, "reason": "x"})
	expect(t, code, 404, body, "B override rekomendasi A")
	code, body = a.do("POST", "/api/v1/recommendations/"+recID+"/override", map[string]any{"quantity": 60, "reason": "Ada acara sekolah"})
	expect(t, code, 200, body, "override")
	if body["overridden"] != true || body["final_quantity"].(float64) != 60 {
		t.Fatalf("override tidak tersimpan: %v", body)
	}
	// Override tidak mengubah histori
	code, body = a.do("GET", "/api/v1/daily-records?from="+ds(1)+"&to="+ds(1), nil)
	expect(t, code, 200, body, "histori tetap")
	if r := body["records"].([]any)[0].(map[string]any); r["sold"].(float64) != 40 {
		t.Fatalf("histori berubah: %v", r)
	}

	// Laporan
	code, body = a.do("GET", "/api/v1/reports/summary?from="+ds(30)+"&to="+ds(0), nil)
	expect(t, code, 200, body, "laporan")
	tot := body["totals"].(map[string]any)
	if tot["records"].(float64) != 10 || tot["wasted"].(float64) != 18 || tot["unsold"].(float64) != 47 {
		t.Fatalf("totals: %v", tot)
	}

	// Smart Ledger Scan (mock provider): wajib consent, draft, konfirmasi eksplisit
	png := []byte("\x89PNG\r\n\x1a\n" + strings.Repeat("\x00", 64))
	code, body = a.upload("/api/v1/ledger-scans", "image", "buku.png", png, nil)
	expect(t, code, 422, body, "scan tanpa consent")
	code, body = a.upload("/api/v1/ledger-scans", "image", "buku.txt", []byte("halo"), map[string]string{"consent": "true"})
	expect(t, code, 400, body, "bukan gambar")
	code, body = a.upload("/api/v1/ledger-scans", "image", "buku.png", png, map[string]string{"consent": "true"})
	expect(t, code, 202, body, "scan")
	scanID := body["id"].(string)
	var scan map[string]any
	for i := 0; i < 50; i++ {
		_, scan = a.do("GET", "/api/v1/ledger-scans/"+scanID, nil)
		if scan["status"] != "processing" {
			break
		}
		time.Sleep(50 * time.Millisecond)
	}
	if scan["status"] != "needs_review" {
		t.Fatalf("status scan: %v", scan)
	}
	rows := scan["rows"].([]any)
	if len(rows) != 2 {
		t.Fatalf("rows scan: %v", rows)
	}
	alias := rows[1].(map[string]any)
	if alias["menu_id"] != menuID || alias["needs_review"] != true {
		t.Fatalf("alias NG harus cocok ke Nasi Goreng & perlu ditinjau: %v", alias)
	}
	code, body = b.do("GET", "/api/v1/ledger-scans/"+scanID, nil)
	expect(t, code, 404, body, "B lihat scan A")
	code, body = a.do("POST", "/api/v1/ledger-scans/"+scanID+"/confirm", map[string]any{
		"duplicate_action": "skip",
		"rows":             []any{map[string]any{"index": 0, "menu_id": menuID, "business_date": ds(20), "sold": 45}},
	})
	expect(t, code, 200, body, "confirm scan")
	if body["created"].(float64) != 1 {
		t.Fatalf("confirm: %v", body)
	}
	code, body = a.do("POST", "/api/v1/ledger-scans/"+scanID+"/confirm", map[string]any{
		"rows": []any{map[string]any{"menu_id": menuID, "business_date": ds(21), "sold": 1}}})
	expect(t, code, 409, body, "confirm dua kali")

	// Logout mencabut sesi
	code, body = a.do("POST", "/api/v1/auth/logout", nil)
	expect(t, code, 204, body, "logout")
	code, body = a.do("GET", "/api/v1/me", nil)
	expect(t, code, 401, body, "token setelah logout")
}

func TestSmartDuplicateSameVsChanged(t *testing.T) {
	h := setup(t)
	tz := tenant.Tenant{StoreTZ: "Asia/Jakarta"}
	today := tz.Today()
	d1 := today.AddDate(0, 0, -1).Format("2006-01-02")
	d2 := today.AddDate(0, 0, -2).Format("2006-01-02")

	a := register(t, h, "dup-smart@contoh.id")
	code, body := a.do("POST", "/api/v1/menus", map[string]any{"name": "Nasi Goreng"})
	expect(t, code, 201, body, "buat menu")
	menuID := body["id"].(string)

	// Rekap awal: d1 terjual 40 (produksi 45).
	code, body = a.do("PUT", "/api/v1/daily-records", map[string]any{
		"records": []any{map[string]any{"menu_id": menuID, "business_date": d1, "sold": 40, "produced": 45}},
	})
	expect(t, code, 200, body, "simpan awal")

	// CSV: d1 angka SAMA (40/45), d2 tanggal BARU, dan menu baru Soto Ayam di d1.
	csv := fmt.Sprintf("tanggal,menu,terjual,diproduksi\n%s,Nasi Goreng,40,45\n%s,Nasi Goreng,30,35\n%s,Soto Ayam,20,25\n", d1, d2, d1)
	code, body = a.upload("/api/v1/imports/csv/preview", "file", "sama.csv", []byte(csv), nil)
	expect(t, code, 200, body, "preview sama")
	sum := body["summary"].(map[string]any)
	if sum["duplicates"].(float64) != 1 || sum["duplicates_same"].(float64) != 1 || sum["duplicates_changed"] != nil {
		t.Fatalf("harus 1 duplicate same: %v", sum)
	}
	code, body = a.do("POST", "/api/v1/imports/"+body["import_id"].(string)+"/commit", map[string]any{"duplicate_action": "replace"})
	expect(t, code, 200, body, "commit sama dengan replace")
	s2 := body["summary"].(map[string]any)
	if s2["created"].(float64) != 2 || s2["skipped"].(float64) != 1 || s2["replaced"] != nil {
		t.Fatalf("data sama tidak boleh di-replace (harus skipped=1, created=2): %v", s2)
	}

	// CSV kedua: d1 angkanya BERUBAH menjadi 52/55 → preview menandai changed dan commit replace menimpa data lama.
	csv2 := fmt.Sprintf("tanggal,menu,terjual,diproduksi\n%s,Nasi Goreng,52,55\n", d1)
	code, body = a.upload("/api/v1/imports/csv/preview", "file", "ubah.csv", []byte(csv2), nil)
	expect(t, code, 200, body, "preview ubah")
	sum2 := body["summary"].(map[string]any)
	if sum2["duplicates_changed"].(float64) != 1 {
		t.Fatalf("harus 1 duplicate changed: %v", sum2)
	}
	code, body = a.do("POST", "/api/v1/imports/"+body["import_id"].(string)+"/commit", map[string]any{"duplicate_action": "replace"})
	expect(t, code, 200, body, "commit ubah")
	s3 := body["summary"].(map[string]any)
	if s3["replaced"].(float64) != 1 {
		t.Fatalf("harus replaced=1: %v", s3)
	}
	code, body = a.do("GET", "/api/v1/daily-records?from="+d1+"&to="+d1, nil)
	expect(t, code, 200, body, "verifikasi angka terbaru")
	recs := body["records"].([]any)
	var soldD1 float64
	for _, r := range recs {
		m := r.(map[string]any)
		if m["menu_id"] == menuID {
			soldD1 = m["sold"].(float64)
		}
	}
	if soldD1 != 52 {
		t.Fatalf("angka d1 harus tertimpa jadi 52, dapat %v", soldD1)
	}
}

func TestMenuCategories(t *testing.T) {
	h := setup(t)
	a := register(t, h, "kat-a@contoh.id")
	b := register(t, h, "kat-b@contoh.id")

	// Toko baru otomatis mendapat kategori bawaan Makanan & Minuman.
	code, body := a.do("GET", "/api/v1/menu-categories", nil)
	expect(t, code, 200, body, "daftar kategori awal")
	initCats := body["categories"].([]any)
	if len(initCats) != 2 || initCats[0].(map[string]any)["name"] != "Makanan" || initCats[1].(map[string]any)["name"] != "Minuman" {
		t.Fatalf("kategori awal salah: %v", initCats)
	}
	foodID := initCats[0].(map[string]any)["id"].(string)
	drinkID := initCats[1].(map[string]any)["id"].(string)

	// Penjual tetap bisa menambah kategori kustom, misalnya Makanan berat.
	code, body = a.do("POST", "/api/v1/menu-categories", map[string]any{"name": " Makanan berat "})
	expect(t, code, 201, body, "buat kategori kustom")
	heavyID := body["id"].(string)
	code, body = a.do("POST", "/api/v1/menu-categories", map[string]any{"name": "makanan"})
	expect(t, code, 422, body, "kategori duplikat")
	code, body = a.do("POST", "/api/v1/menu-categories", map[string]any{"name": "   "})
	expect(t, code, 422, body, "nama kosong")

	// Kategori bawaan bisa diubah namanya lalu dikembalikan / diurutkan ulang.
	code, body = a.do("PATCH", "/api/v1/menu-categories/"+heavyID, map[string]any{"name": "Pembuka"})
	expect(t, code, 200, body, "ubah nama kategori")
	if body["name"] != "Pembuka" {
		t.Fatalf("nama baru: %v", body["name"])
	}
	code, body = a.do("PUT", "/api/v1/menu-categories/order", map[string]any{"ids": []string{foodID, drinkID, heavyID}})
	expect(t, code, 200, body, "reorder")
	cats := body["categories"].([]any)
	if cats[0].(map[string]any)["name"] != "Makanan" {
		t.Fatalf("urutan kategori salah: %v", cats)
	}

	// Kategori toko lain tidak boleh dipakai / diubah.
	code, body = b.do("POST", "/api/v1/menus", map[string]any{"name": "Es Teh", "category_id": drinkID})
	expect(t, code, 422, body, "kategori toko lain")
	code, body = b.do("PATCH", "/api/v1/menu-categories/"+drinkID, map[string]any{"name": "x"})
	expect(t, code, 404, body, "ubah kategori toko lain")
	code, body = b.do("PUT", "/api/v1/menu-categories/order", map[string]any{"ids": []string{drinkID}})
	expect(t, code, 404, body, "reorder kategori toko lain")

	code, body = a.do("POST", "/api/v1/menus", map[string]any{"name": "Es Teh", "category_id": drinkID})
	expect(t, code, 201, body, "menu minuman")
	if body["category_name"] != "Minuman" {
		t.Fatalf("category_name: %v", body["category_name"])
	}
	teaID := body["id"].(string)
	code, body = a.do("POST", "/api/v1/menus", map[string]any{"name": "Ayam Geprek", "category_id": foodID})
	expect(t, code, 201, body, "menu makanan")
	code, body = a.do("POST", "/api/v1/menus", map[string]any{"name": "Aneka Gorengan"})
	expect(t, code, 201, body, "menu tanpa kategori")

	code, body = a.do("GET", "/api/v1/menus", nil)
	expect(t, code, 200, body, "list menu")
	var names []string
	for _, m := range body["menus"].([]any) {
		names = append(names, m.(map[string]any)["name"].(string))
	}
	if strings.Join(names, ",") != "Ayam Geprek,Es Teh,Aneka Gorengan" {
		t.Fatalf("urutan menu per kategori salah: %v", names)
	}

	code, body = a.do("GET", "/api/v1/recommendations", nil)
	expect(t, code, 200, body, "rekomendasi")
	first := body["items"].([]any)[0].(map[string]any)
	if first["menu_name"] != "Ayam Geprek" || first["category_name"] != "Makanan" {
		t.Fatalf("rekomendasi tidak urut/berkategori: %v", first)
	}

	// Lepas kategori dari menu.
	code, body = a.do("PATCH", "/api/v1/menus/"+teaID, map[string]any{"clear_category": true})
	expect(t, code, 200, body, "lepas kategori")
	if body["category_id"] != nil {
		t.Fatalf("kategori harus kosong: %v", body["category_id"])
	}

	// Hapus kategori: menu tetap ada tanpa kategori.
	code, body = a.do("DELETE", "/api/v1/menu-categories/"+foodID, nil)
	expect(t, code, 204, body, "hapus kategori")
	code, body = a.do("GET", "/api/v1/menus", nil)
	expect(t, code, 200, body, "list setelah hapus kategori")
	for _, m := range body["menus"].([]any) {
		if mm := m.(map[string]any); mm["name"] == "Ayam Geprek" && mm["category_id"] != nil {
			t.Fatalf("menu masih berkategori: %v", mm)
		}
	}
}

func TestRegisterOTP(t *testing.T) {
	h := setup(t)
	anon := &client{t: t, h: h}
	email := "otp@contoh.id"
	reg := func(otp string) (int, map[string]any) {
		return anon.do("POST", "/api/v1/auth/register", map[string]any{
			"name": "Sari", "email": email, "password": "rahasia123", "store_name": "Kantin", "otp": otp})
	}

	code, body := reg("")
	expect(t, code, 422, body, "tanpa OTP")
	if body["fields"].(map[string]any)["otp"] == nil {
		t.Fatalf("harus ada error field otp: %v", body)
	}
	code, body = anon.do("POST", "/api/v1/auth/register/otp", map[string]any{"email": "bukan-email"})
	expect(t, code, 422, body, "email tidak valid")

	code, body = anon.do("POST", "/api/v1/auth/register/otp", map[string]any{"email": " OTP@contoh.id "})
	expect(t, code, 200, body, "minta OTP")
	code, body = anon.do("POST", "/api/v1/auth/register/otp", map[string]any{"email": email})
	expect(t, code, 429, body, "kirim ulang terlalu cepat")

	good := testMail.code(email)
	wrong := "000000"
	if good == wrong {
		wrong = "111111"
	}
	code, body = reg(wrong)
	expect(t, code, 422, body, "OTP salah")

	code, body = reg(good)
	expect(t, code, 201, body, "daftar dengan OTP benar")
	code, body = reg(good)
	expect(t, code, 422, body, "OTP tidak bisa dipakai ulang")
}

func TestRegisterOTPTooManyAttempts(t *testing.T) {
	h := setup(t)
	anon := &client{t: t, h: h}
	email := "coba@contoh.id"
	code, body := anon.do("POST", "/api/v1/auth/register/otp", map[string]any{"email": email})
	expect(t, code, 200, body, "minta OTP")
	good := testMail.code(email)
	wrong := "000000"
	if good == wrong {
		wrong = "111111"
	}
	for i := 0; i < 5; i++ {
		code, body = anon.do("POST", "/api/v1/auth/register", map[string]any{
			"name": "x", "email": email, "password": "rahasia123", "store_name": "x", "otp": wrong})
		expect(t, code, 422, body, fmt.Sprintf("salah ke-%d", i+1))
	}
	code, body = anon.do("POST", "/api/v1/auth/register", map[string]any{
		"name": "x", "email": email, "password": "rahasia123", "store_name": "x", "otp": good})
	expect(t, code, 422, body, "kode benar pun ditolak setelah 5x salah")
}

// CSV dengan kolom acak & judul tidak standar + menu belum terdaftar → kolom dikenali dari isi,
// menu & kategori dibuat otomatis saat Simpan (tanpa AI: memakai aturan kata kunci).
func TestImportAutoMenusAndColumns(t *testing.T) {
	h := setup(t)
	a := register(t, h, "auto@contoh.id")
	tz := tenant.Tenant{StoreTZ: "Asia/Jakarta"}
	today := tz.Today()
	ds := func(back int) string { return today.AddDate(0, 0, -back).Format("02/01/2006") }

	// Urutan kolom acak, judul kolom tidak dikenali alias: A=buang, B=menu, C=masak?, D=tgl, E=laku
	csv := "kolom_a,kolom_b,kolom_c,kolom_d,kolom_e\n" +
		"1,Es Teh Manis,80," + ds(2) + ",74\n" +
		"2,Ayam Geprek,40," + ds(1) + ",37\n" +
		"0,Ayam Geprek,40," + ds(2) + ",40\n" +
		"3,es teh manis,85," + ds(1) + ",79\n"
	code, body := a.upload("/api/v1/imports/csv/preview", "file", "acak.csv", []byte(csv), nil)
	expect(t, code, 200, body, "preview kolom acak")
	m := body["mapping"].(map[string]any)
	want := map[string]string{"business_date": "kolom_d", "menu_name": "kolom_b", "produced": "kolom_c", "sold": "kolom_e", "wasted": "kolom_a"}
	for k, v := range want {
		if m[k] != v {
			t.Fatalf("mapping %s = %v, harap %s (semua: %v)", k, m[k], v, m)
		}
	}
	if s := body["summary"].(map[string]any); s["valid"].(float64) != 4 || s["invalid"].(float64) != 0 {
		t.Fatalf("summary: %v / rows: %v", s, body["rows"])
	}
	nm := body["new_menus"].([]any)
	if len(nm) != 2 {
		t.Fatalf("new_menus: %v", nm)
	}
	cats := map[string]string{}
	for _, x := range nm {
		mm := x.(map[string]any)
		cats[mm["name"].(string)] = mm["category"].(string)
	}
	if cats["Es Teh Manis"] != "Minuman" || cats["Ayam Geprek"] != "Makanan" {
		t.Fatalf("kategori saran: %v", cats)
	}
	// Baris ditampilkan urut tanggal walau file acak.
	rows := body["rows"].([]any)
	first := rows[0].(map[string]any)["parsed"].(map[string]any)["business_date"].(string)
	last := rows[len(rows)-1].(map[string]any)["parsed"].(map[string]any)["business_date"].(string)
	if first > last {
		t.Fatalf("baris tidak urut: %s .. %s", first, last)
	}

	// Pratinjau tidak menulis apa pun.
	code, body2 := a.do("GET", "/api/v1/menus", nil)
	expect(t, code, 200, body2, "menu sebelum simpan")
	if n := len(body2["menus"].([]any)); n != 0 {
		t.Fatalf("pratinjau tidak boleh membuat menu, ada %d", n)
	}

	// Penjual mengganti kategori Ayam Geprek → "Lauk" (kategori baru).
	code, body = a.do("POST", "/api/v1/imports/"+body["import_id"].(string)+"/commit", map[string]any{
		"new_menus": []map[string]any{{"name": "Ayam Geprek", "category": "Lauk"}}})
	expect(t, code, 200, body, "commit auto menu")
	s := body["summary"].(map[string]any)
	if s["created"].(float64) != 4 || s["menus_created"].(float64) != 2 || s["categories_created"].(float64) != 1 {
		t.Fatalf("commit summary: %v", s)
	}
	code, body2 = a.do("GET", "/api/v1/menus", nil)
	expect(t, code, 200, body2, "menu setelah simpan")
	got := map[string]any{}
	for _, x := range body2["menus"].([]any) {
		mm := x.(map[string]any)
		got[mm["name"].(string)] = mm["category_name"]
	}
	if got["Es Teh Manis"] != "Minuman" || got["Ayam Geprek"] != "Lauk" {
		t.Fatalf("menu dibuat: %v", got)
	}
}

// Impor Excel (.xlsx): kolom tidak standar dikenali otomatis/AI, menu baru dikelompokkan ke Makanan/Minuman,
// template .xlsx dapat diunduh, dan commit menyimpan seluruh baris + menu baru ke riwayat.
func TestImportXLSXWithAutoMenusAndTemplate(t *testing.T) {
	h := setup(t)
	a := register(t, h, "xlsx@contoh.id")
	tz := tenant.Tenant{StoreTZ: "Asia/Jakarta"}
	d := tz.Today().AddDate(0, 0, -1)

	// Unduh template .xlsx harus menghasilkan workbook valid.
	req := httptest.NewRequest(http.MethodGet, "/api/v1/imports/csv/template?format=xlsx", nil)
	req.Header.Set("Authorization", "Bearer "+a.token)
	w := httptest.NewRecorder()
	h.ServeHTTP(w, req)
	if w.Code != 200 || !strings.Contains(w.Header().Get("Content-Type"), "spreadsheetml") {
		t.Fatalf("template xlsx gagal: status=%d ct=%s", w.Code, w.Header().Get("Content-Type"))
	}
	if _, err := excelize.OpenReader(bytes.NewReader(w.Body.Bytes())); err != nil {
		t.Fatalf("template xlsx tidak valid: %v", err)
	}

	// Buat file .xlsx dengan judul kolom bebas & campuran Makanan / Minuman.
	f := excelize.NewFile()
	sh := f.GetSheetName(0)
	dateStyle, _ := f.NewStyle(&excelize.Style{NumFmt: 14})
	rows := [][]any{
		{"Tgl", "Makanan/Minuman", "Stok", "Laku", "Buang", "Status"},
		{d, "Mie Gomak", 30, 27, 1, "-"},
		{d, "Es Milo", 45, 40, 2, "-"},
		{d, "Milo Panas", 25, 25, 0, "habis"},
		{d, "Rendang", 35, 31, 2, "-"},
	}
	for rIdx, row := range rows {
		axis, _ := excelize.CoordinatesToCellName(1, rIdx+1)
		_ = f.SetSheetRow(sh, axis, &row)
		if rIdx > 0 {
			_ = f.SetCellStyle(sh, axis, axis, dateStyle)
		}
	}
	buf, err := f.WriteToBuffer()
	_ = f.Close()
	if err != nil {
		t.Fatal(err)
	}

	code, body := a.upload("/api/v1/imports/csv/preview", "file", "rekap.xlsx", buf.Bytes(), nil)
	expect(t, code, 200, body, "preview xlsx")
	if s := body["summary"].(map[string]any); s["valid"].(float64) != 4 || s["invalid"].(float64) != 0 {
		t.Fatalf("summary xlsx salah: %v / rows: %v", s, body["rows"])
	}
	cats := map[string]string{}
	for _, x := range body["new_menus"].([]any) {
		mm := x.(map[string]any)
		cats[mm["name"].(string)] = mm["category"].(string)
	}
	if cats["Mie Gomak"] != "Makanan" || cats["Rendang"] != "Makanan" || cats["Es Milo"] != "Minuman" || cats["Milo Panas"] != "Minuman" {
		t.Fatalf("kategori menu baru xlsx salah: %v", cats)
	}

	code, body = a.do("POST", "/api/v1/imports/"+body["import_id"].(string)+"/commit", map[string]any{})
	expect(t, code, 200, body, "commit xlsx")
	if s := body["summary"].(map[string]any); s["created"].(float64) != 4 || s["menus_created"].(float64) != 4 {
		t.Fatalf("commit xlsx summary: %v", s)
	}
}

// Scan multi-halaman: 3 foto dalam satu permintaan → satu scan, baris membawa nomor halaman,
// foto tiap halaman bisa diambil, dan kuota dihitung per halaman.
func TestScanMultiPage(t *testing.T) {
	h := setup(t)
	a := register(t, h, "scan3@contoh.id")
	png := []byte("\x89PNG\r\n\x1a\n" + strings.Repeat("\x00", 64))

	var buf bytes.Buffer
	mw := multipart.NewWriter(&buf)
	for i := 0; i < 3; i++ {
		fw, _ := mw.CreateFormFile("image", fmt.Sprintf("hal%d.png", i+1))
		_, _ = fw.Write(png)
	}
	_ = mw.WriteField("consent", "true")
	mw.Close()
	req := httptest.NewRequest(http.MethodPost, "/api/v1/ledger-scans", &buf)
	req.Header.Set("Content-Type", mw.FormDataContentType())
	code, body := a.send(req)
	expect(t, code, 202, body, "upload 3 halaman")
	if body["page_count"].(float64) != 3 {
		t.Fatalf("page_count: %v", body["page_count"])
	}
	id := body["id"].(string)

	var scan map[string]any
	for i := 0; i < 50; i++ {
		_, scan = a.do("GET", "/api/v1/ledger-scans/"+id, nil)
		if scan["status"] != "processing" {
			break
		}
		time.Sleep(50 * time.Millisecond)
	}
	if scan["status"] != "needs_review" || scan["pages_done"].(float64) != 3 {
		t.Fatalf("status scan: %v pages_done=%v", scan["status"], scan["pages_done"])
	}
	pages := map[float64]int{}
	for _, r := range scan["rows"].([]any) {
		pages[r.(map[string]any)["page"].(float64)]++
	}
	if pages[1] != 2 || pages[2] != 2 || pages[3] != 2 {
		t.Fatalf("baris per halaman (mock = 2/halaman): %v", pages)
	}
	for _, p := range []string{"1", "3"} {
		req := httptest.NewRequest(http.MethodGet, "/api/v1/ledger-scans/"+id+"/image?page="+p, nil)
		if code, _ := a.send(req); code != 200 {
			t.Fatalf("foto halaman %s: status %d", p, code)
		}
	}
	req = httptest.NewRequest(http.MethodGet, "/api/v1/ledger-scans/"+id+"/image?page=4", nil)
	if code, _ := a.send(req); code != 404 {
		t.Fatalf("halaman 4 harus 404, dapat %d", code)
	}
	_, cfg := a.do("GET", "/api/v1/ledger-scans/config", nil)
	if cfg["used_last_24h"].(float64) != 3 {
		t.Fatalf("kuota harus dihitung per halaman: %v", cfg["used_last_24h"])
	}
}

// CSV ala tabel penjual: kolom tidak standar, ada no. transaksi, harga, total, status, dan kategori.
// Tanpa AI (tes): kolom inti dikenali dari judul/isi, kategori diambil dari kolom file.
func TestImportCategoryFromFile(t *testing.T) {
	h := setup(t)
	a := register(t, h, "katfile@contoh.id")
	tz := tenant.Tenant{StoreTZ: "Asia/Jakarta"}
	d := tz.Today().AddDate(0, 0, -1).Format("02/01/2006")
	csv := "Tgl;No Transaksi;Jenis;Nama Menu;Kategori;Terjual;Produksi;Harga;Total;Status\n" +
		d + ";003;Penjualan;Nasi Goreng;Makanan;15;20;15000;225000;Terjual\n" +
		d + ";004;Penjualan;Es Teh;Minuman;20;30;5000;100000;Terjual\n" +
		d + ";005;Penjualan;Kerupuk Udang;Makanan;8;10;2000;16000;Terjual\n"
	code, body := a.upload("/api/v1/imports/csv/preview", "file", "toko.csv", []byte(csv), nil)
	expect(t, code, 200, body, "preview csv kategori")
	m := body["mapping"].(map[string]any)
	for k, v := range map[string]string{"business_date": "Tgl", "menu_name": "Nama Menu", "category": "Kategori", "sold": "Terjual", "produced": "Produksi"} {
		if m[k] != v {
			t.Fatalf("mapping %s = %v, harap %s (semua: %v)", k, m[k], v, m)
		}
	}
	for k, v := range m {
		if v == "No Transaksi" || v == "Harga" || v == "Total" {
			t.Fatalf("kolom %v tidak boleh dipakai sebagai %s", v, k)
		}
	}
	if s := body["summary"].(map[string]any); s["valid"].(float64) != 3 {
		t.Fatalf("summary: %v", s)
	}
	cats := map[string]string{}
	for _, x := range body["new_menus"].([]any) {
		mm := x.(map[string]any)
		cats[mm["name"].(string)] = mm["category"].(string)
	}
	// Kerupuk Udang menurut aturan kata kunci = Camilan, tapi file bilang Makanan → file diutamakan.
	if cats["Nasi Goreng"] != "Makanan" || cats["Es Teh"] != "Minuman" || cats["Kerupuk Udang"] != "Makanan" {
		t.Fatalf("kategori harus dari file: %v", cats)
	}
}

// Foto profil toko & foto menu: unggah, ganti (file lama dihapus), sajikan publik, hapus, validasi.
func TestPhotos(t *testing.T) {
	h := setup(t)
	a := register(t, h, "foto@contoh.id")
	b := register(t, h, "foto-b@contoh.id")
	png := []byte("\x89PNG\r\n\x1a\n" + strings.Repeat("\x00", 64))
	get := func(path string) int {
		req := httptest.NewRequest(http.MethodGet, path, nil)
		w := httptest.NewRecorder()
		h.ServeHTTP(w, req)
		return w.Code
	}
	put := func(c *client, path, filename string, data []byte) (int, map[string]any) {
		var buf bytes.Buffer
		mw := multipart.NewWriter(&buf)
		fw, _ := mw.CreateFormFile("photo", filename)
		_, _ = fw.Write(data)
		mw.Close()
		req := httptest.NewRequest(http.MethodPut, path, &buf)
		req.Header.Set("Content-Type", mw.FormDataContentType())
		return c.send(req)
	}

	// Toko
	code, body := put(a, "/api/v1/store/photo", "logo.png", png)
	expect(t, code, 200, body, "unggah foto toko")
	first := body["photo_url"].(string)
	if !strings.HasPrefix(first, "/media/") || get(first) != 200 {
		t.Fatalf("foto toko tidak tersaji: %v", first)
	}
	code, body = put(a, "/api/v1/store/photo", "logo2.png", png)
	expect(t, code, 200, body, "ganti foto toko")
	second := body["photo_url"].(string)
	if second == first || get(first) != 404 || get(second) != 200 {
		t.Fatalf("ganti foto: lama harus terhapus (%s) & baru tersaji (%s)", first, second)
	}
	_, me := a.do("GET", "/api/v1/me", nil)
	if me["store"].(map[string]any)["photo_url"] != second {
		t.Fatalf("/me harus memuat foto toko: %v", me["store"])
	}
	code, body = put(a, "/api/v1/store/photo", "bukan.txt", []byte("halo bukan gambar"))
	expect(t, code, 400, body, "file bukan foto ditolak")
	code, body = a.do("DELETE", "/api/v1/store/photo", nil)
	expect(t, code, 200, body, "hapus foto toko")
	if body["photo_url"] != nil || get(second) != 404 {
		t.Fatalf("foto toko harus terhapus: %v", body["photo_url"])
	}

	// Menu
	code, body = a.do("POST", "/api/v1/menus", map[string]any{"name": "Nasi Goreng"})
	expect(t, code, 201, body, "buat menu")
	id := body["id"].(string)
	code, body = put(b, "/api/v1/menus/"+id+"/photo", "x.png", png)
	expect(t, code, 404, body, "toko lain tidak bisa mengganti foto menu")
	code, body = put(a, "/api/v1/menus/"+id+"/photo", "ng.png", png)
	expect(t, code, 200, body, "unggah foto menu")
	mp := body["photo_url"].(string)
	_, list := a.do("GET", "/api/v1/menus", nil)
	if list["menus"].([]any)[0].(map[string]any)["photo_url"] != mp || get(mp) != 200 {
		t.Fatalf("foto menu tidak muncul di daftar / tidak tersaji")
	}
	// Menu tanpa riwayat dihapus permanen → fotonya ikut terhapus.
	code, body = a.do("DELETE", "/api/v1/menus/"+id, nil)
	expect(t, code, 200, body, "hapus menu")
	if get(mp) != 404 {
		t.Fatal("foto menu yang dihapus permanen harus ikut terhapus")
	}
	if get("/media/../../etc/passwd") == 200 || get("/media/bukan-nama-valid.png") != 404 {
		t.Fatal("nama file media harus divalidasi")
	}
}

func TestUpdateProfileAndStore(t *testing.T) {
	h := setup(t)
	a := register(t, h, "profil@contoh.id")

	// Nama pemilik kosong ditolak
	code, body := a.do("PATCH", "/api/v1/me", map[string]any{"name": "   "})
	expect(t, code, 422, body, "nama pemilik kosong ditolak")

	// Ubah nama pemilik berhasil & tersimpan di /me
	code, body = a.do("PATCH", "/api/v1/me", map[string]any{"name": "  Bu Sari Baru  "})
	expect(t, code, 200, body, "ubah nama pemilik")
	if body["name"] != "Bu Sari Baru" {
		t.Fatalf("nama pemilik harus diperbarui: %v", body["name"])
	}

	// Ubah nama toko berhasil & tersimpan di /me
	code, body = a.do("PATCH", "/api/v1/store", map[string]any{"name": "  Warung Bu Sari  "})
	expect(t, code, 200, body, "ubah nama toko")
	if body["name"] != "Warung Bu Sari" {
		t.Fatalf("nama toko harus diperbarui: %v", body["name"])
	}

	// Default show_revenue harus false, dan bisa diubah lewat PATCH /store
	if body["show_revenue"] != false {
		t.Fatalf("default show_revenue harus false: %v", body["show_revenue"])
	}
	code, body = a.do("PATCH", "/api/v1/store", map[string]any{"show_revenue": true})
	expect(t, code, 200, body, "aktifkan show_revenue")
	if body["show_revenue"] != true {
		t.Fatalf("show_revenue harus berubah ke true: %v", body["show_revenue"])
	}

	code, me := a.do("GET", "/api/v1/me", nil)
	expect(t, code, 200, me, "get me setelah update")
	if me["user"].(map[string]any)["name"] != "Bu Sari Baru" || me["store"].(map[string]any)["name"] != "Warung Bu Sari" || me["store"].(map[string]any)["show_revenue"] != true {
		t.Fatalf("perubahan /me tidak tersimpan: %v", me)
	}
}

func TestExportXLSX(t *testing.T) {
	h := setup(t)
	a := register(t, h, "xlsx@contoh.id")

	code, body := a.do("POST", "/api/v1/menus", map[string]any{"name": "Nasi Goreng", "price_idr": 15000, "cost_per_portion_idr": 8000})
	expect(t, code, 201, body, "buat menu xlsx")
	menuID := body["id"].(string)

	today := time.Now().UTC().Format("2006-01-02")
	code, body = a.do("PUT", "/api/v1/daily-records", map[string]any{
		"records": []any{map[string]any{"menu_id": menuID, "business_date": today, "produced": 40, "sold": 35, "wasted": 2, "stockout": false}},
	})
	expect(t, code, 200, body, "simpan rekap xlsx")

	req := httptest.NewRequest(http.MethodGet, "/api/v1/reports/export.xlsx?from="+today+"&to="+today, nil)
	req.Header.Set("Authorization", "Bearer "+a.token)
	w := httptest.NewRecorder()
	h.ServeHTTP(w, req)
	if w.Code != 200 {
		t.Fatalf("export xlsx status %d: %s", w.Code, w.Body.String())
	}
	if !strings.Contains(w.Header().Get("Content-Type"), "spreadsheetml.sheet") {
		t.Fatalf("content-type bukan xlsx: %s", w.Header().Get("Content-Type"))
	}
	if !bytes.HasPrefix(w.Body.Bytes(), []byte("PK")) {
		t.Fatal("isi file xlsx harus berupa zip workbook (PK)")
	}
}

func TestGoogleAuthAndAccountLinking(t *testing.T) {
	a := setupApp(t)
	a.Auth.VerifyGoogle = func(_ context.Context, tok string) (auth.GoogleClaims, error) {
		switch tok {
		case "tok-baru":
			return auth.GoogleClaims{Sub: "sub-baru", Email: "google.baru@gmail.com", Name: "Budi Santoso", EmailVerified: true}, nil
		case "tok-manual":
			return auth.GoogleClaims{Sub: "sub-manual", Email: "pribadi.okto@gmail.com", Name: "Pak Okto", EmailVerified: true}, nil
		default:
			return auth.GoogleClaims{}, fmt.Errorf("token tidak valid")
		}
	}

	// 1. Register pengguna baru via Google
	g := &client{t: t, h: a.Router}
	code, body := g.do("POST", "/api/v1/auth/google", map[string]any{"id_token": "tok-baru"})
	expect(t, code, 201, body, "register google")
	g.token = body["token"].(string)
	if body["is_new"] != true {
		t.Fatalf("is_new harus true: %v", body["is_new"])
	}
	u := body["user"].(map[string]any)
	if u["has_password"] != false || u["google_email"] != "google.baru@gmail.com" {
		t.Fatalf("user google salah: %v", u)
	}

	// 2. Masuk ulang dengan Google akun yang sama -> 200 & is_new=false
	code, body = g.do("POST", "/api/v1/auth/google", map[string]any{"id_token": "tok-baru"})
	expect(t, code, 200, body, "login ulang google")
	if body["is_new"] != false {
		t.Fatalf("login ulang harus is_new=false: %v", body["is_new"])
	}

	// 3. Endpoint lepas tautan tidak tersedia lagi (fitur dihapus)
	code, body = g.do("DELETE", "/api/v1/auth/google/link", nil)
	expect(t, code, 404, body, "endpoint lepas google tidak ada")

	// 4. Buat kata sandi awal tanpa current_password -> has_password menjadi true & tautan Google tetap ada
	code, body = g.do("POST", "/api/v1/auth/password", map[string]any{"new_password": "password123"})
	expect(t, code, 204, body, "buat kata sandi awal")
	code, body = g.do("GET", "/api/v1/me", nil)
	expect(t, code, 200, body, "cek /me setelah buat sandi")
	meUser := body["user"].(map[string]any)
	if meUser["has_password"] != true || meUser["google_email"] != "google.baru@gmail.com" {
		t.Fatalf("status setelah buat sandi salah: %v", meUser)
	}

	// 5. Akun yang sudah tertaut tidak bisa menimpa tautan Google-nya; akun lama tanpa Google bisa menautkan akun Google
	code, body = g.do("POST", "/api/v1/auth/google/link", map[string]any{"id_token": "tok-manual"})
	expect(t, code, 422, body, "akun sudah tertaut tidak boleh menimpa google")

	legacy := register(t, a.Router, "warung@yahoo.co.id")
	code, body = legacy.do("POST", "/api/v1/auth/google/link", map[string]any{"id_token": "tok-manual"})
	expect(t, code, 200, body, "tautkan google akun lama")
	if body["google_email"] != "pribadi.okto@gmail.com" {
		t.Fatalf("google_email tertaut salah: %v", body)
	}
	// Akun lain yang belum tertaut tidak boleh menautkan google_sub yang sudah dipakai
	legacy2 := register(t, a.Router, "warung2@yahoo.co.id")
	code, body = legacy2.do("POST", "/api/v1/auth/google/link", map[string]any{"id_token": "tok-manual"})
	expect(t, code, 422, body, "konflik tautan google")

	// Login via Google langsung masuk ke akun warung@yahoo.co.id
	code, body = (&client{t: t, h: a.Router}).do("POST", "/api/v1/auth/google", map[string]any{"id_token": "tok-manual"})
	expect(t, code, 200, body, "login via google tertaut")
	if body["user"].(map[string]any)["email"] != "warung@yahoo.co.id" {
		t.Fatalf("harus login ke akun yang tertaut: %v", body["user"])
	}
}
