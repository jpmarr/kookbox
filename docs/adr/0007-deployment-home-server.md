# ADR-0007: Deploy to a home server or Pi as a single binary plus a Docker image

- Status: Accepted (user, 2026-12-16)
- Date: 2026-12-16

## Context
The music library, LAN speakers (Snapcast, Sonos, Cast) and often a screen are all at home. Cloud hosting would need tunnels to reach them.

## Decision
- **Artefacts:**
  - (a) static `kookbox` binaries for linux/amd64 and linux/arm64 (plus darwin for development), with the Flutter web build embedded via `go:embed`;
  - (b) a multi-arch Docker image (`linux/amd64, linux/arm64`) based on a slim Debian image with `ffmpeg`, running as non-root, with `/data` and `/music` volumes;
  - (c) an example `docker-compose.yml` with optional `navidrome` and `snapserver` services.
- **Runtime dependency:** `ffmpeg` on `PATH` for bare-binary installs. The server checks it at startup with a clear error.
- **HTTPS:** documented two ways.
  - **Tailscale Serve**: zero-config TLS on `*.ts.net` for tailnet members. Ideal for remote friends.
  - **Caddy** with a DNS-01 challenge for a real domain on the LAN or the internet.
  - Plain HTTP on the LAN works only for the kiosk and speaker. Passkeys and secure cookies need HTTPS.
- **Config:** 12-factor env vars plus `/data/config.yaml`. Secrets come from env or the DB (encrypted). The DB lives at `/data`.
- **Kiosk:** a documented Pi recipe (Chromium kiosk at `/display`, autoplay flag, display-device session via QR).
- **Observability:** structured `slog` logs, `/healthz`, an optional Prometheus `/metrics`.

## Consequences
- A VPS remains possible (the same image) but isn't a design goal.
- Release pipeline: GitHub Actions builds the client, embeds it, cross-compiles, pushes the image to GHCR and attaches binaries to releases.

## Sources
- Tailscale Serve: https://tailscale.com/kb/1312/serve
- Caddy automatic HTTPS: https://caddyserver.com/docs/automatic-https
- Chrome autoplay policy: https://developer.chrome.com/blog/autoplay
