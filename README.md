kookbox
=======

kookBOX - social jukebox

A self-hosted group jukebox. A room keeps playing a no-repeat shuffle of its library. Listeners scan a QR code to join, then request tracks, vote them off, dedicate and rate them, and watch the charts, all in a polished, animated, themeable Flutter web client. It is the 2026 reboot of Chewnz / kook|BOX.

Start with [docs/architecture.md](docs/architecture.md). Then read the [legacy spec](docs/legacy-spec.md), [music sources & playback](docs/music-sources.md), the [client](docs/client.md), the [roadmap](docs/roadmap.md) and the [ADRs](docs/adr/).

Development
-----------

You need Go 1.27.5, buf 1.76.0 and Flutter 3.50.3. `make doctor` checks them. If `flutter` isn't on `PATH`, the Makefile falls back to `~/development/flutter/bin/flutter`, or you can set `FLUTTER=/path/to/flutter`.

```sh
make tools      # fetch the pinned code generators (once)
make build      # Flutter web (wasm) build, embedded into bin/kookbox
bin/kookbox     # serves http://localhost:8080 (set KOOKBOX_ADDR to change)
```

| Target | What it does |
|---|---|
| `make test` | Go tests (with `-race`) and Flutter tests |
| `make lint` | go vet, golangci-lint, buf lint/format, flutter analyze, dart format, actionlint |
| `make gen` / `make check-gen` | Regenerate the protobuf code for Go and Dart / fail if it is stale |
| `make cross` | Static linux/amd64 and linux/arm64 binaries (needs `make client embed` first) |
| `make smoke` | Build, start the binary and check it serves the client |
| `make secrets` | Scan the history and working tree with gitleaks |

Layout: `cmd/kookbox` (server), `internal/` (server packages), `proto/` (schema), `gen/go` and `client/lib/proto` (generated), `client/` (Flutter web app), `tools/` (pinned dev tools).

Never commit secrets: configuration comes from the environment and `/data`, and `.gitignore` blocks the usual credential files.
