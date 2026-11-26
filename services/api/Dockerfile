# SajiTepat API (Go) + Antigravity CLI (agy) untuk Smart Ledger Scan.
# agy berjalan DI DALAM container ini. Login akun Google sekali:
#   docker exec -it sajitepat_api agy      (pilih Google OAuth → buka link di laptop → tempel kode)
# Data login tersimpan di volume agy_home (/root), tetap ada walau image di-build ulang.

FROM golang:1.26-bookworm AS build
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY . .
RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /out/sajitepat-api ./cmd/server \
 && CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /out/sajitepat-seed ./cmd/seed

FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends curl ca-certificates tzdata \
    && rm -rf /var/lib/apt/lists/*
# Antigravity CLI resmi (antigravity.google/docs/getting-started?tab=cli)
RUN curl -fsSL https://antigravity.google/cli/install.sh | bash \
    && cp /root/.local/bin/agy /usr/local/bin/agy && agy --version
WORKDIR /app
COPY --from=build /out/sajitepat-api /out/sajitepat-seed /usr/local/bin/
ENV HTTP_PORT=8080 UPLOAD_DIR=/data/uploads AGY_PATH=/usr/local/bin/agy TZ=Asia/Jakarta
RUN mkdir -p /data/uploads
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s CMD curl -fsS http://127.0.0.1:8080/healthz || exit 1
CMD ["sajitepat-api"]
