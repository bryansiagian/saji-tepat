package vision

import (
	"bytes"
	"context"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"os"
	"time"
)

// Gemini memanggil Gemini API langsung (cadangan bila agy tidak tersedia). API key hanya di server.
type Gemini struct {
	APIKey  string
	Model   string
	Timeout time.Duration
	Client  *http.Client
}

func (g *Gemini) Name() string { return "gemini" }

func (g *Gemini) Extract(ctx context.Context, imagePath, mime string, hint Hint) ([]Row, error) {
	if g.APIKey == "" {
		return nil, &UserError{"Layanan AI belum dikonfigurasi. Gunakan input manual atau CSV."}
	}
	img, err := os.ReadFile(imagePath)
	if err != nil {
		return nil, err
	}
	var schema map[string]any
	_ = json.Unmarshal([]byte(geminiSchema), &schema)
	body := map[string]any{
		"contents": []any{map[string]any{"role": "user", "parts": []any{
			map[string]any{"text": Prompt("gambar terlampir", hint)},
			map[string]any{"inline_data": map[string]any{"mime_type": mime, "data": base64.StdEncoding.EncodeToString(img)}},
		}}},
		"generationConfig": map[string]any{"responseMimeType": "application/json", "responseSchema": schema, "temperature": 0},
	}
	b, _ := json.Marshal(body)
	ctx, cancel := context.WithTimeout(ctx, g.Timeout)
	defer cancel()
	url := fmt.Sprintf("https://generativelanguage.googleapis.com/v1beta/models/%s:generateContent", g.Model)
	req, _ := http.NewRequestWithContext(ctx, http.MethodPost, url, bytes.NewReader(b))
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("x-goog-api-key", g.APIKey)
	client := g.Client
	if client == nil {
		client = http.DefaultClient
	}
	resp, err := client.Do(req)
	if err != nil {
		return nil, &UserError{"Layanan AI tidak dapat dihubungi. Coba lagi atau gunakan input manual."}
	}
	defer resp.Body.Close()
	data, _ := io.ReadAll(io.LimitReader(resp.Body, 4<<20))
	if resp.StatusCode != http.StatusOK {
		slog.Error("gemini error", "status", resp.StatusCode, "body", truncate(string(data), 300))
		return nil, &UserError{"Layanan AI menolak permintaan. Coba lagi nanti atau gunakan input manual."}
	}
	var out struct {
		Candidates []struct {
			Content struct {
				Parts []struct {
					Text string `json:"text"`
				} `json:"parts"`
			} `json:"content"`
		} `json:"candidates"`
	}
	if err := json.Unmarshal(data, &out); err != nil || len(out.Candidates) == 0 || len(out.Candidates[0].Content.Parts) == 0 {
		return nil, &UserError{"Layanan AI tidak memberi jawaban yang dapat dibaca."}
	}
	return ParseRows([]byte(out.Candidates[0].Content.Parts[0].Text))
}

// Gemini memakai subset OpenAPI: nullable alih-alih tipe gabungan.
const geminiSchema = `{
 "type":"OBJECT","properties":{"rows":{"type":"ARRAY","items":{"type":"OBJECT","properties":{
  "raw_text":{"type":"STRING"},"business_date":{"type":"STRING","nullable":true},"menu_name":{"type":"STRING","nullable":true},
  "sold":{"type":"INTEGER","nullable":true},"produced":{"type":"INTEGER","nullable":true},"wasted":{"type":"INTEGER","nullable":true},
  "stockout":{"type":"BOOLEAN","nullable":true},"needs_review":{"type":"BOOLEAN"},"issues":{"type":"ARRAY","items":{"type":"STRING"}}},
  "required":["raw_text","business_date","menu_name","sold","produced","wasted","stockout","needs_review","issues"]}}},
 "required":["rows"]}`

// Mock mengembalikan hasil tetap — untuk pengujian & demo tanpa layanan AI.
type Mock struct{ Rows []Row }

func (m *Mock) Name() string { return "mock" }

func (m *Mock) Extract(ctx context.Context, imagePath, mime string, hint Hint) ([]Row, error) {
	if m.Rows != nil {
		return m.Rows, nil
	}
	d1, d2 := hint.Today, hint.Today
	ng, ag := "Nasi Goreng", "NG"
	s1, s2 := 45, 52
	w2 := 4
	return []Row{
		{RawText: "NG 45 sisa 3", BusinessDate: &d1, MenuName: &ng, Sold: &s1, NeedsReview: false, Issues: []string{"sisa_bukan_buang"}},
		{RawText: "NG 52 buang 4", BusinessDate: &d2, MenuName: &ag, Sold: &s2, Wasted: &w2, NeedsReview: true, Issues: []string{"menu_perlu_konfirmasi"}},
	}, nil
}
