# kookbox: roadmap

The work is organised as epics with child cards on the kanban board, in Todo, linked with `parent-of` and `blocks`. The ordering goal is a **walking skeleton first**: server + client + local files + background play + request queue + room stream to a browser speaker. Two **risk spikes** run alongside it (Spotify Connect, and Flame/shader performance).

Sizes: S = about a day, M = a few days, L = about a week or more. They map to the card property `estimated-complexity-of-change` (S → small, M → medium, L → large).

Tags: every card carries an area tag (`server`, `client`, `ux`, `protocol`, `jukebox-rules`, `music-sources`, `playback`, `security`, `infra`, `performance`, `docs`). UX-heavy cards are tagged `design-review`. Cards that still hinge on an open decision are tagged `needs-decision`. Postponed cards are tagged `deferred`.

## Phase 0: Walking skeleton (E1) + risk spikes

| # | Card | Size | Blocked by |
|---|---|---|---|
| 1.1 | Repo scaffold: Go module, Flutter app, buf, Makefile, CI | M | – |
| 1.2 | Protocol v1 skeleton + codegen (Go + Dart) | M | 1.1 |
| 1.3 | SQLite store, migrations, sqlc baseline | S | 1.1 |
| 1.4 | Local files source: scanner, tags, FTS5 search, watcher | M | 1.3 |
| 1.5 | Room actor: shuffle-bag background play + request queue + seq events | L | 1.2, 1.3, 1.4 |
| 1.6 | Mixer + room stream (ffmpeg → PCM → crossfade → MP3 over HTTP) | L | 1.1 |
| 1.7 | WebSocket gateway, dev auth stub, embedded web serving (COOP/COEP) | M | 1.2 |
| 1.8 | Client skeleton: WS + reducer, plain queue, search & request, `/display` speaker | M | 1.5, 1.6, 1.7 |
| S1 | **Spike:** Spotify Connect control on a Personal-tier app | M | – |
| S2 | **Spike:** Flame + fragment-shader layers on skwasm and CanvasKit | M | – |

**Skeleton exit criteria:** on the dev Mac (the reference host until a Pi exists), a room plays a shuffled local library continuously to `/display`; a phone can search and request, and the request jumps the queue on every client in under 200 ms.

## Phase 1: Rules, identity, MVP sources, design system

- **E2 Jukebox rules**:
  - 2.1 request rules (consecutive-artist, duplicates, filler replacement, albums, locked)
  - 2.2 skip + vote polls
  - 2.3 bans, transport and volume with attribution
  - 2.4 quota policy engine + legacy DSL parser + PolicyWindow
- **E3 Identity & access**:
  - 3.1 device sessions, invites, roles and permissions
  - 3.2 QR flows (first-boot terminal QR, rotating join QR on `/display`, device handoff)
  - 3.3 optional passkeys
- **E5 Music sources**:
  - 5.1 Navidrome/OpenSubsonic
  - 5.2 Spotify Connect source + player (after S1)
  - 5.3 merged search + add-to-library on request
- **E4 Playback & outputs**:
  - 4.1 Snapcast + server sound-card sinks
  - 4.2 `/display` speaker sync (gesture, offset reporting)
  - 4.3 mixed timeline: stream ↔ Connect segments with hard cuts
- **E6 Client experience**:
  - 6.1 motion system (Retarget, easing, springs, choreographer)
  - 6.2 skin architecture (slots, tokens, resolver, second skeleton skin)
  - 6.3 neo-gel skin
  - 6.4 play-queue view
  - 6.5 poll pie + vote UX
  - 6.6 toasts, status overlay, quota strip
  - 6.7 library & search UI
  - 6.8 users view
  - 6.9 `/display` kiosk hero layout

## Phase 2: Themes, events, social

- **E7 Themes & events**:
  - 7.1 room themes + token tweening
  - 7.2 event overlays + scheduler + seasonal tracks
  - 7.3 Flame FX layer
  - 7.4 admin theme editor & event scheduler UI
  - 7.5 Christmas event pack
- **E8 Social & stats**:
  - 8.1 ratings
  - 8.2 dedications & comments
  - 8.3 play-event log + charts (incl. drill-downs & the Narky Chart)
  - 8.4 charts view
- **E9 Ops & quality**:
  - 9.1 Docker multi-arch + release pipeline + backups
  - 9.2 HTTPS & Pi kiosk guides
  - 9.3 kookbot soak tester
  - 9.4 visual-regression goldens on both renderers

## Later (E10, deferred)

- Jellyfin 12 source
- Chromecast sink
- Sonos UPnP spike: desk verdict is conditional go ([report](spikes/sonos-upnp.md)); live test waits on hardware
- AirPlay via OwnTone
- Audius source
- YouTube `/display` embed spike
- Apple MusicKit spike (`needs-decision`: $99/yr and terms risk)
- OIDC sign-in
- Filler weighting by rating (`needs-decision`)

## Critical path

```
1.1 → 1.2/1.3 → 1.4 → 1.5 ─┐
1.1 → 1.6 ─────────────────┼→ 1.8 → 6.1/6.2 → 6.3 → 6.4/6.5/6.9 → 7.x
1.2 → 1.7 → 3.1 → 3.2      ┘
S1 → 5.2 → 4.3      S2 → 6.3, 7.3
```

## Card index (i-claudius board)

Created on 2026-12-16 in Todo: 10 epics and 46 child cards. The `card:` links resolve in i-claudius.

- Epics:
  - [Walking skeleton](card:card-b0de882f)
  - [Jukebox rules](card:card-8869e4c8)
  - [Identity & access](card:card-d479e731)
  - [Playback & outputs](card:card-5af3580f)
  - [MVP music sources](card:card-268bc874)
  - [Client experience & design system](card:card-592a3000)
  - [Room themes & events](card:card-26430bc1)
  - [Social & stats](card:card-e42088fc)
  - [Ops & quality](card:card-a3538f65)
  - [Later sources & outputs](card:card-ed24486b)
- Start here, all unblocked:
  - [Repo scaffold](card:card-9d8187fc)
  - [Spike: Spotify Connect](card:card-2aa2dcd3)
  - [Spike: Flame + shaders](card:card-2065836d)
