# ADR-0005: Persistence uses SQLite with a pure-Go driver, sqlc and an event log

- Status: Accepted (approved with the plan, 2026-12-16)
- Date: 2026-12-16

## Context
The server is single-node on a home server or Pi (ADR-0007). The legacy server used SQL Express with logic in stored procedures. Charts and stats need history, and we want static cross-compiled binaries.

## Decision
- **SQLite** in WAL mode at `/data/kookbox.db`, using **`modernc.org/sqlite`** (pure Go, no cgo, so `GOOS=linux GOARCH=arm64` cross-compiles cleanly). `ncruces/go-sqlite3` (wasm-based) is the fallback if FTS5 or performance needs it.
- Migrations are embedded SQL files run at startup (goose-style, forward-only). Queries are generated with **sqlc**.
- **FTS5** for library search.
- An **append-only `play_events`** table (played, requested, skipped, voted-off, rated, banned…) that charts and stats query. There are no counters in triggers or stored procedures.
- Nightly `VACUUM INTO` snapshot to `/data/backups/`, with a retention setting.

## Consequences
- One file to back up. Postgres is a non-goal for now. sqlc keeps a later dialect switch possible.

## Sources
- modernc.org/sqlite: https://pkg.go.dev/modernc.org/sqlite
- ncruces/go-sqlite3: https://github.com/ncruces/go-sqlite3
- sqlc: https://docs.sqlc.dev/
- SQLite FTS5: https://www.sqlite.org/fts5.html
