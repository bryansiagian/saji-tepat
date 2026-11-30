// Package store mengelola pengaturan toko milik penjual yang sedang masuk.
package store

import (
	"net/http"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/sajitepat/api/internal/audit"
	"github.com/sajitepat/api/internal/httpx"
	"github.com/sajitepat/api/internal/media"
	"github.com/sajitepat/api/internal/tenant"
)

type Handler struct {
	Pool  *pgxpool.Pool
	Media *media.Store
}

type Store struct {
	ID             string    `json:"id"`
	Name           string    `json:"name"`
	Timezone       string    `json:"timezone"`
	BufferPercent  int       `json:"buffer_percent"`
	OnboardingDone bool      `json:"onboarding_done"`
	ShowRevenue    bool      `json:"show_revenue"`
	PhotoURL       *string   `json:"photo_url"` // foto profil toko (/media/...), nil = belum ada
	CreatedAt      time.Time `json:"created_at"`
	UpdatedAt      time.Time `json:"updated_at"`
}

const cols = `id, name, timezone, buffer_percent, onboarding_done, show_revenue, created_at, updated_at, photo`

func scan(row interface{ Scan(...any) error }, s *Store) error {
	var photo *string
	err := row.Scan(&s.ID, &s.Name, &s.Timezone, &s.BufferPercent, &s.OnboardingDone, &s.ShowRevenue, &s.CreatedAt, &s.UpdatedAt, &photo)
	s.PhotoURL = media.URL(photo)
	return err
}

// PutPhoto mengunggah/mengganti foto profil toko (multipart field "photo").
func (h *Handler) PutPhoto(c *gin.Context) {
	t := tenant.From(c)
	name, err := h.Media.Receive(c)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	var old *string
	if err := h.Pool.QueryRow(c, `SELECT photo FROM stores WHERE id=$1`, t.StoreID).Scan(&old); err != nil {
		h.Media.Remove(&name)
		httpx.Fail(c, err)
		return
	}
	var s Store
	if err := scan(h.Pool.QueryRow(c, `UPDATE stores SET photo=$2, updated_at=now() WHERE id=$1 RETURNING `+cols, t.StoreID, name), &s); err != nil {
		h.Media.Remove(&name)
		httpx.Fail(c, err)
		return
	}
	h.Media.Remove(old)
	_ = audit.Log(c, h.Pool, t.StoreID, t.UserID, "store.photo_update", nil)
	c.JSON(http.StatusOK, s)
}

// DeletePhoto menghapus foto profil toko.
func (h *Handler) DeletePhoto(c *gin.Context) {
	t := tenant.From(c)
	var old *string
	if err := h.Pool.QueryRow(c, `SELECT photo FROM stores WHERE id=$1`, t.StoreID).Scan(&old); err != nil {
		httpx.Fail(c, err)
		return
	}
	var s Store
	if err := scan(h.Pool.QueryRow(c, `UPDATE stores SET photo=NULL, updated_at=now() WHERE id=$1 RETURNING `+cols, t.StoreID), &s); err != nil {
		httpx.Fail(c, err)
		return
	}
	h.Media.Remove(old)
	_ = audit.Log(c, h.Pool, t.StoreID, t.UserID, "store.photo_delete", nil)
	c.JSON(http.StatusOK, s)
}

func (h *Handler) Get(c *gin.Context) {
	t := tenant.From(c)
	var s Store
	if err := scan(h.Pool.QueryRow(c, `SELECT `+cols+` FROM stores WHERE id=$1`, t.StoreID), &s); err != nil {
		httpx.Fail(c, err)
		return
	}
	c.JSON(http.StatusOK, s)
}

type patchReq struct {
	Name           *string `json:"name"`
	Timezone       *string `json:"timezone"`
	BufferPercent  *int    `json:"buffer_percent"`
	OnboardingDone *bool   `json:"onboarding_done"`
	ShowRevenue    *bool   `json:"show_revenue"`
}

func (h *Handler) Patch(c *gin.Context) {
	t := tenant.From(c)
	var req patchReq
	if err := httpx.BindJSON(c, &req); err != nil {
		httpx.Fail(c, err)
		return
	}
	fields := map[string]string{}
	if req.Name != nil {
		n := strings.TrimSpace(*req.Name)
		req.Name = &n
		if n == "" {
			fields["name"] = "Nama usaha wajib diisi."
		}
	}
	if req.Timezone != nil {
		if _, err := time.LoadLocation(*req.Timezone); err != nil || *req.Timezone == "" {
			fields["timezone"] = "Zona waktu tidak dikenal."
		}
	}
	if req.BufferPercent != nil && (*req.BufferPercent < 0 || *req.BufferPercent > 100) {
		fields["buffer_percent"] = "Buffer harus 0–100%."
	}
	if len(fields) > 0 {
		httpx.Fail(c, httpx.Validation("Periksa kembali pengaturan toko.", fields))
		return
	}
	var s Store
	err := scan(h.Pool.QueryRow(c, `UPDATE stores SET
			name = COALESCE($2, name),
			timezone = COALESCE($3, timezone),
			buffer_percent = COALESCE($4, buffer_percent),
			onboarding_done = COALESCE($5, onboarding_done),
			show_revenue = COALESCE($6, show_revenue),
			updated_at = now()
		WHERE id=$1 RETURNING `+cols, t.StoreID, req.Name, req.Timezone, req.BufferPercent, req.OnboardingDone, req.ShowRevenue), &s)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	_ = audit.Log(c, h.Pool, t.StoreID, t.UserID, "store.update", map[string]any{
		"buffer_percent": req.BufferPercent, "timezone": req.Timezone, "show_revenue": req.ShowRevenue,
	})
	c.JSON(http.StatusOK, s)
}
