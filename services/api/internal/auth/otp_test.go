package auth

import (
	"os"
	"strings"
	"testing"
	"time"
)

func TestOTPMessage(t *testing.T) {
	for _, purpose := range []string{otpPurposeRegister, otpPurposeReset} {
		m := otpMessage("pemilik@usaha.id", purpose, "986007", 10*time.Minute)
		if strings.Contains(m.Subject, "986007") {
			t.Errorf("%s: kode tidak boleh ada di judul email: %q", purpose, m.Subject)
		}
		if !strings.Contains(m.HTML, ">986007<") || !strings.Contains(m.Text, "986007") {
			t.Errorf("%s: kode tidak tampil di isi email", purpose)
		}
		if strings.Contains(m.HTML, "pemilik@usaha.id") {
			t.Errorf("%s: email di badan HTML harus dipecah agar tidak jadi tautan", purpose)
		}
		if !strings.Contains(m.HTML, "Berlaku 10 menit") {
			t.Errorf("%s: masa berlaku hilang", purpose)
		}
		if !strings.Contains(m.HTML, "https://sajitepat.web.id/logo.png") {
			t.Errorf("%s: logo SajiTepat hilang dari header email", purpose)
		}
		// Simpan pratinjau bila diminta: SAJI_EMAIL_PREVIEW=<folder> go test ./internal/auth
		if dir := os.Getenv("SAJI_EMAIL_PREVIEW"); dir != "" {
			_ = os.WriteFile(dir+"/email_"+purpose+".html", []byte(m.HTML), 0o644)
		}
	}
}
