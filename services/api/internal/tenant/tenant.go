// Package tenant menyimpan identitas penjual & toko yang sudah diverifikasi server pada context request.
// Handler bisnis WAJIB memakai StoreID dari sini, bukan store_id kiriman klien.
package tenant

import (
	"time"

	"github.com/gin-gonic/gin"
)

type Tenant struct {
	UserID    string
	SessionID string
	StoreID   string
	StoreTZ   string
}

const key = "tenant"

func Set(c *gin.Context, t Tenant) { c.Set(key, t) }

// From mengembalikan tenant; panic bila dipanggil di luar route yang diautentikasi (bug pemrograman).
func From(c *gin.Context) Tenant {
	v, ok := c.Get(key)
	if !ok {
		panic("tenant tidak tersedia: route belum memakai middleware auth")
	}
	return v.(Tenant)
}

// Location mengembalikan zona waktu toko (fallback Asia/Jakarta).
func (t Tenant) Location() *time.Location {
	if loc, err := time.LoadLocation(t.StoreTZ); err == nil {
		return loc
	}
	if loc, err := time.LoadLocation("Asia/Jakarta"); err == nil {
		return loc
	}
	return time.FixedZone("WIB", 7*3600)
}

// Today mengembalikan tanggal lokal toko hari ini (00:00 UTC pada tanggal tersebut).
func (t Tenant) Today() time.Time {
	now := time.Now().In(t.Location())
	return time.Date(now.Year(), now.Month(), now.Day(), 0, 0, 0, 0, time.UTC)
}
