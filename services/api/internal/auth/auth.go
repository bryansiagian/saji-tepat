// Package auth: registrasi, login, logout, sesi JWT, dan middleware tenant.
package auth

import (
	"context"
	"errors"
	"net/http"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/gin-gonic/gin"
	"github.com/golang-jwt/jwt/v5"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"
	"golang.org/x/crypto/bcrypt"

	"github.com/sajitepat/api/internal/audit"
	"github.com/sajitepat/api/internal/category"
	"github.com/sajitepat/api/internal/httpx"
	"github.com/sajitepat/api/internal/mailer"
	"github.com/sajitepat/api/internal/media"
	"github.com/sajitepat/api/internal/tenant"
)

type Service struct {
	Pool     *pgxpool.Pool
	Secret   []byte
	TokenTTL time.Duration
	// Mailer mengirim kode OTP; nil = hanya dicetak ke log (development).
	Mailer         mailer.Sender
	OTPTTL         time.Duration
	GoogleClientID string
	VerifyGoogle   GoogleVerifier
}

type User struct {
	ID          string    `json:"id"`
	Email       string    `json:"email"`
	Name        string    `json:"name"`
	HasPassword bool      `json:"has_password"`
	GoogleEmail *string   `json:"google_email"`
	CreatedAt   time.Time `json:"created_at"`
}

const userCols = `id, email, name, (password_hash IS NOT NULL), google_email, created_at`

func scanUser(row pgx.Row, u *User) error {
	return row.Scan(&u.ID, &u.Email, &u.Name, &u.HasPassword, &u.GoogleEmail, &u.CreatedAt)
}

type StoreRow interface {
	QueryRow(ctx context.Context, sql string, args ...any) pgx.Row
}

func loadStore(ctx context.Context, q StoreRow, userID string) (Store, error) {
	var st Store
	var photo *string
	err := q.QueryRow(ctx, `SELECT id, name, timezone, buffer_percent, onboarding_done, show_revenue, created_at, photo
		FROM stores WHERE owner_user_id=$1`, userID).
		Scan(&st.ID, &st.Name, &st.Timezone, &st.BufferPercent, &st.OnboardingDone, &st.ShowRevenue, &st.CreatedAt, &photo)
	st.PhotoURL = media.URL(photo)
	return st, err
}

type Store struct {
	ID             string    `json:"id"`
	Name           string    `json:"name"`
	Timezone       string    `json:"timezone"`
	BufferPercent  int       `json:"buffer_percent"`
	OnboardingDone bool      `json:"onboarding_done"`
	ShowRevenue    bool      `json:"show_revenue"`
	PhotoURL       *string   `json:"photo_url"`
	CreatedAt      time.Time `json:"created_at"`
}

type AuthResponse struct {
	Token     string    `json:"token"`
	ExpiresAt time.Time `json:"expires_at"`
	User      User      `json:"user"`
	Store     Store     `json:"store"`
}

type registerReq struct {
	Name      string `json:"name"`
	Email     string `json:"email"`
	Password  string `json:"password"`
	StoreName string `json:"store_name"`
	Timezone  string `json:"timezone"`
	// OTP 6 digit yang dikirim ke email lewat POST /auth/register/otp.
	OTP string `json:"otp"`
}

type loginReq struct {
	Email    string `json:"email"`
	Password string `json:"password"`
}

func (s *Service) Register(c *gin.Context) {
	var req registerReq
	if err := httpx.BindJSON(c, &req); err != nil {
		httpx.Fail(c, err)
		return
	}
	req.Name = strings.TrimSpace(req.Name)
	req.Email = normEmail(req.Email)
	req.StoreName = strings.TrimSpace(req.StoreName)
	if req.Timezone == "" {
		req.Timezone = "Asia/Jakarta"
	}
	fields := map[string]string{}
	if req.Name == "" {
		fields["name"] = "Nama wajib diisi."
	}
	if !validEmail(req.Email) {
		fields["email"] = "Email tidak valid."
	}
	if utf8.RuneCountInString(req.Password) < 8 {
		fields["password"] = "Kata sandi minimal 8 karakter."
	} else if len(req.Password) > 72 {
		fields["password"] = "Kata sandi maksimal 72 karakter."
	}
	if req.StoreName == "" {
		fields["store_name"] = "Nama usaha wajib diisi."
	}
	if _, err := time.LoadLocation(req.Timezone); err != nil {
		fields["timezone"] = "Zona waktu tidak dikenal."
	}
	if len(fields) > 0 {
		httpx.Fail(c, httpx.Validation("Periksa kembali data pendaftaran.", fields))
		return
	}
	// Email wajib terverifikasi lewat kode OTP.
	otpID, err := s.checkOTP(c, req.Email, otpPurposeRegister, req.OTP)
	if err != nil {
		if e := otpFieldError(err); e.Message != "" {
			httpx.Fail(c, e)
			return
		}
		httpx.Fail(c, err)
		return
	}
	hash, err := bcrypt.GenerateFromPassword([]byte(req.Password), 12)
	if err != nil {
		httpx.Fail(c, err)
		return
	}

	var u User
	var st Store
	err = pgx.BeginFunc(c, s.Pool, func(tx pgx.Tx) error {
		// Tandai OTP terpakai; gagal bila sudah dipakai permintaan lain secara bersamaan.
		tag, err := tx.Exec(c, `UPDATE email_otps SET consumed_at=now() WHERE id=$1 AND consumed_at IS NULL`, otpID)
		if err != nil {
			return err
		}
		if tag.RowsAffected() == 0 {
			return errOTPNotFound
		}
		if err := scanUser(tx.QueryRow(c, `INSERT INTO users (email, name, password_hash) VALUES ($1,$2,$3)
			RETURNING `+userCols, req.Email, req.Name, string(hash)), &u); err != nil {
			return err
		}
		if err := tx.QueryRow(c, `INSERT INTO stores (owner_user_id, name, timezone) VALUES ($1,$2,$3)
			RETURNING id, name, timezone, buffer_percent, onboarding_done, show_revenue, created_at`, u.ID, req.StoreName, req.Timezone).
			Scan(&st.ID, &st.Name, &st.Timezone, &st.BufferPercent, &st.OnboardingDone, &st.ShowRevenue, &st.CreatedAt); err != nil {
			return err
		}
		if err := category.SeedDefaults(c, tx, st.ID); err != nil {
			return err
		}
		return audit.Log(c, tx, st.ID, u.ID, "auth.register", nil)
	})
	if err != nil {
		if errors.Is(err, errOTPNotFound) {
			httpx.Fail(c, otpFieldError(err))
			return
		}
		var pgErr *pgconn.PgError
		if errors.As(err, &pgErr) && pgErr.Code == "23505" {
			httpx.Fail(c, httpx.Validation("Email sudah terdaftar.", map[string]string{"email": "Email sudah terdaftar. Silakan masuk."}))
			return
		}
		httpx.Fail(c, err)
		return
	}
	resp, err := s.issue(c, u, st)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	c.JSON(http.StatusCreated, resp)
}

func (s *Service) Login(c *gin.Context) {
	var req loginReq
	if err := httpx.BindJSON(c, &req); err != nil {
		httpx.Fail(c, err)
		return
	}
	email := strings.ToLower(strings.TrimSpace(req.Email))
	var u User
	var hash *string
	err := s.Pool.QueryRow(c, `SELECT `+userCols+`, password_hash FROM users WHERE lower(email)=$1`, email).
		Scan(&u.ID, &u.Email, &u.Name, &u.HasPassword, &u.GoogleEmail, &u.CreatedAt, &hash)
	if errors.Is(err, pgx.ErrNoRows) {
		// Tetap jalankan bcrypt agar waktu respons tidak membocorkan keberadaan email.
		_ = bcrypt.CompareHashAndPassword(dummyHash, []byte(req.Password))
		httpx.Fail(c, httpx.Unauthorized("Email atau kata sandi salah."))
		return
	}
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	if hash == nil || bcrypt.CompareHashAndPassword([]byte(*hash), []byte(req.Password)) != nil {
		if hash == nil {
			_ = bcrypt.CompareHashAndPassword(dummyHash, []byte(req.Password))
		}
		httpx.Fail(c, httpx.Unauthorized("Email atau kata sandi salah."))
		return
	}
	st, err := s.storeOf(c, u.ID)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	resp, err := s.issue(c, u, st)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	_ = audit.Log(c, s.Pool, st.ID, u.ID, "auth.login", nil)
	c.JSON(http.StatusOK, resp)
}

type passwordReq struct {
	CurrentPassword string `json:"current_password"`
	NewPassword     string `json:"new_password"`
}

// ChangePassword mengganti kata sandi pengguna yang sedang masuk.
// Kata sandi lama wajib benar; sesi lain milik pengguna dicabut, sesi saat ini tetap aktif.
func (s *Service) ChangePassword(c *gin.Context) {
	t := tenant.From(c)
	var req passwordReq
	if err := httpx.BindJSON(c, &req); err != nil {
		httpx.Fail(c, err)
		return
	}
	fields := map[string]string{}
	if utf8.RuneCountInString(req.NewPassword) < 8 {
		fields["new_password"] = "Kata sandi baru minimal 8 karakter."
	} else if len(req.NewPassword) > 72 {
		fields["new_password"] = "Kata sandi baru maksimal 72 karakter."
	}
	var hash *string
	if err := s.Pool.QueryRow(c, `SELECT password_hash FROM users WHERE id=$1`, t.UserID).Scan(&hash); err != nil {
		httpx.Fail(c, err)
		return
	}
	if hash != nil {
		if _, hasNewErr := fields["new_password"]; !hasNewErr && req.NewPassword == req.CurrentPassword {
			fields["new_password"] = "Kata sandi baru harus berbeda dari yang lama."
		}
		if bcrypt.CompareHashAndPassword([]byte(*hash), []byte(req.CurrentPassword)) != nil {
			fields["current_password"] = "Kata sandi saat ini salah."
		}
	}
	if len(fields) > 0 {
		httpx.Fail(c, httpx.Validation("Periksa kembali kata sandi.", fields))
		return
	}
	newHash, err := bcrypt.GenerateFromPassword([]byte(req.NewPassword), 12)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	err = pgx.BeginFunc(c, s.Pool, func(tx pgx.Tx) error {
		if _, err := tx.Exec(c, `UPDATE users SET password_hash=$1 WHERE id=$2`, string(newHash), t.UserID); err != nil {
			return err
		}
		if _, err := tx.Exec(c, `UPDATE sessions SET revoked_at=now() WHERE user_id=$1 AND id<>$2 AND revoked_at IS NULL`, t.UserID, t.SessionID); err != nil {
			return err
		}
		return audit.Log(c, tx, t.StoreID, t.UserID, "auth.password_changed", nil)
	})
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	c.Status(http.StatusNoContent)
}

func (s *Service) Logout(c *gin.Context) {
	t := tenant.From(c)
	if _, err := s.Pool.Exec(c, `UPDATE sessions SET revoked_at=now() WHERE id=$1 AND revoked_at IS NULL`, t.SessionID); err != nil {
		httpx.Fail(c, err)
		return
	}
	c.Status(http.StatusNoContent)
}

func (s *Service) Me(c *gin.Context) {
	t := tenant.From(c)
	var u User
	if err := scanUser(s.Pool.QueryRow(c, `SELECT `+userCols+` FROM users WHERE id=$1`, t.UserID), &u); err != nil {
		httpx.Fail(c, err)
		return
	}
	st, err := s.storeOf(c, u.ID)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"user": u, "store": st})
}

type mePatchReq struct {
	Name *string `json:"name"`
}

// UpdateMe memperbarui nama pemilik akun yang sedang masuk.
func (s *Service) UpdateMe(c *gin.Context) {
	t := tenant.From(c)
	var req mePatchReq
	if err := httpx.BindJSON(c, &req); err != nil {
		httpx.Fail(c, err)
		return
	}
	fields := map[string]string{}
	if req.Name != nil {
		n := strings.TrimSpace(*req.Name)
		req.Name = &n
		if n == "" {
			fields["name"] = "Nama wajib diisi."
		} else if utf8.RuneCountInString(n) > 80 {
			fields["name"] = "Nama maksimal 80 karakter."
		}
	}
	if len(fields) > 0 {
		httpx.Fail(c, httpx.Validation("Periksa kembali profil Anda.", fields))
		return
	}
	var u User
	if err := scanUser(s.Pool.QueryRow(c, `UPDATE users SET name = COALESCE($2, name) WHERE id=$1
		RETURNING `+userCols, t.UserID, req.Name), &u); err != nil {
		httpx.Fail(c, err)
		return
	}
	if req.Name != nil {
		_ = audit.Log(c, s.Pool, t.StoreID, t.UserID, "user.update", nil)
	}
	c.JSON(http.StatusOK, u)
}

func (s *Service) storeOf(c *gin.Context, userID string) (Store, error) {
	return loadStore(c, s.Pool, userID)
}

// dummyHash dipakai untuk menyamakan waktu respons login saat email tidak ditemukan.
var dummyHash, _ = bcrypt.GenerateFromPassword([]byte("sajitepat-dummy-password"), 12)

type claims struct {
	jwt.RegisteredClaims
}

func (s *Service) issue(c *gin.Context, u User, st Store) (AuthResponse, error) {
	exp := time.Now().Add(s.TokenTTL)
	var sid string
	if err := s.Pool.QueryRow(c, `INSERT INTO sessions (user_id, expires_at) VALUES ($1,$2) RETURNING id`, u.ID, exp).Scan(&sid); err != nil {
		return AuthResponse{}, err
	}
	tok := jwt.NewWithClaims(jwt.SigningMethodHS256, claims{jwt.RegisteredClaims{
		Subject:   u.ID,
		ID:        sid,
		IssuedAt:  jwt.NewNumericDate(time.Now()),
		ExpiresAt: jwt.NewNumericDate(exp),
		Issuer:    "sajitepat",
	}})
	signed, err := tok.SignedString(s.Secret)
	if err != nil {
		return AuthResponse{}, err
	}
	return AuthResponse{Token: signed, ExpiresAt: exp, User: u, Store: st}, nil
}

// Middleware memverifikasi token, sesi aktif, dan memuat toko milik user (isolasi tenant di server).
func (s *Service) Middleware() gin.HandlerFunc {
	return func(c *gin.Context) {
		h := c.GetHeader("Authorization")
		raw, ok := strings.CutPrefix(h, "Bearer ")
		if !ok || raw == "" {
			httpx.Fail(c, httpx.Unauthorized("Silakan masuk terlebih dahulu."))
			return
		}
		var cl claims
		_, err := jwt.ParseWithClaims(raw, &cl, func(t *jwt.Token) (any, error) { return s.Secret, nil },
			jwt.WithValidMethods([]string{"HS256"}), jwt.WithIssuer("sajitepat"), jwt.WithExpirationRequired())
		if err != nil {
			httpx.Fail(c, httpx.Unauthorized("Sesi tidak valid atau kedaluwarsa. Silakan masuk kembali."))
			return
		}
		var t tenant.Tenant
		err = s.Pool.QueryRow(c, `SELECT s.user_id, s.id, st.id, st.timezone
			FROM sessions s JOIN stores st ON st.owner_user_id = s.user_id
			WHERE s.id=$1 AND s.user_id=$2 AND s.revoked_at IS NULL AND s.expires_at > now()`, cl.ID, cl.Subject).
			Scan(&t.UserID, &t.SessionID, &t.StoreID, &t.StoreTZ)
		if errors.Is(err, pgx.ErrNoRows) {
			httpx.Fail(c, httpx.Unauthorized("Sesi sudah berakhir. Silakan masuk kembali."))
			return
		}
		if err != nil {
			httpx.Fail(c, err)
			return
		}
		tenant.Set(c, t)
		c.Next()
	}
}
