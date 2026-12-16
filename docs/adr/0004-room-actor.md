# ADR-0004: One actor per room owns all room state

- Status: Accepted (approved with the plan, 2026-12-16)
- Date: 2026-12-16

## Context
The legacy server mutated jukebox state from the ThreadPool, which caused races and needed an "ordered queue" patch for certain messages. The bot tester (Whiplash) hammered exactly these paths.

## Decision
- Each room runs as **one goroutine** with a single inbox (`chan Msg`). Commands, player events, source callbacks and timers (poll tick, ban expiry, event start and end, quota-window changes) are all messages.
- Handler pattern: `validate → rules (pure) → persist events (SQLite tx) → apply → publish`. Nothing outside the actor reads or writes room state. Readers get immutable snapshots.
- Slow work (search, Spotify calls, file I/O) runs *outside* the actor and posts results back as messages, so the actor never blocks on the network.
- Timers use an injectable clock, so tests can use Go 1.27 `testing/synctest` for deterministic time.
- The server keeps a registry `map[roomID]*Room` behind a lock used only for create, lookup and close.

## Consequences
- No locks in domain code, and every event is ordered by construction (that is what produces `seq`).
- The actor's inbox throughput is the scaling limit for a room, far above home-party load. `kookbot` measures it.
- A crash in a handler is recovered per message and logged; the room keeps running. A panic loop closes the room and alerts the admin.

## Sources
- `testing/synctest`: https://pkg.go.dev/testing/synctest
