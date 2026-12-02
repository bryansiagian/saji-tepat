package mailer

import (
	"io"
	"net/mail"
	"strings"
	"testing"
)

func TestBuildHeadersAndBody(t *testing.T) {
	raw := build("sajitepat@gmail.com", "SajiTepat", Message{
		To: "a@b.id", Subject: "Kode verifikasi SajiTepat", Text: "Halo\nKode: 123456", HTML: "<p>Kode <b>123456</b> — berlaku 10 menit</p>",
	})
	msg, err := mail.ReadMessage(strings.NewReader(string(raw)))
	if err != nil {
		t.Fatal(err)
	}
	id := msg.Header.Get("Message-ID")
	if !strings.HasPrefix(id, "<") || !strings.HasSuffix(id, "@gmail.com>") {
		t.Fatalf("Message-ID tidak valid: %q", id)
	}
	if msg.Header.Get("Auto-Submitted") != "auto-generated" {
		t.Fatal("Auto-Submitted hilang")
	}
	if from := msg.Header.Get("From"); from != `"SajiTepat" <sajitepat@gmail.com>` {
		t.Fatalf("From: %q", from)
	}
	body, _ := io.ReadAll(msg.Body)
	s := string(body)
	if !strings.Contains(s, "Content-Transfer-Encoding: quoted-printable") || strings.Contains(s, "base64") {
		t.Fatal("bagian harus quoted-printable")
	}
	for _, line := range strings.Split(s, "\r\n") {
		if len(line) > 78 {
			t.Fatalf("baris terlalu panjang (%d): %q", len(line), line)
		}
	}
}
