// Package media menyimpan foto profil toko & foto menu, lalu menyajikannya di /media/<nama>.
//
// Nama file = 128 bit acak (tidak bisa ditebak) dan berubah setiap kali foto diganti, sehingga
// aman di-cache lama dan bisa dipakai langsung di <img> web tanpa header login.
// Isinya hanya foto etalase (logo toko / foto makanan), bukan data penjualan.
package media

import (
	"crypto/rand"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"regexp"

	"github.com/gin-gonic/gin"

	"github.com/sajitepat/api/internal/httpx"
)

type Store struct {
	Dir      string // folder upload utama; foto disimpan di <Dir>/media
	MaxBytes int64
}

var allowed = map[string]string{"image/jpeg": ".jpg", "image/png": ".png", "image/webp": ".webp"}

var nameRe = regexp.MustCompile(`^[a-f0-9]{32}\.(jpg|png|webp)$`)

func (m *Store) dir() string { return filepath.Join(m.Dir, "media") }

// URL mengubah nama file tersimpan menjadi path publik (nil bila tidak ada foto).
func URL(name *string) *string {
	if name == nil || *name == "" {
		return nil
	}
	u := "/media/" + *name
	return &u
}

// Receive membaca foto dari form field "photo", memeriksa ukuran & isi (bukan ekstensi), lalu menyimpannya.
func (m *Store) Receive(c *gin.Context) (string, error) {
	c.Request.Body = http.MaxBytesReader(c.Writer, c.Request.Body, m.MaxBytes+1<<20)
	fh, err := c.FormFile("photo")
	if err != nil {
		return "", httpx.BadRequest("Unggah foto pada field 'photo'.")
	}
	if fh.Size > m.MaxBytes {
		return "", httpx.BadRequest(fmt.Sprintf("Ukuran foto maksimal %d MB.", m.MaxBytes>>20))
	}
	f, err := fh.Open()
	if err != nil {
		return "", err
	}
	defer f.Close()
	data, err := io.ReadAll(io.LimitReader(f, m.MaxBytes))
	if err != nil {
		return "", err
	}
	ext, ok := allowed[http.DetectContentType(data)]
	if !ok {
		return "", httpx.BadRequest("File harus berupa foto JPG, PNG, atau WEBP.")
	}
	b := make([]byte, 16)
	if _, err := rand.Read(b); err != nil {
		return "", err
	}
	name := hex.EncodeToString(b) + ext
	if err := os.MkdirAll(m.dir(), 0o755); err != nil {
		return "", err
	}
	if err := os.WriteFile(filepath.Join(m.dir(), name), data, 0o644); err != nil {
		return "", err
	}
	return name, nil
}

// Remove menghapus file foto (diam bila tidak ada / nama tidak valid).
func (m *Store) Remove(name *string) {
	if name == nil || !nameRe.MatchString(*name) {
		return
	}
	_ = os.Remove(filepath.Join(m.dir(), *name))
}

// Serve menyajikan GET /media/:name.
func (m *Store) Serve(c *gin.Context) {
	name := c.Param("name")
	if !nameRe.MatchString(name) {
		httpx.Fail(c, httpx.NotFound("Foto tidak ditemukan."))
		return
	}
	path := filepath.Join(m.dir(), name)
	if _, err := os.Stat(path); errors.Is(err, os.ErrNotExist) {
		httpx.Fail(c, httpx.NotFound("Foto tidak ditemukan."))
		return
	}
	c.Header("Cache-Control", "public, max-age=31536000, immutable")
	c.Header("X-Content-Type-Options", "nosniff")
	c.File(path)
}
