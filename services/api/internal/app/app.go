// Package app merakit semua modul menjadi satu HTTP router (modular monolith).
package app

import (
	"net/http"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/sajitepat/api/internal/ai"
	"github.com/sajitepat/api/internal/audit"
	"github.com/sajitepat/api/internal/auth"
	"github.com/sajitepat/api/internal/category"
	"github.com/sajitepat/api/internal/config"
	"github.com/sajitepat/api/internal/history"
	"github.com/sajitepat/api/internal/httpx"
	"github.com/sajitepat/api/internal/importcsv"
	"github.com/sajitepat/api/internal/ledger"
	"github.com/sajitepat/api/internal/ledger/vision"
	"github.com/sajitepat/api/internal/mailer"
	"github.com/sajitepat/api/internal/media"
	"github.com/sajitepat/api/internal/menu"
	"github.com/sajitepat/api/internal/recommendation"
	"github.com/sajitepat/api/internal/report"
	"github.com/sajitepat/api/internal/store"
)

type App struct {
	Router *gin.Engine
	Ledger *ledger.Handler
	Auth   *auth.Service
}

// NewAssistant memakai provider AI yang sama dengan Smart Ledger Scan untuk tugas teks
// (kategori menu & pengenalan kolom CSV). Tanpa AI aktif, dipakai aturan kata kunci.
func NewAssistant(cfg config.Config) *ai.Assistant {
	// Batas 40 dtk agar pratinjau impor tetap cepat (aplikasi menunggu maks. 60 dtk); lewat itu pakai aturan.
	a := &ai.Assistant{Timeout: min(cfg.VisionTimeout, 40*time.Second)}
	if !cfg.VisionEnabled {
		return a
	}
	switch cfg.VisionProvider {
	case "gemini":
		if cfg.GeminiAPIKey != "" {
			a.Provider = &ai.Gemini{APIKey: cfg.GeminiAPIKey, Model: cfg.GeminiModel}
		}
	case "agy":
		a.Provider = ai.NewAgy(cfg.AgyPath, cfg.AgyModel, 2)
	}
	return a
}

// NewMailer memakai SMTP bila dikonfigurasi; bila tidak, kode OTP hanya dicetak ke log (development).
func NewMailer(cfg config.Config) mailer.Sender {
	if !cfg.SMTPEnabled() {
		return mailer.Log{}
	}
	return &mailer.SMTP{Host: cfg.SMTPHost, Port: cfg.SMTPPort, Username: cfg.SMTPUsername, Password: cfg.SMTPPassword,
		From: cfg.SMTPFrom, FromName: cfg.SMTPFromName}
}

// NewExtractor memilih provider Vision sesuai konfigurasi (nil = nonaktif).
func NewExtractor(cfg config.Config) vision.Extractor {
	if !cfg.VisionEnabled {
		return nil
	}
	switch cfg.VisionProvider {
	case "gemini":
		return &vision.Gemini{APIKey: cfg.GeminiAPIKey, Model: cfg.GeminiModel, Timeout: cfg.VisionTimeout}
	case "mock":
		return &vision.Mock{}
	default:
		return vision.NewAgy(cfg.AgyPath, cfg.AgyModel, cfg.VisionTimeout, 2)
	}
}

func New(cfg config.Config, pool *pgxpool.Pool, extractor vision.Extractor) *App {
	if cfg.IsProduction() {
		gin.SetMode(gin.ReleaseMode)
	}
	r := gin.New()
	r.Use(gin.Recovery(), httpx.RequestID(), httpx.Logger(), httpx.CORS(cfg.CORSAllowedOrigins))
	r.MaxMultipartMemory = 8 << 20
	// Di belakang reverse proxy lokal (Tailscale Funnel / Cloudflare Tunnel).
	_ = r.SetTrustedProxies([]string{"127.0.0.1", "::1", "172.16.0.0/12", "10.0.0.0/8"})

	authSvc := &auth.Service{Pool: pool, Secret: []byte(cfg.JWTSecret), TokenTTL: cfg.TokenTTL, Mailer: NewMailer(cfg), OTPTTL: cfg.OTPTTL, GoogleClientID: cfg.GoogleClientID}
	photos := &media.Store{Dir: cfg.UploadDir, MaxBytes: cfg.MaxUploadBytes}
	storeH := &store.Handler{Pool: pool, Media: photos}
	menuH := &menu.Handler{Pool: pool, Media: photos}
	catH := &category.Handler{Pool: pool}
	histH := &history.Handler{Pool: pool}
	assistant := NewAssistant(cfg)
	impH := &importcsv.Handler{Pool: pool, MaxBytes: 5 << 20, AI: assistant}
	recH := &recommendation.Handler{Pool: pool}
	repH := &report.Handler{Pool: pool}
	audH := &audit.Handler{Pool: pool}
	ledH := &ledger.Handler{Pool: pool, Extractor: extractor, UploadDir: cfg.UploadDir, MaxBytes: cfg.MaxUploadBytes,
		DailyLimit: cfg.VisionDailyLimit, Retention: cfg.VisionImageRetention, Timeout: cfg.VisionTimeout, AI: assistant}

	loginLimit := httpx.NewRateLimiter(10, 10)
	importLimit := httpx.NewRateLimiter(30, 10)
	scanLimit := httpx.NewRateLimiter(6, 3)
	otpLimit := httpx.NewRateLimiter(5, 3)

	r.GET("/healthz", func(c *gin.Context) {
		ctx, cancel := contextTimeout(c, 2*time.Second)
		defer cancel()
		if err := pool.Ping(ctx); err != nil {
			c.JSON(http.StatusServiceUnavailable, gin.H{"status": "degraded", "database": "down"})
			return
		}
		c.JSON(http.StatusOK, gin.H{"status": "ok", "database": "up", "vision": extractor != nil, "time": time.Now().UTC()})
	})

	// Foto profil toko & menu (publik, nama acak; lihat paket media).
	r.GET("/media/:name", photos.Serve)

	v1 := r.Group("/api/v1")
	v1.POST("/auth/register/otp", otpLimit.Middleware("otp"), authSvc.RequestRegisterOTP)
	v1.POST("/auth/register", loginLimit.Middleware("register"), authSvc.Register)
	v1.POST("/auth/login", loginLimit.Middleware("login"), authSvc.Login)
	v1.POST("/auth/password/forgot", otpLimit.Middleware("otp-reset"), authSvc.RequestResetOTP)
	v1.POST("/auth/password/forgot/verify", loginLimit.Middleware("reset-verify"), authSvc.VerifyResetOTP)
	v1.POST("/auth/password/reset", loginLimit.Middleware("reset"), authSvc.ResetPassword)
	v1.POST("/auth/google", loginLimit.Middleware("google"), authSvc.GoogleAuth)

	p := v1.Group("", authSvc.Middleware())
	p.POST("/auth/logout", authSvc.Logout)
	p.POST("/auth/password", authSvc.ChangePassword)
	p.POST("/auth/google/link", authSvc.LinkGoogle)
	p.GET("/me", authSvc.Me)
	p.PATCH("/me", authSvc.UpdateMe)

	p.GET("/store", storeH.Get)
	p.PATCH("/store", storeH.Patch)
	p.PUT("/store/photo", scanLimit.Middleware("photo"), storeH.PutPhoto)
	p.DELETE("/store/photo", storeH.DeletePhoto)

	p.GET("/menus", menuH.List)
	p.POST("/menus", menuH.Create)
	p.PATCH("/menus/:id", menuH.Patch)
	p.DELETE("/menus/:id", menuH.Delete)
	p.PUT("/menus/:id/photo", menuH.PutPhoto)
	p.DELETE("/menus/:id/photo", menuH.DeletePhoto)
	p.POST("/menus/:id/aliases", menuH.AddAlias)
	p.DELETE("/menu-aliases/:id", menuH.DeleteAlias)

	p.GET("/menu-categories", catH.List)
	p.POST("/menu-categories", catH.Create)
	p.PUT("/menu-categories/order", catH.Reorder)
	p.PATCH("/menu-categories/:id", catH.Patch)
	p.DELETE("/menu-categories/:id", catH.Delete)

	p.GET("/daily-records", histH.List)
	p.PUT("/daily-records", histH.Upsert)
	p.DELETE("/daily-records/:id", histH.Delete)

	p.GET("/imports", impH.List)
	p.GET("/imports/csv/template", impH.Template)
	p.POST("/imports/csv/preview", importLimit.Middleware("import"), impH.Preview)
	p.POST("/imports/:id/commit", impH.Commit)
	p.POST("/imports/:id/cancel", impH.Cancel)

	p.GET("/recommendations", recH.List)
	p.GET("/recommendations/backtest", recH.Backtest)
	p.POST("/recommendations/:id/override", recH.Decide)
	p.POST("/recommendations/:id/reset", recH.Reset)

	p.GET("/reports/summary", repH.Summary)
	p.GET("/reports/export.csv", repH.ExportCSV)
	p.GET("/reports/export.xlsx", repH.ExportXLSX)

	p.GET("/ledger-scans/config", ledH.Config)
	p.GET("/ledger-scans", ledH.List)
	p.POST("/ledger-scans", scanLimit.Middleware("scan"), ledH.Create)
	p.GET("/ledger-scans/:id", ledH.Get)
	p.GET("/ledger-scans/:id/image", ledH.Image)
	p.POST("/ledger-scans/:id/confirm", ledH.Confirm)
	p.DELETE("/ledger-scans/:id", ledH.Discard)

	p.GET("/audit-events", audH.List)

	r.NoRoute(func(c *gin.Context) {
		httpx.Fail(c, httpx.NotFound("Endpoint tidak ditemukan."))
	})
	return &App{Router: r, Ledger: ledH, Auth: authSvc}
}
