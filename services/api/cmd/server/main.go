// Command server menjalankan SajiTepat REST API.
package main

import (
	"context"
	"errors"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"
	_ "time/tzdata" // zona waktu tersedia walau OS/container tidak punya tzdata

	"github.com/sajitepat/api/internal/app"
	"github.com/sajitepat/api/internal/config"
	"github.com/sajitepat/api/internal/db"
	"github.com/sajitepat/api/migrations"
)

func main() {
	slog.SetDefault(slog.New(slog.NewJSONHandler(os.Stdout, nil)))
	config.LoadDotEnv(".env")
	cfg, err := config.Load()
	if err != nil {
		slog.Error("konfigurasi tidak valid", "err", err)
		os.Exit(1)
	}
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	pool, err := db.Connect(ctx, cfg.DatabaseURL)
	if err != nil {
		slog.Error("database", "err", err)
		os.Exit(1)
	}
	defer pool.Close()
	if err := db.Migrate(ctx, pool, migrations.FS); err != nil {
		slog.Error("migrasi", "err", err)
		os.Exit(1)
	}
	if err := os.MkdirAll(cfg.UploadDir, 0o700); err != nil {
		slog.Error("upload dir", "err", err)
		os.Exit(1)
	}

	extractor := app.NewExtractor(cfg)
	a := app.New(cfg, pool, extractor)

	// Perawatan berkala: scan macet & retensi foto.
	go func() {
		t := time.NewTicker(10 * time.Minute)
		defer t.Stop()
		a.Ledger.Maintenance(ctx)
		for {
			select {
			case <-ctx.Done():
				return
			case <-t.C:
				a.Ledger.Maintenance(ctx)
			}
		}
	}()

	srv := &http.Server{
		Addr:              ":" + cfg.HTTPPort,
		Handler:           a.Router,
		ReadHeaderTimeout: 10 * time.Second,
		ReadTimeout:       60 * time.Second,
		WriteTimeout:      60 * time.Second,
		IdleTimeout:       120 * time.Second,
	}
	go func() {
		provider := "nonaktif"
		if extractor != nil {
			provider = extractor.Name()
		}
		slog.Info("SajiTepat API berjalan", "port", cfg.HTTPPort, "env", cfg.AppEnv, "vision", provider)
		if err := srv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			slog.Error("server", "err", err)
			stop()
		}
	}()
	<-ctx.Done()
	shutdownCtx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()
	_ = srv.Shutdown(shutdownCtx)
	slog.Info("server berhenti")
}
