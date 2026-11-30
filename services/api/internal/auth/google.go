package auth

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"net/url"
	"strconv"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/gin-gonic/gin"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"

	"github.com/sajitepat/api/internal/audit"
	"github.com/sajitepat/api/internal/category"
	"github.com/sajitepat/api/internal/httpx"
	"github.com/sajitepat/api/internal/tenant"
)

// GoogleClaims hasil verifikasi Google ID Token.
type GoogleClaims struct {
	Sub           string
	Email         string
	Name          string
	EmailVerified bool
}

// GoogleVerifier memverifikasi Google ID Token dan mengembalikan klaim identitas pengguna.
type GoogleVerifier func(ctx context.Context, idToken string) (GoogleClaims, error)

type googleAuthReq struct {
	IDToken   string `json:"id_token"`
	StoreName string `json:"store_name"`
	Timezone  string `json:"timezone"`
}

type googleLinkReq struct {
	IDToken string `json:"id_token"`
}

var googleHTTPClient = &http.Client{Timeout: 10 * time.Second}

func (s *Service) verifyGoogleToken(ctx context.Context, idToken string) (GoogleClaims, error) {
	idToken = strings.TrimSpace(idToken)
	if idToken == "" {
		return GoogleClaims{}, httpx.BadRequest("Token Google tidak boleh kosong.")
	}
	if s.VerifyGoogle != nil {
		return s.VerifyGoogle(ctx, idToken)
	}
	if strings.TrimSpace(s.GoogleClientID) == "" {
		return GoogleClaims{}, httpx.BadRequest("Masuk dengan Google belum dikonfigurasi di server.")
	}

	u := "https://oauth2.googleapis.com/tokeninfo?id_token=" + url.QueryEscape(idToken)
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, u, nil)
	if err != nil {
		return GoogleClaims{}, err
	}
	resp, err := googleHTTPClient.Do(req)
	if err != nil {
		return GoogleClaims{}, httpx.BadRequest("Gagal memverifikasi akun Google. Periksa koneksi internet dan coba lagi.")
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK {
		return GoogleClaims{}, httpx.Unauthorized("Sesi Google tidak valid atau kedaluwarsa. Silakan ulangi.")
	}

	var payload struct {
		Aud           string `json:"aud"`
		Sub           string `json:"sub"`
		Email         string `json:"email"`
		EmailVerified any    `json:"email_verified"`
		Name          string `json:"name"`
		Iss           string `json:"iss"`
		Exp           string `json:"exp"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&payload); err != nil {
		return GoogleClaims{}, httpx.Unauthorized("Respons verifikasi Google tidak valid.")
	}
	if payload.Aud != s.GoogleClientID {
		return GoogleClaims{}, httpx.Unauthorized("Token Google bukan ditujukan untuk aplikasi SajiTepat ini.")
	}
	if payload.Iss != "accounts.google.com" && payload.Iss != "https://accounts.google.com" {
		return GoogleClaims{}, httpx.Unauthorized("Penerbit token Google tidak dikenali.")
	}
	if expUnix, err := strconv.ParseInt(strings.TrimSpace(payload.Exp), 10, 64); err != nil || expUnix <= time.Now().Unix() {
		return GoogleClaims{}, httpx.Unauthorized("Token Google sudah kedaluwarsa. Silakan masuk ulang.")
	}
	verified := parseJSONBool(payload.EmailVerified)
	email := normEmail(payload.Email)
	if payload.Sub == "" || email == "" || !verified {
		return GoogleClaims{}, httpx.Unauthorized("Email akun Google belum terverifikasi.")
	}

	name := strings.TrimSpace(payload.Name)
	if name == "" {
		local, _, _ := strings.Cut(email, "@")
		name = local
	}
	if utf8.RuneCountInString(name) > 80 {
		name = string([]rune(name)[:80])
	}

	return GoogleClaims{
		Sub:           payload.Sub,
		Email:         email,
		Name:          name,
		EmailVerified: true,
	}, nil
}

func parseJSONBool(v any) bool {
	switch x := v.(type) {
	case bool:
		return x
	case string:
		return strings.EqualFold(strings.TrimSpace(x), "true")
	default:
		return false
	}
}

func defaultStoreName(ownerName string) string {
	first, _, _ := strings.Cut(strings.TrimSpace(ownerName), " ")
	if first == "" {
		return "Usaha Saya"
	}
	name := "Usaha " + first
	if utf8.RuneCountInString(name) > 80 {
		return string([]rune(name)[:80])
	}
	return name
}

// GoogleAuth masuk atau mendaftarkan pengguna baru menggunakan Google ID Token.
func (s *Service) GoogleAuth(c *gin.Context) {
	var req googleAuthReq
	if err := httpx.BindJSON(c, &req); err != nil {
		httpx.Fail(c, err)
		return
	}
	if req.Timezone == "" {
		req.Timezone = "Asia/Jakarta"
	}
	if _, err := time.LoadLocation(req.Timezone); err != nil {
		httpx.Fail(c, httpx.Validation("Zona waktu tidak dikenal.", map[string]string{"timezone": "Zona waktu tidak dikenal."}))
		return
	}

	gc, err := s.verifyGoogleToken(c.Request.Context(), req.IDToken)
	if err != nil {
		httpx.Fail(c, err)
		return
	}

	var u User
	var st Store
	var isNew bool

	err = pgx.BeginFunc(c, s.Pool, func(tx pgx.Tx) error {
		// 1. Cek berdasarkan google_sub (sudah pernah masuk atau ditautkan lewat Google).
		row := tx.QueryRow(c, `SELECT `+userCols+` FROM users WHERE google_sub=$1`, gc.Sub)
		err := scanUser(row, &u)
		if err == nil {
			if u.GoogleEmail == nil || *u.GoogleEmail != gc.Email {
				row2 := tx.QueryRow(c, `UPDATE users SET google_email=$2 WHERE id=$1 RETURNING `+userCols, u.ID, gc.Email)
				if err := scanUser(row2, &u); err != nil {
					return err
				}
			}
			st, err = loadStore(c, tx, u.ID)
			if err != nil {
				return err
			}
			return audit.Log(c, tx, st.ID, u.ID, "auth.login_google", nil)
		}
		if !errors.Is(err, pgx.ErrNoRows) {
			return err
		}

		// 2. Cek berdasarkan email utama yang cocok (akun lama dengan email Gmail yang sama otomatis ditautkan).
		row = tx.QueryRow(c, `SELECT `+userCols+` FROM users WHERE lower(email)=$1`, gc.Email)
		err = scanUser(row, &u)
		if err == nil {
			row2 := tx.QueryRow(c, `UPDATE users SET google_sub=$2, google_email=$3 WHERE id=$1 RETURNING `+userCols, u.ID, gc.Sub, gc.Email)
			if err := scanUser(row2, &u); err != nil {
				return err
			}
			st, err = loadStore(c, tx, u.ID)
			if err != nil {
				return err
			}
			return audit.Log(c, tx, st.ID, u.ID, "auth.google_auto_linked", nil)
		}
		if !errors.Is(err, pgx.ErrNoRows) {
			return err
		}

		// 3. Pengguna baru: buat user tanpa password wajib + toko bawaan untuk onboarding.
		storeName := strings.TrimSpace(req.StoreName)
		if storeName == "" {
			storeName = defaultStoreName(gc.Name)
		} else if utf8.RuneCountInString(storeName) > 80 {
			storeName = string([]rune(storeName)[:80])
		}

		row = tx.QueryRow(c, `INSERT INTO users (email, name, google_sub, google_email) VALUES ($1,$2,$3,$4) RETURNING `+userCols,
			gc.Email, gc.Name, gc.Sub, gc.Email)
		if err := scanUser(row, &u); err != nil {
			return err
		}
		if err := tx.QueryRow(c, `INSERT INTO stores (owner_user_id, name, timezone) VALUES ($1,$2,$3)
			RETURNING id, name, timezone, buffer_percent, onboarding_done, created_at`,
			u.ID, storeName, req.Timezone).
			Scan(&st.ID, &st.Name, &st.Timezone, &st.BufferPercent, &st.OnboardingDone, &st.CreatedAt); err != nil {
			return err
		}
		if err := category.SeedDefaults(c, tx, st.ID); err != nil {
			return err
		}
		isNew = true
		return audit.Log(c, tx, st.ID, u.ID, "auth.register_google", nil)
	})
	if err != nil {
		httpx.Fail(c, err)
		return
	}

	resp, err := s.issue(c, u, st)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	status := http.StatusOK
	if isNew {
		status = http.StatusCreated
	}
	c.JSON(status, gin.H{
		"token":      resp.Token,
		"expires_at": resp.ExpiresAt,
		"user":       resp.User,
		"store":      resp.Store,
		"is_new":     isNew,
	})
}

// LinkGoogle menautkan akun Google ke pengguna yang sedang masuk (termasuk bila email utamanya non-Gmail).
func (s *Service) LinkGoogle(c *gin.Context) {
	t := tenant.From(c)
	var req googleLinkReq
	if err := httpx.BindJSON(c, &req); err != nil {
		httpx.Fail(c, err)
		return
	}
	gc, err := s.verifyGoogleToken(c.Request.Context(), req.IDToken)
	if err != nil {
		httpx.Fail(c, err)
		return
	}

	var u User
	err = pgx.BeginFunc(c, s.Pool, func(tx pgx.Tx) error {
		var ownerID string
		err := tx.QueryRow(c, `SELECT id FROM users WHERE google_sub=$1 AND id<>$2`, gc.Sub, t.UserID).Scan(&ownerID)
		if err == nil {
			return httpx.Validation("Akun Google ini sudah tertaut ke akun SajiTepat lain.",
				map[string]string{"google": fmt.Sprintf("Akun %s sudah dipakai akun lain.", gc.Email)})
		}
		if !errors.Is(err, pgx.ErrNoRows) {
			return err
		}
		row := tx.QueryRow(c, `UPDATE users SET google_sub=$2, google_email=$3 WHERE id=$1 RETURNING `+userCols, t.UserID, gc.Sub, gc.Email)
		if err := scanUser(row, &u); err != nil {
			return err
		}
		return audit.Log(c, tx, t.StoreID, t.UserID, "auth.google_linked", map[string]any{"google_email": gc.Email})
	})
	if err != nil {
		var pgErr *pgconn.PgError
		if errors.As(err, &pgErr) && pgErr.Code == "23505" {
			httpx.Fail(c, httpx.Validation("Akun Google ini sudah tertaut ke akun SajiTepat lain.", map[string]string{"google": "Akun Google sudah dipakai akun lain."}))
			return
		}
		httpx.Fail(c, err)
		return
	}
	c.JSON(http.StatusOK, u)
}

// UnlinkGoogle melepas tautan akun Google, hanya diizinkan bila pengguna sudah memiliki kata sandi.
func (s *Service) UnlinkGoogle(c *gin.Context) {
	t := tenant.From(c)
	var hasPass bool
	var hasGoogle bool
	if err := s.Pool.QueryRow(c, `SELECT password_hash IS NOT NULL, google_sub IS NOT NULL FROM users WHERE id=$1`, t.UserID).
		Scan(&hasPass, &hasGoogle); err != nil {
		httpx.Fail(c, err)
		return
	}
	if hasGoogle && !hasPass {
		httpx.Fail(c, httpx.Validation(
			"Buat kata sandi terlebih dahulu sebelum melepas akun Google agar Anda tetap bisa masuk.",
			map[string]string{"google": "Buat kata sandi terlebih dahulu sebelum melepas akun Google."},
		))
		return
	}
	var u User
	err := pgx.BeginFunc(c, s.Pool, func(tx pgx.Tx) error {
		row := tx.QueryRow(c, `UPDATE users SET google_sub=NULL, google_email=NULL WHERE id=$1 RETURNING `+userCols, t.UserID)
		if err := scanUser(row, &u); err != nil {
			return err
		}
		if hasGoogle {
			return audit.Log(c, tx, t.StoreID, t.UserID, "auth.google_unlinked", nil)
		}
		return nil
	})
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	c.JSON(http.StatusOK, u)
}
