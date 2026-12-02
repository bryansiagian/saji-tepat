package auth

import (
	"context"
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"html"
	"log/slog"
	"math/big"
	"net/http"
	"net/mail"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/jackc/pgx/v5"

	"github.com/sajitepat/api/internal/httpx"
	"github.com/sajitepat/api/internal/mailer"
)

const (
	otpPurposeRegister = "register"
	otpPurposeReset    = "reset_password"
	otpMaxAttempts     = 5
	otpResendAfter     = 60 * time.Second
	otpMaxPerHour      = 5
)

func (s *Service) otpTTL() time.Duration {
	if s.OTPTTL > 0 {
		return s.OTPTTL
	}
	return 10 * time.Minute
}

func normEmail(e string) string { return strings.ToLower(strings.TrimSpace(e)) }

func validEmail(e string) bool {
	a, err := mail.ParseAddress(e)
	return err == nil && a.Address == e && strings.Contains(e, "@")
}

// hashOTP mengikat kode ke email & tujuan, memakai secret server (HMAC-SHA256).
func (s *Service) hashOTP(email, purpose, code string) string {
	m := hmac.New(sha256.New, s.Secret)
	m.Write([]byte("otp|" + purpose + "|" + email + "|" + code))
	return hex.EncodeToString(m.Sum(nil))
}

func newCode() (string, error) {
	n, err := rand.Int(rand.Reader, big.NewInt(1_000_000))
	if err != nil {
		return "", err
	}
	return fmt.Sprintf("%06d", n.Int64()), nil
}

type otpReq struct {
	Email string `json:"email"`
}

// RequestRegisterOTP mengirim kode 6 digit ke email calon pengguna.
func (s *Service) RequestRegisterOTP(c *gin.Context) {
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
	if exists {
		httpx.Fail(c, httpx.Validation("Email sudah terdaftar.", map[string]string{"email": "Email sudah terdaftar. Silakan masuk."}))
		return
	}
	s.sendOTP(c, email, otpPurposeRegister)
}

// sendOTP membuat kode baru untuk email & tujuan tertentu (dengan jeda kirim ulang dan batas per jam),
// lalu mengirimkannya lewat email.
func (s *Service) sendOTP(c *gin.Context, email, purpose string) {
	var lastAt *time.Time
	var lastHour int
	if err := s.Pool.QueryRow(c, `SELECT max(created_at), count(*) FILTER (WHERE created_at > now() - interval '1 hour')
		FROM email_otps WHERE lower(email)=$1 AND purpose=$2`, email, purpose).Scan(&lastAt, &lastHour); err != nil {
		httpx.Fail(c, err)
		return
	}
	if lastAt != nil {
		if wait := otpResendAfter - time.Since(*lastAt); wait > 0 {
			httpx.Fail(c, httpx.TooMany(fmt.Sprintf("Tunggu %d detik sebelum meminta kode baru.", int(wait.Seconds())+1)))
			return
		}
	}
	if lastHour >= otpMaxPerHour {
		httpx.Fail(c, httpx.TooMany("Terlalu banyak permintaan kode untuk email ini. Coba lagi dalam 1 jam."))
		return
	}

	code, err := newCode()
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	expires := time.Now().Add(s.otpTTL())
	var id string
	err = pgx.BeginFunc(c, s.Pool, func(tx pgx.Tx) error {
		// Kode lama tidak berlaku lagi begitu kode baru dibuat.
		if _, err := tx.Exec(c, `UPDATE email_otps SET consumed_at=now()
			WHERE lower(email)=$1 AND purpose=$2 AND consumed_at IS NULL`, email, purpose); err != nil {
			return err
		}
		return tx.QueryRow(c, `INSERT INTO email_otps (email, purpose, code_hash, expires_at) VALUES ($1,$2,$3,$4) RETURNING id`,
			email, purpose, s.hashOTP(email, purpose, code), expires).Scan(&id)
	})
	if err != nil {
		httpx.Fail(c, err)
		return
	}

	ctx, cancel := context.WithTimeout(c, 25*time.Second)
	defer cancel()
	if err := s.mailer().Send(ctx, otpMessage(email, purpose, code, s.otpTTL())); err != nil {
		slog.Error("gagal mengirim email OTP", "err", err)
		_, _ = s.Pool.Exec(context.Background(), `DELETE FROM email_otps WHERE id=$1`, id)
		httpx.Fail(c, httpx.Unavailable("EMAIL_SEND_FAILED", "Kode OTP gagal dikirim. Periksa alamat email atau coba lagi sebentar lagi."))
		return
	}
	c.JSON(http.StatusOK, gin.H{
		"email":                email,
		"expires_at":           expires,
		"resend_after_seconds": int(otpResendAfter.Seconds()),
	})
}

var (
	errOTPMissing  = errors.New("otp missing")
	errOTPWrong    = errors.New("otp wrong")
	errOTPTooMany  = errors.New("otp too many attempts")
	errOTPNotFound = errors.New("otp not found")
)

// checkOTP memeriksa kode terbaru (tanpa menandainya terpakai). Salah ketik menambah hitungan percobaan.
func (s *Service) checkOTP(ctx context.Context, email, purpose, code string) (string, error) {
	code = strings.TrimSpace(code)
	if code == "" {
		return "", errOTPMissing
	}
	var id, hash string
	var attempts int
	err := s.Pool.QueryRow(ctx, `SELECT id, code_hash, attempts FROM email_otps
		WHERE lower(email)=$1 AND purpose=$2 AND consumed_at IS NULL AND expires_at > now()
		ORDER BY created_at DESC LIMIT 1`, email, purpose).Scan(&id, &hash, &attempts)
	if errors.Is(err, pgx.ErrNoRows) {
		return "", errOTPNotFound
	}
	if err != nil {
		return "", err
	}
	if attempts >= otpMaxAttempts {
		return "", errOTPTooMany
	}
	if !hmac.Equal([]byte(hash), []byte(s.hashOTP(email, purpose, code))) {
		_, _ = s.Pool.Exec(ctx, `UPDATE email_otps SET attempts = attempts + 1 WHERE id=$1`, id)
		if attempts+1 >= otpMaxAttempts {
			return "", errOTPTooMany
		}
		return "", errOTPWrong
	}
	return id, nil
}

func otpFieldError(err error) *httpx.Error {
	msg := map[error]string{
		errOTPMissing:  "Masukkan kode OTP dari email.",
		errOTPWrong:    "Kode OTP salah.",
		errOTPTooMany:  "Terlalu banyak percobaan salah. Minta kode baru.",
		errOTPNotFound: "Kode OTP kedaluwarsa atau belum diminta. Minta kode baru.",
	}[err]
	return httpx.Validation(msg, map[string]string{"otp": msg})
}

func (s *Service) mailer() mailer.Sender {
	if s.Mailer == nil {
		return mailer.Log{}
	}
	return s.Mailer
}

// noAutoLink menyisipkan karakter lebar-nol agar Gmail tidak mengubah alamat email
// di badan pesan menjadi tautan biru bergaris bawah.
func noAutoLink(email string) string {
	e := html.EscapeString(email)
	e = strings.ReplaceAll(e, "@", "&#8203;@&#8203;")
	return strings.ReplaceAll(e, ".", "&#8203;.")
}

func otpMessage(email, purpose, code string, ttl time.Duration) mailer.Message {
	mins := int(ttl.Minutes())
	title := "Verifikasi email kamu"
	intro := "Terima kasih sudah mendaftar di SajiTepat. Masukkan kode berikut di aplikasi untuk memverifikasi email"
	ignore := "Tidak merasa mendaftar di SajiTepat? Abaikan saja email ini, akun tidak akan dibuat."
	subject := "Kode verifikasi SajiTepat"
	if purpose == otpPurposeReset {
		title = "Atur ulang kata sandi"
		intro = "Ada permintaan untuk mengatur ulang kata sandi akun"
		ignore = "Tidak meminta atur ulang kata sandi? Abaikan saja email ini. Kata sandimu tetap aman dan tidak berubah."
		subject = "Kode atur ulang kata sandi SajiTepat"
	}
	// Kode tetap tampil di pratinjau kotak masuk (preheader), tidak perlu ditaruh di judul.
	preheader := fmt.Sprintf("Kode kamu %s, berlaku %d menit.", code, mins)

	text := fmt.Sprintf("SajiTepat - %s\n\n%s %s.\n\nKode kamu: %s\n\nKode berlaku %d menit. Jangan berikan kode ini kepada siapa pun, termasuk yang mengaku dari SajiTepat.\n\n%s\n\n--\nEmail ini dikirim otomatis oleh SajiTepat. Mohon tidak membalas email ini.",
		title, intro, email, code, mins, ignore)

	htmlBody := fmt.Sprintf(`<!doctype html>
<html lang="id"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="color-scheme" content="light"><title>%[1]s</title></head>
<body style="margin:0;padding:0;background:#f6f3ec;font-family:Arial,Helvetica,sans-serif;color:#1d2a22;-webkit-text-size-adjust:100%%">
<div style="display:none;max-height:0;overflow:hidden;opacity:0;color:#f6f3ec">%[2]s</div>
<table role="presentation" width="100%%" cellpadding="0" cellspacing="0" style="background:#f6f3ec"><tr><td align="center" style="padding:32px 16px">
<table role="presentation" width="100%%" cellpadding="0" cellspacing="0" style="max-width:480px">
<tr><td style="padding:0 4px 16px"><table role="presentation" cellpadding="0" cellspacing="0"><tr><td valign="middle" style="padding-right:10px"><img src="https://sajitepat.web.id/logo.png" width="32" height="32" alt="" style="display:block;border:0;outline:none;text-decoration:none;width:32px;height:32px"></td><td valign="middle" style="font-size:22px;font-weight:700;letter-spacing:-0.3px;line-height:1"><span style="color:#0f5135">Saji</span><span style="color:#e8743b">Tepat</span></td></tr></table></td></tr>
<tr><td style="background:#ffffff;border:1px solid #e7e1d4;border-radius:18px;overflow:hidden">
<table role="presentation" width="100%%" cellpadding="0" cellspacing="0">
<tr><td style="height:6px;background:#0f5135;font-size:0;line-height:0">&nbsp;</td></tr>
<tr><td style="padding:30px 32px 0">
<h1 style="margin:0;font-size:22px;line-height:1.3;color:#1d2a22">%[1]s</h1>
<p style="margin:12px 0 0;font-size:15px;line-height:1.6;color:#3d4a42">%[3]s <b style="color:#1d2a22">%[4]s</b>.</p>
</td></tr>
<tr><td align="center" style="padding:24px 32px">
<table role="presentation" width="100%%" cellpadding="0" cellspacing="0" style="background:#eef6f1;border:1px solid #cfe5d8;border-radius:14px"><tr><td align="center" style="padding:18px 12px">
<div style="font-size:12px;font-weight:700;letter-spacing:1.5px;text-transform:uppercase;color:#4f6b5a">Kode kamu</div>
<div style="padding-top:8px;font-family:'Courier New',Courier,monospace;font-size:36px;font-weight:700;letter-spacing:12px;padding-left:12px;color:#0f5135">%[5]s</div>
<div style="padding-top:8px;font-size:13px;color:#4f6b5a">Berlaku %[6]d menit</div>
</td></tr></table>
</td></tr>
<tr><td style="padding:0 32px">
<table role="presentation" width="100%%" cellpadding="0" cellspacing="0" style="background:#fff6ec;border-radius:12px"><tr><td style="padding:14px 16px;font-size:13px;line-height:1.55;color:#7a4a1f">
<b>Jaga kerahasiaan kode ini.</b> Jangan berikan kepada siapa pun, termasuk yang mengaku dari SajiTepat.
</td></tr></table>
</td></tr>
<tr><td style="padding:18px 32px 30px;font-size:13px;line-height:1.6;color:#5b6b61">%[7]s</td></tr>
</table>
</td></tr>
<tr><td align="center" style="padding:20px 16px 0;font-size:12px;line-height:1.6;color:#8a948d">
Masak secukupnya, laku semuanya.<br>Email ini dikirim otomatis oleh SajiTepat. Mohon tidak membalas email ini.
</td></tr>
</table>
</td></tr></table>
</body></html>`,
		html.EscapeString(title), html.EscapeString(preheader), html.EscapeString(intro), noAutoLink(email), code, mins, html.EscapeString(ignore))
	return mailer.Message{To: email, Subject: subject, Text: text, HTML: htmlBody}
}
