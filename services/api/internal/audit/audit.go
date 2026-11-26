// Package audit mencatat perubahan penting (aktor + waktu). Jangan masukkan rahasia/PII ke metadata.
package audit

import (
	"context"
	"encoding/json"
	"net/http"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/sajitepat/api/internal/db"
	"github.com/sajitepat/api/internal/httpx"
	"github.com/sajitepat/api/internal/tenant"
)

// Log menulis satu event audit menggunakan pool atau tx (apa pun yang punya Exec pgx).
func Log(ctx context.Context, q db.DBTX, storeID, actorID, typ string, metadata map[string]any) error {
	if metadata == nil {
		metadata = map[string]any{}
	}
	b, _ := json.Marshal(metadata)
	var sid, aid any
	if storeID != "" {
		sid = storeID
	}
	if actorID != "" {
		aid = actorID
	}
	_, err := q.Exec(ctx, `INSERT INTO audit_events (store_id, actor_user_id, type, metadata) VALUES ($1,$2,$3,$4)`,
		sid, aid, typ, b)
	return err
}

type Event struct {
	ID        string          `json:"id"`
	Type      string          `json:"type"`
	ActorName *string         `json:"actor_name"`
	Metadata  json.RawMessage `json:"metadata"`
	CreatedAt time.Time       `json:"created_at"`
}

type Handler struct{ Pool *pgxpool.Pool }

// List menampilkan 100 event audit terakhir toko.
func (h *Handler) List(c *gin.Context) {
	t := tenant.From(c)
	rows, err := h.Pool.Query(c, `SELECT a.id, a.type, u.name, a.metadata, a.created_at
		FROM audit_events a LEFT JOIN users u ON u.id = a.actor_user_id
		WHERE a.store_id = $1 ORDER BY a.created_at DESC LIMIT 100`, t.StoreID)
	if err != nil {
		httpx.Fail(c, err)
		return
	}
	defer rows.Close()
	out := []Event{}
	for rows.Next() {
		var e Event
		if err := rows.Scan(&e.ID, &e.Type, &e.ActorName, &e.Metadata, &e.CreatedAt); err != nil {
			httpx.Fail(c, err)
			return
		}
		out = append(out, e)
	}
	c.JSON(http.StatusOK, gin.H{"events": out})
}
