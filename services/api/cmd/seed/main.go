// Command seed membuat akun demo berisi DATA SIMULASI (sintetis, bukan data penjual nyata).
//
//	go run ./cmd/seed            # buat ulang akun demo
//	SEED_EMAIL=... SEED_PASSWORD=... go run ./cmd/seed
package main

import (
	"context"
	"fmt"
	"log/slog"
	"math"
	"math/rand/v2"
	"os"
	"time"
	_ "time/tzdata"

	"github.com/jackc/pgx/v5"
	"golang.org/x/crypto/bcrypt"

	"github.com/sajitepat/api/internal/category"
	"github.com/sajitepat/api/internal/config"
	"github.com/sajitepat/api/internal/db"
	"github.com/sajitepat/api/migrations"
)

type menuDef struct {
	name     string
	price    int64
	cost     int64
	capacity *int
	base     float64 // rata-rata permintaan harian
	aliases  []string
}

func ip(v int) *int { return &v }

func main() {
	config.LoadDotEnv(".env")
	url := os.Getenv("DATABASE_URL")
	if url == "" {
		slog.Error("DATABASE_URL wajib diisi")
		os.Exit(1)
	}
	email := envOr("SEED_EMAIL", "demo@sajitepat.id")
	password := envOr("SEED_PASSWORD", "sajitepat123")
	ctx := context.Background()
	pool, err := db.Connect(ctx, url)
	if err != nil {
		slog.Error("db", "err", err)
		os.Exit(1)
	}
	defer pool.Close()
	if err := db.Migrate(ctx, pool, migrations.FS); err != nil {
		slog.Error("migrasi", "err", err)
		os.Exit(1)
	}

	hash, _ := bcrypt.GenerateFromPassword([]byte(password), 12)
	loc, _ := time.LoadLocation("Asia/Jakarta")
	now := time.Now().In(loc)
	today := time.Date(now.Year(), now.Month(), now.Day(), 0, 0, 0, 0, time.UTC)
	rng := rand.New(rand.NewPCG(2026, 11))

	menus := []menuDef{
		{"Nasi Goreng", 15000, 7000, ip(80), 48, []string{"NG", "Nasgor"}},
		{"Ayam Geprek", 18000, 9500, ip(60), 34, []string{"AG", "Geprek"}},
		{"Mie Ayam", 13000, 6000, nil, 26, []string{"MA", "Mie"}},
		{"Soto Ayam", 14000, 6500, nil, 18, []string{"Soto"}},
		{"Es Teh Manis", 5000, 1500, nil, 70, []string{"ET", "Teh"}},
	}
	// Faktor hari: Senin..Sabtu ramai di hari kerja, Jumat paling ramai; Minggu tutup.
	weekday := map[time.Weekday]float64{
		time.Monday: 1.0, time.Tuesday: 0.95, time.Wednesday: 1.0, time.Thursday: 1.05, time.Friday: 1.25, time.Saturday: 0.8,
	}

	err = pgx.BeginFunc(ctx, pool, func(tx pgx.Tx) error {
		if _, err := tx.Exec(ctx, `DELETE FROM users WHERE lower(email)=lower($1)`, email); err != nil {
			return err
		}
		var uid, sid string
		if err := tx.QueryRow(ctx, `INSERT INTO users (email, name, password_hash) VALUES ($1,'Bu Sari',$2) RETURNING id`,
			email, string(hash)).Scan(&uid); err != nil {
			return err
		}
		if err := tx.QueryRow(ctx, `INSERT INTO stores (owner_user_id, name, timezone, buffer_percent, onboarding_done)
			VALUES ($1,'Kantin Bu Sari','Asia/Jakarta',5,true) RETURNING id`, uid).Scan(&sid); err != nil {
			return err
		}
		if err := category.SeedDefaults(ctx, tx, sid); err != nil {
			return err
		}
		catID := map[string]string{}
		crows, err := tx.Query(ctx, `SELECT id, name FROM menu_categories WHERE store_id=$1`, sid)
		if err != nil {
			return err
		}
		for crows.Next() {
			var cid, cname string
			if err := crows.Scan(&cid, &cname); err != nil {
				crows.Close()
				return err
			}
			catID[cname] = cid
		}
		crows.Close()
		if err := crows.Err(); err != nil {
			return err
		}
		for mi, m := range menus {
			catName := "Makanan"
			if m.name == "Es Teh Manis" {
				catName = "Minuman"
			}
			var mid string
			if err := tx.QueryRow(ctx, `INSERT INTO menus (store_id, category_id, name, price_idr, cost_per_portion_idr, capacity)
				VALUES ($1,$2,$3,$4,$5,$6) RETURNING id`, sid, catID[catName], m.name, m.price, m.cost, m.capacity).Scan(&mid); err != nil {
				return err
			}
			for _, a := range m.aliases {
				if _, err := tx.Exec(ctx, `INSERT INTO menu_aliases (store_id, menu_id, alias) VALUES ($1,$2,$3)`, sid, mid, a); err != nil {
					return err
				}
			}
			for back := 60; back >= 1; back-- {
				d := today.AddDate(0, 0, -back)
				// Soto baru mulai dijual 7 hari lalu → contoh cold start.
				if m.name == "Soto Ayam" && back > 7 {
					continue
				}
				// Beberapa hari tidak tercatat sama sekali (tidak di-zero-fill).
				if rng.Float64() < 0.04 {
					continue
				}
				if d.Weekday() == time.Sunday {
					if _, err := tx.Exec(ctx, `INSERT INTO daily_records (store_id, menu_id, business_date, is_closed, source, created_by, updated_by, note)
						VALUES ($1,$2,$3,true,'manual',$4,$4,'Tutup hari Minggu')`, sid, mid, d, uid); err != nil {
						return err
					}
					continue
				}
				demand := int(math.Round(m.base * weekday[d.Weekday()] * (0.85 + rng.Float64()*0.3)))
				// Penjual biasanya membuat ±10–20% lebih banyak dari perkiraan pribadinya.
				produced := int(math.Round(m.base * (1.05 + rng.Float64()*0.2)))
				if m.capacity != nil && produced > *m.capacity {
					produced = *m.capacity
				}
				sold := min(demand, produced)
				stockout := demand > produced
				unsold := produced - sold
				wasted := int(math.Round(float64(unsold) * (0.3 + rng.Float64()*0.5)))
				var pP, pW *int
				var pS *bool
				pP, pW, pS = &produced, &wasted, &stockout
				// Data lama (>45 hari) hanya mencatat terjual, seperti buku catatan sederhana.
				if back > 45 || (mi == 2 && rng.Float64() < 0.3) {
					pP, pW, pS = nil, nil, nil
				}
				src := "manual"
				if back > 30 {
					src = "csv"
				}
				if _, err := tx.Exec(ctx, `INSERT INTO daily_records (store_id, menu_id, business_date, produced, sold, wasted, stockout, source, created_by, updated_by)
					VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$9)`, sid, mid, d, pP, sold, pW, pS, src, uid); err != nil {
					return err
				}
			}
		}
		_, err = tx.Exec(ctx, `INSERT INTO audit_events (store_id, actor_user_id, type, metadata) VALUES ($1,$2,'seed.simulation','{"note":"data sintetis untuk demo"}')`, sid, uid)
		return err
	})
	if err != nil {
		slog.Error("seed gagal", "err", err)
		os.Exit(1)
	}
	fmt.Printf("Akun demo (DATA SIMULASI) siap:\n  email: %s\n  kata sandi: %s\n", email, password)
}

func envOr(k, d string) string {
	if v := os.Getenv(k); v != "" {
		return v
	}
	return d
}
