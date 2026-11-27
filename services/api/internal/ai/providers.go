package ai

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"time"
)

// Agy menjalankan Antigravity CLI headless (sama seperti Smart Ledger Scan) untuk tugas teks.
// Berjalan di folder sementara kosong, --sandbox, tanpa izin berbahaya.
type Agy struct {
	Path  string
	Model string
	sem   chan struct{}
}

func NewAgy(path, model string, concurrency int) *Agy {
	return &Agy{Path: path, Model: model, sem: make(chan struct{}, max(1, concurrency))}
}

func (a *Agy) Name() string { return "agy" }

func (a *Agy) CompleteJSON(ctx context.Context, prompt, schema string) ([]byte, error) {
	select {
	case a.sem <- struct{}{}:
		defer func() { <-a.sem }()
	case <-ctx.Done():
		return nil, ctx.Err()
	}
	work, err := os.MkdirTemp("", "sajitepat-ai-*")
	if err != nil {
		return nil, err
	}
	defer os.RemoveAll(work)
	schemaPath := filepath.Join(work, "schema.json")
	if err := os.WriteFile(schemaPath, []byte(schema), 0o600); err != nil {
		return nil, err
	}
	secs := 60
	if dl, ok := ctx.Deadline(); ok {
		secs = max(10, int(time.Until(dl).Seconds())-5)
	}
	args := []string{"-p", prompt, "--output-format", "json", "--json-schema", schemaPath,
		"--print-timeout", fmt.Sprintf("%ds", secs), "--sandbox", "--disable-slash-commands"}
	if a.Model != "" {
		args = append(args, "--model", a.Model)
	}
	cmd := exec.CommandContext(ctx, a.Path, args...)
	cmd.Dir = work
	var stdout, stderr bytes.Buffer
	cmd.Stdout, cmd.Stderr = &stdout, &stderr
	runErr := cmd.Run()
	var env struct {
		Status           string          `json:"status"`
		Response         string          `json:"response"`
		StructuredOutput json.RawMessage `json:"structured_output"`
	}
	if err := json.Unmarshal(bytes.TrimSpace(stdout.Bytes()), &env); err != nil {
		if runErr != nil {
			return nil, fmt.Errorf("agy: %w (%s)", runErr, trunc(stderr.String(), 200))
		}
		return nil, fmt.Errorf("agy: output bukan JSON: %w", err)
	}
	if env.Status != "SUCCESS" {
		return nil, errors.New("agy status " + env.Status)
	}
	if len(env.StructuredOutput) > 0 && string(env.StructuredOutput) != "null" {
		return env.StructuredOutput, nil
	}
	return []byte(env.Response), nil
}

// Gemini memanggil Gemini API (teks) dengan keluaran JSON.
type Gemini struct {
	APIKey string
	Model  string
	Client *http.Client
}

func (g *Gemini) Name() string { return "gemini" }

func (g *Gemini) CompleteJSON(ctx context.Context, prompt, _ string) ([]byte, error) {
	if g.APIKey == "" {
		return nil, errors.New("GEMINI_API_KEY kosong")
	}
	body, _ := json.Marshal(map[string]any{
		"contents":         []any{map[string]any{"role": "user", "parts": []any{map[string]any{"text": prompt}}}},
		"generationConfig": map[string]any{"responseMimeType": "application/json", "temperature": 0},
	})
	url := fmt.Sprintf("https://generativelanguage.googleapis.com/v1beta/models/%s:generateContent", g.Model)
	req, _ := http.NewRequestWithContext(ctx, http.MethodPost, url, bytes.NewReader(body))
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("x-goog-api-key", g.APIKey)
	client := g.Client
	if client == nil {
		client = http.DefaultClient
	}
	resp, err := client.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	data, _ := io.ReadAll(io.LimitReader(resp.Body, 2<<20))
	if resp.StatusCode != http.StatusOK {
		return nil, fmt.Errorf("gemini status %d: %s", resp.StatusCode, trunc(string(data), 200))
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
		return nil, errors.New("gemini: jawaban kosong")
	}
	return []byte(out.Candidates[0].Content.Parts[0].Text), nil
}

func trunc(s string, n int) string {
	if len(s) > n {
		return s[:n]
	}
	return s
}
