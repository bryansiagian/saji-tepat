// Package mailer mengirim email transaksional (mis. kode OTP) lewat SMTP, misalnya Gmail.
package mailer

import (
	"context"
	"crypto/rand"
	"crypto/tls"
	"encoding/hex"
	"fmt"
	"log/slog"
	"mime"
	"mime/quotedprintable"
	"net"
	"net/mail"
	"net/smtp"
	"strings"
	"time"
)

// Message adalah email sederhana dengan versi teks dan HTML.
type Message struct {
	To      string
	Subject string
	Text    string
	HTML    string
}

// Sender mengirim satu email.
type Sender interface {
	Send(ctx context.Context, m Message) error
}

// SMTP mengirim lewat server SMTP dengan STARTTLS (port 587) atau TLS langsung (port 465).
// Untuk Gmail: Host smtp.gmail.com, Port 587, Username = alamat Gmail, Password = App Password.
type SMTP struct {
	Host, Port         string
	Username, Password string
	From, FromName     string
	Timeout            time.Duration
}

func (s *SMTP) Send(ctx context.Context, m Message) error {
	timeout := s.Timeout
	if timeout == 0 {
		timeout = 20 * time.Second
	}
	if dl, ok := ctx.Deadline(); ok {
		timeout = min(timeout, time.Until(dl))
	}
	addr := net.JoinHostPort(s.Host, s.Port)
	tlsCfg := &tls.Config{ServerName: s.Host, MinVersion: tls.VersionTLS12}
	dialer := &net.Dialer{Timeout: timeout}

	var conn net.Conn
	var err error
	if s.Port == "465" {
		conn, err = tls.DialWithDialer(dialer, "tcp", addr, tlsCfg)
	} else {
		conn, err = dialer.DialContext(ctx, "tcp", addr)
	}
	if err != nil {
		return fmt.Errorf("koneksi SMTP: %w", err)
	}
	_ = conn.SetDeadline(time.Now().Add(timeout))
	c, err := smtp.NewClient(conn, s.Host)
	if err != nil {
		conn.Close()
		return fmt.Errorf("klien SMTP: %w", err)
	}
	defer c.Close()
	if s.Port != "465" {
		if ok, _ := c.Extension("STARTTLS"); !ok {
			return fmt.Errorf("server SMTP tidak mendukung STARTTLS")
		}
		if err := c.StartTLS(tlsCfg); err != nil {
			return fmt.Errorf("STARTTLS: %w", err)
		}
	}
	if s.Username != "" {
		if err := c.Auth(smtp.PlainAuth("", s.Username, s.Password, s.Host)); err != nil {
			return fmt.Errorf("login SMTP gagal (cek SMTP_USERNAME & App Password): %w", err)
		}
	}
	from := s.From
	if from == "" {
		from = s.Username
	}
	if err := c.Mail(from); err != nil {
		return err
	}
	if err := c.Rcpt(m.To); err != nil {
		return fmt.Errorf("penerima ditolak: %w", err)
	}
	w, err := c.Data()
	if err != nil {
		return err
	}
	if _, err := w.Write(build(from, s.FromName, m)); err != nil {
		return err
	}
	if err := w.Close(); err != nil {
		return err
	}
	return c.Quit()
}

// randID menghasilkan token acak heksadesimal untuk Message-ID & batas MIME.
func randID() string {
	var b [12]byte
	_, _ = rand.Read(b[:])
	return hex.EncodeToString(b[:])
}

// build menyusun pesan MIME multipart/alternative (teks + HTML) dengan header lengkap
// (Message-ID, Date, Auto-Submitted) agar tidak dicurigai filter spam.
func build(from, fromName string, m Message) []byte {
	id := randID()
	boundary := "sajitepat-" + id
	domain := "sajitepat.local"
	if i := strings.LastIndexByte(from, '@'); i >= 0 {
		domain = from[i+1:]
	}
	var b strings.Builder
	sender := (&mail.Address{Name: fromName, Address: from}).String()
	b.WriteString("From: " + sender + "\r\n")
	b.WriteString("To: " + m.To + "\r\n")
	b.WriteString("Subject: " + mime.QEncoding.Encode("utf-8", m.Subject) + "\r\n")
	b.WriteString("Date: " + time.Now().Format(time.RFC1123Z) + "\r\n")
	b.WriteString("Message-ID: <" + id + "@" + domain + ">\r\n")
	// Menandai email transaksional otomatis (bukan promosi) dan mencegah balasan otomatis.
	b.WriteString("Auto-Submitted: auto-generated\r\n")
	b.WriteString("X-Auto-Response-Suppress: All\r\n")
	b.WriteString("MIME-Version: 1.0\r\n")
	b.WriteString(`Content-Type: multipart/alternative; boundary="` + boundary + `"` + "\r\n\r\n")
	part := func(ctype, body string) {
		b.WriteString("--" + boundary + "\r\n")
		b.WriteString("Content-Type: " + ctype + "; charset=utf-8\r\n")
		b.WriteString("Content-Transfer-Encoding: quoted-printable\r\n\r\n")
		var qp strings.Builder
		w := quotedprintable.NewWriter(&qp)
		_, _ = w.Write([]byte(strings.ReplaceAll(body, "\n", "\r\n")))
		_ = w.Close()
		b.WriteString(qp.String() + "\r\n")
	}
	part("text/plain", m.Text)
	if m.HTML != "" {
		part("text/html", m.HTML)
	}
	b.WriteString("--" + boundary + "--\r\n")
	return []byte(b.String())
}

// Log hanya mencetak email ke log server. Dipakai saat development bila SMTP belum diatur.
type Log struct{}

func (Log) Send(_ context.Context, m Message) error {
	slog.Warn("SMTP belum diatur — email TIDAK dikirim, isi ditampilkan di log (khusus development)",
		"to", m.To, "subject", m.Subject, "body", m.Text)
	return nil
}
