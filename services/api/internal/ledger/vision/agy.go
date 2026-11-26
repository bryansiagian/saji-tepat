package vision

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"os"
	"os/exec"
	"path/filepath"
	"time"
)

// Agy menjalankan Antigravity CLI (`agy`) dalam mode headless (-p) untuk membaca foto.
// Keamanan: setiap scan berjalan di folder sementara yang hanya berisi foto + schema,
// memakai --sandbox, TANPA --dangerously-skip-permissions, lalu folder dihapus.
type Agy struct {
	Path    string
	Model   string
	Timeout time.Duration
	sem     chan struct{}
}

func NewAgy(path, model string, timeout time.Duration, concurrency int) *Agy {
	return &Agy{Path: path, Model: model, Timeout: timeout, sem: make(chan struct{}, max(1, concurrency))}
}

func (a *Agy) Name() string { return "agy" }

type agyEnvelope struct {
	Status           string          `json:"status"`
	Response         string          `json:"response"`
	StructuredOutput json.RawMessage `json:"structured_output"`
	Error            any             `json:"error"`
	DurationSeconds  float64         `json:"duration_seconds"`
	Usage            struct {
		TotalTokens int `json:"total_tokens"`
	} `json:"usage"`
}

func (a *Agy) Extract(ctx context.Context, imagePath, mime string, hint Hint) ([]Row, error) {
	select {
	case a.sem <- struct{}{}:
		defer func() { <-a.sem }()
	case <-ctx.Done():
		return nil, &UserError{"Antrean scan penuh. Coba lagi beberapa saat."}
	}

	work, err := os.MkdirTemp("", "sajitepat-scan-*")
	if err != nil {
		return nil, err
	}
	defer os.RemoveAll(work)

	ext := ".jpg"
	if mime == "image/png" {
		ext = ".png"
	} else if mime == "image/webp" {
		ext = ".webp"
	}
	imgName := "halaman" + ext
	if err := copyFile(imagePath, filepath.Join(work, imgName)); err != nil {
		return nil, err
	}
	schemaPath := filepath.Join(work, "schema.json")
	if err := os.WriteFile(schemaPath, []byte(Schema), 0o600); err != nil {
		return nil, err
	}

	ctx, cancel := context.WithTimeout(ctx, a.Timeout+15*time.Second)
	defer cancel()
	args := []string{
		"-p", Prompt(imgName, hint),
		"--output-format", "json",
		"--json-schema", schemaPath,
		"--print-timeout", fmt.Sprintf("%ds", int(a.Timeout.Seconds())),
		"--sandbox",
		"--disable-slash-commands",
	}
	if a.Model != "" {
		args = append(args, "--model", a.Model)
	}
	cmd := exec.CommandContext(ctx, a.Path, args...)
	cmd.Dir = work
	var stdout, stderr bytes.Buffer
	cmd.Stdout, cmd.Stderr = &stdout, &stderr
	start := time.Now()
	runErr := cmd.Run()
	if ctx.Err() == context.DeadlineExceeded {
		return nil, &UserError{"Pembacaan foto terlalu lama. Coba foto yang lebih jelas atau gunakan input manual."}
	}
	var env agyEnvelope
	if err := json.Unmarshal(bytes.TrimSpace(stdout.Bytes()), &env); err != nil {
		var execErr *exec.Error
		if errors.As(runErr, &execErr) {
			return nil, &UserError{"Layanan AI (agy) belum terpasang di server. Gunakan input manual atau CSV."}
		}
		slog.Error("agy output tidak dikenali", "err", runErr, "stderr", truncate(stderr.String(), 500))
		return nil, &UserError{"Layanan AI tidak memberi jawaban yang dapat dibaca. Coba lagi atau gunakan input manual."}
	}
	slog.Info("agy selesai", "status", env.Status, "seconds", time.Since(start).Seconds(), "tokens", env.Usage.TotalTokens)
	if env.Status != "SUCCESS" {
		slog.Error("agy gagal", "status", env.Status, "error", fmt.Sprint(env.Error))
		return nil, &UserError{"Layanan AI gagal membaca foto (" + env.Status + "). Coba lagi atau gunakan input manual."}
	}
	raw := []byte(env.StructuredOutput)
	if len(raw) == 0 || string(raw) == "null" {
		raw = []byte(env.Response)
	}
	return ParseRows(raw)
}

func copyFile(src, dst string) error {
	in, err := os.Open(src)
	if err != nil {
		return err
	}
	defer in.Close()
	out, err := os.OpenFile(dst, os.O_CREATE|os.O_WRONLY|os.O_TRUNC, 0o600)
	if err != nil {
		return err
	}
	if _, err := io.Copy(out, in); err != nil {
		out.Close()
		return err
	}
	return out.Close()
}

func truncate(s string, n int) string {
	if len(s) > n {
		return s[:n]
	}
	return s
}
