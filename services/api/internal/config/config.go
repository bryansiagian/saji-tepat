// Package config membaca konfigurasi dari environment (dan file .env bila ada).
package config

import (
	"bufio"
	"errors"
	"os"
	"strconv"
	"strings"
	"time"
)

type Config struct {
	AppEnv             string
	HTTPPort           string
	DatabaseURL        string
	JWTSecret          string
	TokenTTL           time.Duration
	CORSAllowedOrigins []string
	UploadDir          string
	MaxUploadBytes     int64

	VisionEnabled        bool
	VisionProvider       string // "agy" | "gemini" | "mock"
	VisionTimeout        time.Duration
	VisionDailyLimit     int
	VisionImageRetention time.Duration
	AgyPath              string
	AgyModel             string
	GeminiAPIKey         string
	GeminiModel          string

	// Email OTP (mis. Gmail: smtp.gmail.com:587 + App Password).
	SMTPHost     string
	SMTPPort     string
	SMTPUsername string
	SMTPPassword string
	SMTPFrom     string
	SMTPFromName string
	OTPTTL       time.Duration

	// Google OAuth Client ID (Web client dipakai untuk verifikasi ID token Web & Android).
	GoogleClientID string
}

// SMTPEnabled bernilai true bila kredensial SMTP sudah diisi.
func (c Config) SMTPEnabled() bool { return c.SMTPUsername != "" && c.SMTPPassword != "" }

// LoadDotEnv memuat KEY=VALUE dari file bila ada, tanpa menimpa env yang sudah diset.
func LoadDotEnv(path string) {
	f, err := os.Open(path)
	if err != nil {
		return
	}
	defer f.Close()
	sc := bufio.NewScanner(f)
	for sc.Scan() {
		line := strings.TrimSpace(sc.Text())
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}
		k, v, ok := strings.Cut(line, "=")
		if !ok {
			continue
		}
		k = strings.TrimSpace(k)
		v = strings.Trim(strings.TrimSpace(v), `"'`)
		if _, exists := os.LookupEnv(k); !exists {
			os.Setenv(k, v)
		}
	}
}

func Load() (Config, error) {
	c := Config{
		AppEnv:               get("APP_ENV", "development"),
		HTTPPort:             get("HTTP_PORT", "8080"),
		DatabaseURL:          os.Getenv("DATABASE_URL"),
		JWTSecret:            os.Getenv("JWT_SECRET"),
		TokenTTL:             time.Duration(getInt("TOKEN_TTL_HOURS", 24*30)) * time.Hour, // sesi login berlaku 30 hari
		CORSAllowedOrigins:   splitList(get("CORS_ALLOWED_ORIGINS", "http://localhost:5173")),
		UploadDir:            get("UPLOAD_DIR", "./data/uploads"),
		MaxUploadBytes:       int64(getInt("MAX_UPLOAD_MB", 10)) << 20,
		VisionEnabled:        getBool("VISION_ENABLED", false),
		VisionProvider:       get("VISION_PROVIDER", "agy"),
		VisionTimeout:        time.Duration(getInt("VISION_TIMEOUT_SECONDS", 180)) * time.Second,
		VisionDailyLimit:     getInt("VISION_DAILY_LIMIT_PER_STORE", 20),
		VisionImageRetention: time.Duration(getInt("VISION_IMAGE_RETENTION_DAYS", 7)) * 24 * time.Hour,
		AgyPath:              get("AGY_PATH", "agy"),
		AgyModel:             os.Getenv("AGY_MODEL"),
		GeminiAPIKey:         os.Getenv("GEMINI_API_KEY"),
		GeminiModel:          get("GEMINI_MODEL", "gemini-2.5-flash"),
		SMTPHost:             get("SMTP_HOST", "smtp.gmail.com"),
		SMTPPort:             get("SMTP_PORT", "587"),
		SMTPUsername:         strings.TrimSpace(os.Getenv("SMTP_USERNAME")),
		// App Password Gmail sering disalin dengan spasi ("abcd efgh ijkl mnop"); spasi dibuang.
		SMTPPassword: strings.ReplaceAll(strings.TrimSpace(os.Getenv("SMTP_PASSWORD")), " ", ""),
		SMTPFrom:     strings.TrimSpace(os.Getenv("SMTP_FROM")),
		SMTPFromName:   get("SMTP_FROM_NAME", "SajiTepat"),
		OTPTTL:         time.Duration(getInt("OTP_TTL_MINUTES", 10)) * time.Minute,
		GoogleClientID: get("GOOGLE_CLIENT_ID", "342456706355-c5g9f50m4tl7mqune4mk8etpnsskf47l.apps.googleusercontent.com"),
	}
	if c.DatabaseURL == "" {
		return c, errors.New("DATABASE_URL wajib diisi")
	}
	if len(c.JWTSecret) < 32 {
		return c, errors.New("JWT_SECRET wajib diisi minimal 32 karakter")
	}
	if c.IsProduction() && !c.SMTPEnabled() {
		return c, errors.New("SMTP_USERNAME dan SMTP_PASSWORD wajib diisi di production (untuk email OTP pendaftaran)")
	}
	return c, nil
}

func (c Config) IsProduction() bool { return c.AppEnv == "production" }

func get(k, def string) string {
	if v := strings.TrimSpace(os.Getenv(k)); v != "" {
		return v
	}
	return def
}

func getInt(k string, def int) int {
	if v, err := strconv.Atoi(strings.TrimSpace(os.Getenv(k))); err == nil {
		return v
	}
	return def
}

func getBool(k string, def bool) bool {
	if v, err := strconv.ParseBool(strings.TrimSpace(os.Getenv(k))); err == nil {
		return v
	}
	return def
}

func splitList(s string) []string {
	var out []string
	for _, p := range strings.Split(s, ",") {
		if p = strings.TrimSpace(p); p != "" {
			out = append(out, p)
		}
	}
	return out
}
