# kookbox: architecture (reboot, Dec 2026)

kookbox is a self-hosted **group jukebox**. A server keeps a room playing a no-repeat random shuffle of its library. Listeners join from their phones by scanning a QR code. They request tracks (which jump ahead of the shuffle), vote tracks off, dedicate and rate them, and watch charts. All of this happens in a polished, animated, themeable Flutter web client.

- Legacy behaviour and what we keep: [legacy-spec.md](legacy-spec.md)
- Music sources and playback: [music-sources.md](music-sources.md)
- Client (Flutter web, skins, themes, motion, shaders): [client.md](client.md)
- Delivery plan: [roadmap.md](roadmap.md)
- Decisions: [adr/](adr/)

## Decisions at a glance

| # | Decision | Status |
|---|---|---|
| [0001](adr/0001-record-architecture-decisions.md) | Record decisions as ADRs | Accepted |
| [0002](adr/0002-server-language-go.md) | Server in **Go 1.27**, with models shared via a protobuf schema | Accepted (user, 2026-12-16) |
| [0003](adr/0003-realtime-protocol.md) | **WebSocket + protobuf** envelopes, a versioned schema, `buf` codegen for Go and Dart | Accepted (with plan, 2026-12-16) |
| [0004](adr/0004-room-actor.md) | One **actor (goroutine) per room** owns all room state; sequence-numbered events | Accepted (with plan, 2026-12-16) |
| [0005](adr/0005-persistence-sqlite.md) | **SQLite** (pure-Go driver), WAL mode, `sqlc`, append-only event log | Accepted (with plan, 2026-12-16) |
| [0006](adr/0006-auth-device-links-and-qr.md) | **Device links + QR codes**, device sessions, optional passkeys; no passwords | Accepted (user, 2026-12-16) |
| [0007](adr/0007-deployment-home-server.md) | **Home server / Pi**: one static binary (web client embedded) + a multi-arch Docker image; HTTPS via Caddy or Tailscale Serve | Accepted (user, 2026-12-16) |
| [0008](adr/0008-music-source-and-player-abstractions.md) | Separate **MusicSource** (catalogue) from **Player** (where audio comes out); two playback models | Accepted (with plan, 2026-12-16) |
| [0009](adr/0009-mvp-music-sources.md) | MVP sources: **local files + Navidrome/OpenSubsonic + Spotify Connect** | Accepted (user, 2026-12-16) |
| [0010](adr/0010-flutter-web-client.md) | **Flutter 3.50 web (wasm)**, Riverpod, a custom motion system, shaders + Flame FX | Accepted (with plan, 2026-12-16) |
| [0011](adr/0011-quota-policy.md) | Keep the time-sliced **quota policy** semantics, stored as structured data | Accepted (with plan, 2026-12-16) |
| [0012](adr/0012-skins-themes-and-events.md) | **Skinnable** from day one: skin (code) × room theme (data) × time-boxed event overlay | Accepted (user, 2026-12-16) |
| [0013](adr/0013-quota-policy-details.md) | **Quota policy details**: specificity, windows, clock changes, charging, PolicyWindow delivery | Accepted (self-approved, 2026-12-16) |

"Accepted (user)" marks a decision the user made explicitly. "Accepted (with plan)" marks a planner recommendation that the user approved as part of the plan on 2026-12-16.

## System context

```
 phones / laptops (Flutter web)          the box next to the speakers
 ┌────────────────────────┐             ┌─────────────────────────────────────────────┐
 │ listener client        │  WSS/HTTPS  │ kookbox (single Go binary, or Docker)       │
 │  queue, search, vote,  │◄───────────►│  ├─ HTTP: web client (embedded), auth,      │
 │  rate, dedicate, charts│             │  │   art, room audio stream                 │
 └────────────────────────┘             │  ├─ WS gateway ⇄ room actors                │
 ┌────────────────────────┐             │  ├─ library index + scanner (fs watcher)    │
 │ /display kiosk (TV/Pi) │◄───────────►│  ├─ mixer: ffmpeg decode → PCM crossfade →  │
 │  now playing, join QR, │  stream.mp3 │  │   encode (MP3/Opus) → stream fan-out     │
 │  speaker (audio out)   │             │  ├─ sources: local, OpenSubsonic, Spotify   │
 └────────────────────────┘             │  ├─ players: stream, Snapcast, Connect      │
                                        │  └─ SQLite (/data/kookbox.db)               │
                                        └───────┬──────────────┬──────────────┬───────┘
                                                │ HTTP         │ Web API      │ TCP PCM
                                         Navidrome      Spotify (host's   snapserver
                                         (optional)     Connect device)   (optional)
```

TLS terminates at Caddy or Tailscale Serve in front of the binary ([ADR-0007](adr/0007-deployment-home-server.md)).

## Server components (Go)

```
cmd/kookbox/          main: config, wiring, first-boot QR in the terminal
cmd/kookbot/          soak tester (the legacy "Whiplash" bots)
proto/kookbox/v1/     protobuf schema (source of truth for both sides)
internal/
  room/               room actor: queue, shuffle bag, polls, bans, policy checks, event emission
  rules/              pure functions: request insertion, consecutive-artist, poll resolution, quota
  library/            track index, search (SQLite FTS5), scanner + debounced watcher
  source/             MusicSource implementations: local, subsonic, spotify (+ later)
  player/             Player implementations: stream (mixer), snapcast, spotifyconnect
  mixer/              ffmpeg decode, PCM ring buffer, crossfade, encoders, HTTP fan-out, PCM tap
  sink/               PCM sinks driven by the server: Snapcast, local sound card, Sonos
  gateway/            WebSocket sessions, auth, per-connection projections, backpressure
  auth/               invites, device sessions, QR tokens, passkeys (go-webauthn)
  store/              SQLite, migrations, sqlc queries, event log, charts
  web/                go:embed of the Flutter build + headers (COOP/COEP, caching)
```

### Concurrency model ([ADR-0004](adr/0004-room-actor.md))

- Each room is **one goroutine** with an inbox channel. Commands (request, vote, skip, rate…), player callbacks (track ended, stalled) and timers (poll tick, ban expiry, event-theme start/end) all arrive as messages.
- The actor mutates state, persists events, then publishes `RoomEvent{seq, …}` to subscribers. **There is no shared mutable state and no locks in the domain.**
- Gateway sessions subscribe to the room's event stream with a bounded buffer. A session that falls behind is dropped back to **snapshot + resume**, so a slow phone never blocks the room.
- The rules live in `internal/rules` as pure functions, so the legacy behaviours (request insertion, consecutive-artist push-down, poll resolution, quota windows) are covered by table tests ported from [legacy-spec.md](legacy-spec.md).

### Room actor (`internal/room`)

- **Rooms.** A `room.Registry` is the gateway's `Hub`. The wire room id is the room's slug, and a room `main` is created on first start.
- **Mailbox.** Each room's mailbox is unbounded, so `Join`, `Leave` and player callbacks never block. `Request` waits for its reply.
- **Queue.** The persisted queue is the now-playing entry followed by the upcoming entries. Requests go after the last request and ahead of every filler. The room keeps 20 upcoming: a request trims the last filler instead of growing the queue, and that filler returns to the bag.
- **Restart.** After a restart, the first entry plays again from the start and is cued before anything else.
- **Shuffle bag.** `shuffle_bag` holds one row per track per room. A filler draw picks an undrawn, unreserved, unqueued track from the room's current cycle and reserves it for its entry. The track counts as played when it starts, or when it fails. A new cycle starts only when every eligible track in the current one has been drawn, so a small library never burns cycles. Banned tracks are excluded in SQL and are never marked played, so a lifted ban takes effect in the current cycle. Tracks carrying a seasonal library tag stay in the bag all year but are drawn, and counted for a roll, only while an active event's season tags name one of their seasonal tags. A room's tag filter (`room_tag_filters`) narrows filler further: with Only tags a track must carry one of them, and a track carrying a Never tag is not drawn. The filter is applied to draws and roll counts, not to the bag itself, so widening it takes effect within the current cycle; seasonal hold-back and the event boost work inside it, and it never filters requests. While an active event has a tag filter, its Only list replaces the room's (and releases its seasonal tags) and its Never list adds to the room's. `Config.Eligible` is a further hook; a roll that finds nothing eligible is undone with a savepoint.
- **Player.** The `room.Player` port has the same shape as the mixer: `Cue` and `Skip` go in, and `Started`, `Ended` and `Failed` come back.
  - `Started` is authoritative: whatever entry started becomes now playing, even if a request overtook it after it was cued.
  - An `Ended` with no `Started` within 2 s publishes an empty `TrackChanged`.
  - After 5 failures in a row the room stops cueing for 30 s.
- **Events.** Each event gets `seq` + 1, and the last 256 are kept for replay. The epoch is random per actor start.
  - A join resumes only when the epoch matches, `lastSeq > 0`, the gap fits the subscriber's replay budget and is still in the ring. Otherwise it gets one `Snapshot` at the current seq.
- **Failures.** A handler that panics or fails reloads state from the store and resyncs subscribers with a new epoch. Five failures within a minute close the room.

### Playback timeline

The room actor owns a **timeline of segments**. The current segment says which player is producing audio:

- **Stream segment** (local and Subsonic tracks): the mixer decodes and crossfades consecutive stream tracks and encodes one continuous room stream at `/rooms/{id}/stream.mp3`. Browser speakers, Snapcast, Sonos, and later Chromecast all consume this one URL.
- **Connect segment** (Spotify tracks): the Spotify Connect player tells the host's Spotify device to play the track via the Web API, and the mixer emits silence (or pauses). Boundaries are **hard cuts**: Spotify's terms forbid mixing its audio with other audio. See [music-sources.md](music-sources.md#spotify).
- A room with a capture input (`KOOKBOX_CAPTURE`) mixes that input into its stream during device segments (`Mixer.SetInput`). Device events are then stamped with stream positions, so the heard timeline covers device tracks too. macOS inputs are read through CoreAudio (`internal/source/coreaudio`, [ADR-0016](adr/0016-macos-capture-coreaudio.md)); other platforms use ffmpeg.

Because a networked speaker buffers audio, "now playing" events carry the **stream position** at which a track starts. The `/display` speaker reports its playback offset, so on-screen progress and animations line up with what people actually hear.

### Room stream (`internal/mixer`)

One `mixer.Mixer` per room. The room drives it with `Cue(next)`, `Skip`, `Pause` and `Resume`, and gets events back in order through `OnEvent`:
- `Started` and `Ended{Finished|Skipped, err}`;
- `Failed`, for an item that never produced audio;
- `Paused`/`Resumed`;
- `Stalled`/`Unstalled`, for a decoder underrun.

The mixer never calls back into the room for work. The room cues the next item after each `Started`.

**Audio path**
- Each item is decoded into its own ring buffer. A cued item starts decoding at once, so a skip doesn't wait for ffmpeg.
- One goroutine produces 20 ms blocks against the monotonic clock. After a stall it catches up rather than dropping time, so the stream clock (`StreamPos`: 48 kHz sample frames since start) tracks wall time.
- Transitions are gapless or an equal-power crossfade. The crossfade starts when the outgoing item has reached EOF and has no more than the crossfade length buffered, so durations are never trusted. A skip fades out over 10 ms.
- Idle, paused or external segments are silence (or a room's capture input), and the encoder never stops.
- `level=full` is the same stream before the room volume (pause still silences it), for someone listening on their own device. It has its own encoder, listeners and epoch.
- Encoding uses two ffmpeg libmp3lame processes per room, one at the room volume and one at full level (320 kbps CBR, 48 kHz, no bit reservoir). Every frame is 960 bytes and 1152 samples, and the encoder delay is 1105 samples. If the encoder stalls or dies, it is restarted, every listener is disconnected, and the stream **epoch** is bumped.

**HTTP**
- `GET /rooms/{id}/stream.mp3[?sid=…][&level=full]` sends an `audio/mpeg` stream with no ICY metadata and no Content-Length. A new listener gets about 1 s of burst, then live frames.
- A listener whose 5 s buffer fills, or whose write blocks for 5 s, is dropped. There are at most 32 listeners per stream.
- Response headers: `X-Kookbox-Stream-Pos` (ms) is the stream position of the first byte, and `X-Kookbox-Stream-Epoch` is the stream epoch.
- An `<audio>` element can't read headers, so `/display` passes a random `sid` and reads `GET /rooms/{id}/stream/anchor?sid=…` → `{firstFrameStreamPosMs, epoch, liveStreamPosMs, liveEpoch}`.
  - The heard position is `firstFrameStreamPosMs` + `audio.currentTime`. Frame positions already exclude the encoder delay, and Chrome's `currentTime` already allows for output latency, so no other correction is applied.
  - Track progress comes from the newest `Progress{atStreamPos, elapsed, running}` at or before the heard position: elapsed + (running ? heard − atStreamPos : 0). Each `Progress` also carries `atUnixMs`, the server time it was taken (the player stamps each event when it happens, not when the room handles it). Clients that don't hear the stream (phones) use it to count elapsed time from the server clock, which they estimate from fresh events' `atUnixMs` (replayed events are ignored). The mixer reports `elapsed` (frames of the item actually played) on every pause, resume, stall and recovery, so paused and stalled time is never counted.
  - `/display` re-reads the anchor every 30 s and reconnects when `liveStreamPosMs` − heard exceeds 4 s, when `liveEpoch` differs from its own epoch, or when the anchor is gone.
  - A `TrackChanged` without an entry carries the stream position where the room went idle, so the display stops showing a track (even a paused one that was skipped) once that point is heard.

**PCM sinks (`internal/sink`)**
- `Mixer.SubscribePCM` hands out the paced 20 ms blocks (after volume and pause) with their `StreamPos`. Up to 8 subscribers per room are allowed. A subscriber that falls 1 s behind is dropped, so it can't slow the mixer.
- `sink.Supervise` runs each sink, restarting it with backoff (250 ms doubling to 5 s). Each attempt opens the output first, then subscribes fresh, so a sink never replays a stale backlog. A `StreamPos` gap counts as a failure.
- **Snapcast** writes PCM to a snapserver `tcp://…?mode=server&sampleformat=48000:16:2` source. A write that blocks for 2 s fails. It polls `Server.GetStatus` on the control port every 10 s (and on notifications, coalesced to 1 s) and logs the stream's status and connected clients when they change.
- **Sound card** pipes PCM into `ffmpeg -f audiotoolbox` (macOS) or `-f alsa` (Linux). This keeps the binary CGO-free. A write that blocks for 2 s kills ffmpeg.
- **Sonos** (`internal/sink/sonos`) takes no PCM. It points the speaker's group coordinator at `/rooms/{id}/stream.mp3?k=<sink key>&level=full` over UPnP and polls it every 5 s: it restarts a stream lost to an outage, sends a new URL when the key or LAN address changes, and stands down when someone stops it on the speaker or plays something else there, until the room is paused and resumed. The room volume is the group's own volume while it plays the room: the sink sends room changes at once through `GroupRenderingControl`, reports the speaker's volume at every poll, and never sends one when it starts playing. The sink key lives in memory and is replaced when the room's stream key is rotated. When every sink of a room is a Sonos, the snapshot's `output_latency_ms` tells `/display` how far behind the stream to show now-playing.
- The PCM outputs lag the stream clock: Snapcast by its buffer (1 s by default), and ffmpeg by about 85 ms plus the device buffer. Aligning now-playing for them is a follow-up; `/display` reports its own offset.
- Config: `KOOKBOX_SINKS` (see the README). Two rooms may not share one output.

**Auth:** the stream is **not authenticated yet**. Device sessions will gate it.

**Config**
- `KOOKBOX_FFMPEG` is also used for encoding. Without ffmpeg, rooms advance on a timer and have no stream.
- `KOOKBOX_CROSSFADE` (e.g. `3s`, default gapless) applies to every room.

**Acceptance (dev Mac, M3 Max, 2026-12-16)**
- `make test-timing` measures skip latency (Skip → first new-track sample handed to the encoder, 50 runs each) and runs a 30 s soak. Skip latency p95 is 4 ms with the next item prefetched, and 45 ms with a cold cue (ffmpeg start-up). The budget is 100 ms.
- `make soak` runs the 2 h soak: real decode and encode, 3 HTTP listeners (one slow), a 3 s crossfade, and random skips and re-cues. It records drift, goroutines, heap, fds and ffmpeg children. Over 2 h (473 tracks, 107 slow-listener reconnects): max drift 21 ms (one block) with no trend, exactly 40 000 B/s per listener, 0 encoder restarts, 1 brief underrun, and flat goroutines (25–29), heap (5–8 MiB), fds (16–18) and ffmpeg children (≤ 3).

## Protocol surface

The details are in [ADR-0003](adr/0003-realtime-protocol.md). Everything is defined in `proto/kookbox/v1`.

- **Commands** (client → server, each gets exactly one `Result`): `JoinRoom{policyWindows?}`, `Request{trackRef|albumRef, dedication?, dedicatedTo?, locked?, nonAutoplay?}` (the recipient must be a room member other than the requester, not a display and not banned; with no text the dedication reads "This one's for you…"), `ClearDedication{entryId}` (the requester, or `moderate_dedications`, which moderators and owners hold; published as a `QueueUpdate` with reason `DEDICATION_CLEARED`, on the playing entry too), `Skip{entryId}`, `Vote{entryId, keep|skip}`, `Rate{track|node, stars, nowPlaying?}` (0–3 stars, 0 clears; an album or artist node rates each of its library tracks; answers how many tracks it set and, given `nowPlaying`, the caller's rating of that track), `SetTransport{paused}`, `SetVolume{0–100}`, `Search{query, filter, page, merged?, source?, ratedBy?}` (merged answers one `SearchGroup` per source usable in the room, library first), `Browse{node, offset, limit, seek?, filter, ratedBy?}` (an artist, album or loose-tracks node, or the artist list when empty; `seek` jumps to the first artist with that prefix). Search and Browse filters are all, recent, rated (any stars) and exactly 1, 2 or 3 stars; ratings are the caller's own, or `ratedBy`'s when that user has made theirs public (`DENIED` otherwise), and library tracks carry the rating the filter used, `ListCharts`, `GetChart{chartId, parentId?}` (needs a joined room the caller can join; a drill-down chart takes a user id or a track's library id as its parent, and its title fills `{0}` with the parent's name; equal values share a rank; track entries carry their public `TrackRef`), `Ban{user|track, until?, untilRoomMidnight?}`/`Unban{user|track}`, `SetPolicy{permission, room|role|user, spec|legacy|clear}`, `SetRoomTimeZone{iana}`, `SetRole`, `UpdateRoomTheme{skinId, tokensJson}` (needs `manage_room`; any invalid token rejects the whole update with `INVALID`, one `key: message` per line), `PutRoomEvent{RoomEvent}`/`DeleteRoomEvent{id}`/`ListRoomEvents` (need `manage_room`; a one-off `EventSpan` may carry wall-clock `startsLocal`/`endsLocal` (`YYYY-MM-DDTHH:MM`) that the server converts in the room's zone, and lists fill them back in; `ListRoomEventsResult` also names the zone and the room's wall clock now; `PutRoomEvent.createOnly` fails with `CONFLICT` instead of replacing an event with the same id; `onlyTags[]`/`neverTags[]` must be existing tags, and `limitLibrary` needs at least one), `ListTags`, `CreateTag{name, seasonal}`, `ApplyTags{targets[track|node], add[], remove[]}`, `TagSummary{targets[]}`, `RenameTag{from, to}`, `DeleteTag{name}`, `SetTagSeasonal{name, seasonal}` (library-wide; any member may list and summarise, only a server owner may change; tags are slugs; at most 500 targets expanding to 5000 live library tracks, 32 tags a track; renaming onto an existing tag merges, keeping its seasonal flag; renames and deletes rewrite events' tags and follow room tag filters; deleting a room's or event's last Only tag, or merging two tags that one filter splits between Only and Never, is `CONFLICT`), `GetRoomTagFilter`/`SetRoomTagFilter{only[], never[]}` (need `manage_room`; existing tags only, at most 32 per list, a tag in one list; answers with the filter and how many library tracks it lets the room draw now), `Search.tag`/`Browse.tag` keep library tracks carrying the tag and `Track.tags` lists a library track's tags; `SetTrackSeasons` is deprecated and always `INVALID`, `CreateInvite`, `CreateDeviceLink`.
- **Events** (server → client, `seq`-numbered per room): `Snapshot`, `TrackChanged{entry, startsAtStreamPos, myRating, previous}` (`myRating`, like `Snapshot.nowPlayingMyRating`, is filled in per connection by the gateway for the signed-in listener) (`previous` is a `TrackEnding{entryId, reason, by, byName, elapsedMs?}` saying how the last track left: played out, skipped, voted off, banned or failed; `elapsedMs` is set only when the stream player measured it), `QueueChanged{reason, by, byName, ops[]}` (reasons kept from the legacy enum), `PollStarted/PollVote/PollEnded/PollCancelled` (polls belong to queue entries and are carried on `QueueEntry.poll` in snapshots, with `startedBy` and `startedByName`; clients count down to `endsAt`, so there are no tick events), `TransportChanged{paused, by, byName}`, `VolumeChanged{volume, by, byName}`, `StallChanged{entryId, stalled, atStreamPos}`, `ProgressChanged{entryId, progress}` (from the stream player's start/pause/resume/stall/end; per connection with zero `seq` like `PolicyWindow`, only for clients that set `JoinRoom.progress`; a resumed join re-sends the last minute of stream progress, each in its place among the replayed events, so pauses missed across a track change are kept (if more were sent than are kept, the join gets a snapshot instead); `TransportChanged` is the request, published at once), `PresenceChanged{PresentUser{userId, name, avatar}, online}` (published when a user's first connection opens and when the last closes, after a 20 s reconnect grace; displays are never present; `online` for a present user updates their name or avatar), `MyRating{entryId, track, stars?}` (zero `seq`, per connection, sent to a listener on a resumed join and filled in by the gateway, so a rating made while away is caught up), `MemberChanged{userId}` (zero `seq`, not replayed: refetch the room's members after a role, membership or profile change), `RoomEventsChanged` (zero `seq`, not replayed, only for clients that set `JoinRoom.roomEvents`: refetch `ListRoomEvents` after an event is put or deleted, the time zone changes or the active set moves), `LibraryChanged` (debounced 1 s), `TagsChanged` (zero `seq`, not replayed, only for clients that set `JoinRoom.tags`: refetch tags and tagged listings after any tag write), `MusicAdded{tracks, album, artist}` (zero `seq`, not replayed, only for clients that set `JoinRoom.musicAdded`: tracks newly in the local library, netted per album against removals so moves and re-encodes say nothing, sent once additions have been quiet for 15 s or at most 2 min after the first; the first import of an empty library is not announced; `album`/`artist` are set when every addition shares them), `ThemeChanged{ResolvedTheme{skinId, tokens, fx, activeEventId, roomTokensJson}}` (only when the resolved theme changes), `Banned{ban}`/`Unbanned{target, by, byName}` (an empty `by` means the ban expired; `BanInfo` carries `by` and `byName`), `Toast`. The snapshot also carries `paused`, `volume`, `stalled`, the now-playing `Progress`, when idle an `IdleBoundary{atStreamPos, ending, entry, progress}` saying where the stream went idle and how its last entry left (so a lagging speaker keeps that entry until it hears the boundary, and a resync retires it as the server saw it), the active bans, the resolved theme and who is present.
- **PolicyWindow** (per connection, only when `JoinRoom.policyWindows` asked for it; zero `seq`, never replayed): the complete map of the user's `request_track`, `request_album`, `vote` and `skip` windows, each `{allowed, limited, remaining, limit, windowMinutes, resetsAt?, nextChangeAt?, retryAt?}`. It is sent after every snapshot or resume, after the user's charged commands, on policy, membership or time-zone changes, and at the next reset or rule change. See [ADR-0013](adr/0013-quota-policy-details.md).
- **Errors**: `DENIED`, `QUOTA{retryAt}`, `BANNED{until}`, `INVALID`, `UNAVAILABLE{source}`, `CONFLICT`.

### Room themes ([ADR-0012](adr/0012-skins-themes-and-events.md))

- The skins are Dart code, so the server works from their schemas exported to `internal/theme/skins/<id>.json` (`make skin-schemas`). A client test fails when an export is stale.
- `internal/theme` validates a room's token overrides against its skin's schema and resolves `skin defaults ← room theme ← events` (priority ascending, id descending on ties). `testdata/theme/resolve_cases.json` is run by both the Go and the Dart resolver, so they agree.
- Each room's skin and overrides are stored in `room_themes`. Writes are strict. Loading is lenient: an unknown skin falls back to `neo-gel` and stale tokens are dropped with a warning, so a theme saved by an older build still loads.
- Events (`room_events`) are a token patch, FX and season tags with a priority and either one span or a yearly window of days in the room's time zone. The room actor keeps one timer for the next start or end (and the next local midnight when a track has a yearly window), recomputes the active set when it fires or when an event, the skin or the time zone changes, and publishes `ThemeChanged` only if the resolved theme moved. The editor works from `roomTokensJson`, so saving during an event never keeps the event's tokens.
- When the active season tags change, queued filler that is out of season is redrawn in place, and on gaining tags the filler after the first two is redrawn too so seasonal tracks come up soon. Requests are never touched. Changing a room's tag filter reseasons the same way; filler outside the filter is always removed, even a separator nobody can replace. `seasonShare` is the chance that a filler draw tries tracks carrying one of the active season tags first. A tag write makes every room reload its events and reseason its queue.
- **Event limits.** The highest-priority active event with a tag filter decides the filler filter and, with `limitLibrary`, narrows library search, browse and requests to it. `librarySearchOnly` on any active event leaves remote sources out of search and refuses tracks not yet in the library. While a remote source is still searchable its tracks stay requestable, whatever their tags. An album request adds the tracks that are allowed. `ResolvedTheme.libraryLimit` tells clients what applies, and the room enforces it on each request (`DENIED`). Requests already queued stay.
- **Contrast.** Each skin declares contrast pairs, exported with its schema: a foreground token (with alpha) over translucent layers on an opaque base, and a WCAG 2 minimum (4.5 for text, 3 for UI parts). `internal/theme` checks them on every theme and event write against every set of events that can be active together (a sweep of the schedule boundaries until a year after the last one-off ends). A write is rejected with `INVALID` (`christmas+party: Dedications is 2.10:1, needs 4.5`) unless each failure it leaves was already there, at least as bad, on the same pair under a subset of the same events (and the same skin), so a stored failure never blocks a repair but never excuses a new one elsewhere; deletes and disables always pass. A translucent base is judged at its worst (opaque, over black or over white), since a shader paints it opaque but a button lets the surface through. Album-art blobs are dynamic, so the check is a token-level approximation. `testdata/theme/contrast_cases.json` keeps the Go and Dart maths in step. Skin defaults and the presets must pass every pair.
- `/admin/:room` (members with `manage_room`, and the server owner) edits the theme with a live preview and the same contrast check, and schedules events (see [client.md](client.md)).
- High contrast is applied by the client on top of the server's theme.

## Persistence ([ADR-0005](adr/0005-persistence-sqlite.md))

There is one SQLite file in `/data`. It holds tables for users, devices, memberships, rooms, themes, events (theme events), tracks, albums, artists, ratings, bans, policies, invites, the queue (persisted so a restart resumes where it left off), shuffle-bag state, and an **append-only `play_events` log**. Charts and stats are queries over `play_events`, which replaces the legacy stored procedures and counters. Full-text search uses FTS5.

The room actor writes `play_events` in the same transaction as the queue change it records. `user_id` is who acted and `subject_user_id` whose request it was (or who was banned):

| kind | written when | user | subject | data |
|---|---|---|---|---|
| `requested` | a request is accepted (one row per album track) | requester | requester | `dedication`, `locked` |
| `played` | an entry starts | | requester, empty for filler | `duration_ms` at start |
| `skipped` | an upcoming entry is skipped, or the playing one actually leaves after a skip | skipper | requester | `current` |
| `voted_off` | the same, for a poll that voted it off | poll starter | requester | `keep`, `skip` vote counts |
| `banned` | a user or track is banned | banner | banned user | `until` (ms or null) |
| `rated` | a rating in a joined room (one row per track) | rater | rater | `stars` |

Charts are defined in code in `internal/store/charts.go`. The Narky Chart's tears are a user's requests that someone else skipped or voted off, divided by the seconds their requests played (at least 1 s).

The store lives in `internal/store`. The database is `$KOOKBOX_DATA/kookbox.db` (default `data/`, `/data` in Docker). Migrations are embedded `internal/store/migrations/NNNN_name.sql` files, applied in order at startup and tracked by `PRAGMA user_version`. They are forward-only: never edit a migration that has shipped, add the next number instead. Queries live in `internal/store/queries` and are generated into `internal/store/db` by `make gen-sql` (CI runs `make check-sql`). Tracks are tombstoned (`removed_at`), never deleted, because `play_events` references them. Artist and album identity uses Go-computed keys (`store.NameKey`: NFC, Unicode case fold, collapsed whitespace), so "Beyoncé" and "BEYONCÉ" are one artist. Migrations can register a Go step that runs in the same transaction (`postSteps` in `migrate.go`).

### Local library

`internal/library` scans the roots in `KOOKBOX_MUSIC` (an OS path list). Unset means no local library: previously indexed local tracks are tombstoned at startup, so rooms and search stop offering them, and they come back on the next scan, and `internal/source/local` serves them as the `local` MusicSource. Details and the measured scan budget are in [music-sources.md](music-sources.md#local-files).

- `KOOKBOX_FFMPEG` and `KOOKBOX_FFPROBE` override the binaries found on `PATH`. Without ffmpeg, local tracks can't be decoded. Without ffprobe, m4a/ogg/opus durations stay unknown.
- The server serves immediately and scans in the background. Shutdown waits for the scan to stop.
- The scan state is the `local_files` table (path, size, mtime, needs-probe).
- `tracks.source_ref` is the file's absolute path.

## Security

- No secrets in the repo. Configuration comes from env and `/data/config.yaml`, and the Spotify refresh token is stored in the DB, **sealed** (AES-256-GCM) with `KOOKBOX_SECRET_KEY` from env, or else a `secret.key` generated in the data directory. The Spotify Client ID is entered in the app and stored in the DB (env may override it); with PKCE there is no client secret.
- Device sessions are random 256-bit tokens, stored hashed, in `HttpOnly; Secure; SameSite=Lax` cookies. The WebSocket authenticates with the same cookie and is checked against `Origin`.
- Navidrome API keys and Spotify tokens never reach the browser. The server proxies audio and art.
- Rate limits per device and per IP on auth endpoints. Join QR tokens are short-lived and limited in uses.

## Non-functional targets

- **Reference host for now: the dev Mac** (Apple silicon, macOS). The server must also run on a home Linux box or a Raspberry Pi (arm64) with 2+ rooms, 30 listeners and a 50k-track library. CI cross-compiles linux/amd64 and linux/arm64 from day one, and the Pi targets get confirmed when hardware is available.
- **Toolchain (2026-12-16):** Go 1.27.5, Flutter 3.50.3 (Dart 3.14.3), buf 1.76.0. Flutter is the shared SDK at `~/development/flutter`, also used by wordgame.
- **Clients are web only:** phones and desktops use the Flutter web (wasm) build in the browser, installable as a PWA. There are no native mobile apps.
- A skip or vote result is visible on every client within 200 ms on a LAN.
- A server restart resumes the room within 5 s: same queue, and the current track restarts from its start.
- `kookbot` soak test: 50 bots for 1 hour, with no goroutine leaks (Go 1.27 goroutine-leak profile) and no unbounded memory.

## Sources

- Go 1.27 release (2026-08-19): <https://go.dev/blog/go1.27>, notes <https://go.dev/doc/go1.27>
- Go 1.26 release (2026-02-10): <https://go.dev/doc/go1.26>
- Relic 1.0 / Dart server options: <https://pub.dev/packages/relic>, <https://dart.dev/server>
- Flutter 3.50 (2026-11-11), wasm support matrix: <https://docs.flutter.dev/release/whats-new>, <https://docs.flutter.dev/platform-integration/web/wasm>
- See [music-sources.md](music-sources.md#sources) and [client.md](client.md#sources) for topic-specific sources.
