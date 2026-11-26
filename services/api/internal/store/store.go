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
	"github.com/sajitepat/api/internal/tenant"
)

type Handler struct{ Pool *pgxpool.Pool }

type Store struct {
	ID             string    `json:"id"`
	Name           string    `json:"name"`
	Timezone       string    `json:"timezone"`
	BufferPercent  int       `json:"buffer_percent"`
	OnboardingDone bool      `json:"onboarding_done"`
	CreatedAt      time.Time `json:"created_at"`
	UpdatedAt      time.Time `json:"updated_at"`
}

const cols = `id, name, timezone, buffer_percent, onboarding_done, created_at, updated_at`

func scan(row interface{ Scan(...any) error }, s *Store) error {
	return row.Scan(&s.ID, &s.Name, &s.Timezone, &s.BufferPercent, &s.OnboardingDone, &s.CreatedAt, &s.UpdatedAt)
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
			updated_at = now()
		WHERE id=$1 RETURNING `+cols, t.StoreID, req.Name, req.Timezone, req.BufferPercent, req.OnboardingDone), &s)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	_ = audit.Log(c, h.Pool, t.StoreID, t.UserID, "store.update", map[string]any{
		"buffer_percent": req.BufferPercent, "timezone": req.Timezone,
	})
	c.JSON(http.StatusOK, s)
}
