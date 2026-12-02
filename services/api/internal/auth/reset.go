package auth

import (
	"errors"
	"net/http"
	"unicode/utf8"

	"github.com/gin-gonic/gin"
	"github.com/jackc/pgx/v5"
	"golang.org/x/crypto/bcrypt"

	"github.com/sajitepat/api/internal/audit"
	"github.com/sajitepat/api/internal/httpx"
)

// Lupa kata sandi, 3 langkah:
//  1. POST /auth/password/forgot         {email}                    → kirim OTP ke email terdaftar
//  2. POST /auth/password/forgot/verify  {email, otp}               → cek kode (belum dipakai) agar UI lanjut
//  3. POST /auth/password/reset          {email, otp, new_password} → ganti sandi, cabut semua sesi, masuk otomatis

type resetVerifyReq struct {
	Email string `json:"email"`
	OTP   string `json:"otp"`
}

type resetReq struct {
	Email       string `json:"email"`
	OTP         string `json:"otp"`
	NewPassword string `json:"new_password"`
}

// RequestResetOTP mengirim kode OTP reset kata sandi ke email yang sudah terdaftar.
func (s *Service) RequestResetOTP(c *gin.Context) {
	var req otpReq
	if err := httpx.BindJSON(c, &req); err != nil {
		httpx.Fail(c, err)
		return
	}
	email := normEmail(req.Email)
	if !validEmail(email) {
		httpx.Fail(c, httpx.Validation("Email tidak valid.", map[string]string{"email": "Email tidak valid."}))
		return
	}
	var exists bool
	if err := s.Pool.QueryRow(c, `SELECT EXISTS(SELECT 1 FROM users WHERE lower(email)=$1)`, email).Scan(&exists); err != nil {
		httpx.Fail(c, err)
		return
	}
	if !exists {
		httpx.Fail(c, httpx.Validation("Email belum terdaftar.", map[string]string{"email": "Email belum terdaftar. Silakan daftar terlebih dahulu."}))
		return
	}
	s.sendOTP(c, email, otpPurposeReset)
}

// VerifyResetOTP memeriksa kode OTP reset tanpa memakainya, supaya pengguna bisa lanjut ke form kata sandi baru.
func (s *Service) VerifyResetOTP(c *gin.Context) {
	var req resetVerifyReq
	if err := httpx.BindJSON(c, &req); err != nil {
		httpx.Fail(c, err)
		return
	}
	email := normEmail(req.Email)
	if _, err := s.checkOTP(c, email, otpPurposeReset, req.OTP); err != nil {
		if e := otpFieldError(err); e.Message != "" {
			httpx.Fail(c, e)
			return
		}
		httpx.Fail(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"valid": true})
}

// ResetPassword mengganti kata sandi memakai kode OTP dari email. Semua sesi lama dicabut,
// lalu pengguna langsung masuk dengan sesi baru.
func (s *Service) ResetPassword(c *gin.Context) {
	var req resetReq
	if err := httpx.BindJSON(c, &req); err != nil {
		httpx.Fail(c, err)
		return
	}
	email := normEmail(req.Email)
	if utf8.RuneCountInString(req.NewPassword) < 8 {
		httpx.Fail(c, httpx.Validation("Periksa kembali kata sandi.", map[string]string{"new_password": "Kata sandi baru minimal 8 karakter."}))
		return
	}
	if len(req.NewPassword) > 72 {
		httpx.Fail(c, httpx.Validation("Periksa kembali kata sandi.", map[string]string{"new_password": "Kata sandi baru maksimal 72 karakter."}))
		return
	}
	otpID, err := s.checkOTP(c, email, otpPurposeReset, req.OTP)
	if err != nil {
		if e := otpFieldError(err); e.Message != "" {
			httpx.Fail(c, e)
			return
		}
		httpx.Fail(c, err)
		return
	}
	hash, err := bcrypt.GenerateFromPassword([]byte(req.NewPassword), 12)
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
		if err := scanUser(tx.QueryRow(c, `UPDATE users SET password_hash=$1 WHERE lower(email)=$2 RETURNING `+userCols,
			string(hash), email), &u); err != nil {
			return err
		}
		// Kata sandi diganti karena lupa/bocor: keluarkan semua perangkat yang masih masuk.
		if _, err := tx.Exec(c, `UPDATE sessions SET revoked_at=now() WHERE user_id=$1 AND revoked_at IS NULL`, u.ID); err != nil {
			return err
		}
		if st, err = loadStore(c, tx, u.ID); err != nil {
			return err
		}
		return audit.Log(c, tx, st.ID, u.ID, "auth.password_reset", nil)
	})
	if err != nil {
		if errors.Is(err, errOTPNotFound) {
			httpx.Fail(c, otpFieldError(err))
			return
		}
		if errors.Is(err, pgx.ErrNoRows) {
			httpx.Fail(c, httpx.Validation("Email belum terdaftar.", map[string]string{"email": "Email belum terdaftar."}))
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
	c.JSON(http.StatusOK, resp)
}
