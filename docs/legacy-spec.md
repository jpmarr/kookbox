# kookbox: legacy functional spec (keep / change / drop)

The original **Chewnz / kook|BOX** (.NET 4 WinForms, about 2008–2016) and the 2016–17 .NET Core rewrite (`git show 054aac7~1`) were recovered on 2026-12-16. This document records what they did and decides, rule by rule, what the reboot **keeps**, **changes** or **drops**.

> **Security:** the legacy source tree contains plaintext Spotify credentials and an embedded libspotify app key. Nothing from the legacy configuration, keys or binaries may be copied into this repository.

Legend: ✅ keep as-is · 🔁 keep, but change · ❌ drop

---

## 1. Concept

A **room** plays music continuously. When nobody has asked for anything, it plays a random shuffle of the room's library ("autoplay" filler). Anyone in the room can **request** tracks, which jump ahead of the filler. The room can **vote** a track off, **rate** tracks, **dedicate** requests to each other, and watch **charts** of who requested what. Admins can **ban** users and tracks and set **request quotas** that vary by time of day.

| Rule | Verdict | Notes |
|---|---|---|
| Single server, one shared queue | 🔁 | Becomes multi-**room** (the 2016 rewrite's `IRoom`). Each room has its own queue, library view, theme and policy. The MVP ships with one default room. |
| The library grows from everyone's requests | ✅ | Tracks requested from a streaming source are added to the room library and record who added them. They can be added as non-autoplay. |

## 2. Domain model

| Legacy concept | Verdict | Reboot |
|---|---|---|
| Track (id, name, duration, album, artist, Source = file path or Spotify URI, AutoPlay, banned+expiry, added date, seasonal window) | 🔁 | `Track` holds a **source-qualified ref** (`local:…`, `subsonic:<server>/<id>`, `spotify:track:…`) plus metadata, ISRC where known, `autoplay`, `addedBy`, `addedAt`, and an optional `seasonal` window. A **seasonal** track can also be tied to a room *event* (see the event themes in [client.md](client.md)). |
| Artist > Album > Track tree; flat search rows | ✅ | The same tree, served as paged results. |
| QueuedTrack: type JukeBox (filler) or Request; requester, dedication, comment, poll, locked | ✅ | `QueueEntry{kind: filler|request, requestedBy, dedication?, poll?, locked}`. |
| Poll: 30 s, voters for/against, requester | ✅ | Same, and the duration is configurable per room. |
| Rating 0–3 stars per user per track; rating an artist or album applies to all its tracks; public or private | ✅ | Same. |
| User: name, display name, avatar, permissions, banned+expiry, public ratings, description | 🔁 | Global identity (`User`), plus per-room `Membership` (role, ban, policy overrides). There is no Windows identity and no password. See [ADR-0006](adr/0006-auth-device-links-and-qr.md). |
| 20 permission actions | 🔁 | Kept as a flat permission set, but grouped into **roles** (`listener`, `dj`, `moderator`, `owner`) with per-user overrides. Chat is dropped. `RequestConsecutiveArtistTracks` and `RequestLocked` survive. |
| Policy: time-sliced quota DSL (`Mon-Fri;08:00-17:30;allow,2,60|;;disallow`) | 🔁 | **Same semantics** (the most specific rule wins, with a sliding-window quota), but stored as structured JSON/YAML. A parser accepts the legacy string form for import and tests. See [ADR-0011](adr/0011-quota-policy.md). The parser keeps legacy's inclusive end minute (`17:30` runs to 17:31). Legacy compared the effect with `allowed`, so a bare `allow` denied; both spellings now allow ([ADR-0013](adr/0013-quota-policy-details.md)). |
| User and track bans with expiry (single timer) | 🔁 | Same. Expiry runs on the room actor's timer wheel instead of a global timer. |
| Charts: SQL table of named queries, drill-downs, the "Narky Chart" | 🔁 | Charts become code-defined queries over the **play event log**, with the same drill-down (parent id) model. The Narky Chart (*"X is shedding, on average, N tear(s) per second"*) **stays**. |

## 3. Jukebox rules

Legacy constants: upcoming queue length 20, poll 30 s, at least 1 vote against to skip, volume 0–100 (initial 50), 250 ms start delay.

| Rule | Verdict | Notes |
|---|---|---|
| Keep 20 upcoming; `Next()` stops the current track, cancels any poll, plays queue[0], then refills | ✅ | Length is configurable per room (default 20). |
| Filler pick: random among autoplay, not played this cycle, not banned, within its seasonal window; the cycle resets when exhausted (whole-library no-repeat shuffle) | ✅ | Implemented as a persisted **shuffle bag** per room. Skipped or voted-off tracks count as played. Optional future **weighting** by rating (*needs-decision*, post-MVP). |
| Requests go after the last existing request and ahead of all filler (FIFO among requests) | ✅ | |
| No consecutive same-artist requests: push past neighbouring same-artist requests, inserting a different-artist filler if needed; a permission bypasses this | ✅ | Unit-tested as a pure function. |
| Requesting a track that is already upcoming as filler removes the filler copy | ✅ | |
| Reject requesting the playing track, or one that is already requested | ✅ | |
| Album request = request every track (consecutive-artist rule ignored) | ✅ | |
| Requesting from a streaming source auto-adds it to the library (optionally as non-autoplay) | ✅ | |
| Locked requests need `RequestLocked` and can't be voted on | ✅ | |
| One comment/dedication per request (default text "This one's for you…") | ✅ | Dedications get first-class UI (speech balloon and toast). |
| Skip (current or upcoming) needs `Skip`; success is not answered directly | 🔁 | Commands **always** get an explicit result (ok, denied or quota-exceeded with retry time). The legacy "silent success" made the UI guess. |
| Votes: the first vote opens a 30 s poll; starting one needs `Vote` (quota applies), joining is free; one vote per user; the requester automatically counts as a vote to keep; a majority against (≥1) votes it off, and a tie keeps it; a track change cancels the poll | ✅ | Exactly these rules, as a pure function with table tests. |
| Transport play/pause needs a permission and records who did it; source stalls are surfaced | ✅ | Stall detection is per **player**. |
| Stats: played/requested/skipped/voted rolled up to album, artist and user | 🔁 | Derived from an append-only **event log** rather than counters held in stored procedures. |
| TrackChanged carries each listener's own rating | ✅ | Per-connection projection. |
| New-music notifications debounced 1 s | ✅ | |
| Banned users can still Rate, Search and Browse | ✅ | |
| A user only shows offline when their last connection closes | ✅ | Presence = number of connections > 0, with a grace period for reconnects. |

## 4. Wire protocol and auth

| Legacy | Verdict | Reboot |
|---|---|---|
| Custom TCP framing, 21-byte header, UTF-16 strings, reflection-registered messages, Deflate | ❌ | WebSocket carrying **protobuf** envelopes, with a versioned schema and code generated for Go and Dart. See [ADR-0003](adr/0003-realtime-protocol.md). |
| Command / Response / Notification with correlation ids and status (Succeeded/Failed/Denied/Restricted) | 🔁 | The same three message kinds, plus a typed error (`DENIED`, `QUOTA`, `BANNED`, `INVALID`, `UNAVAILABLE`) and a retry-after time. |
| Ordered handling for TrackChanged / QueueChanged / Vote | 🔁 | All room state changes come out of the single room actor as **sequence-numbered events**, so they are ordered by construction. Clients resync from a snapshot when they detect a gap. |
| Message catalogue (Logon, TrackChanged, QueueChanged{reason…}, Skip, Volume, Request, Vote, Search, Expand, Charts, Policies…) | 🔁 | Re-modelled as the protobuf services and events listed in [architecture.md](architecture.md#protocol-surface). QueueChanged reasons are kept as an enum. |
| MD5 challenge auth, no TLS, NULL password = no check, Windows identity | ❌ | Device links, QR codes and optional passkeys over HTTPS ([ADR-0006](adr/0006-auth-device-links-and-qr.md)). |
| Client buffers notifications until logged in | 🔁 | The client gets a **snapshot** on join, then deltas with sequence numbers. |

## 5. Music sources and library

| Legacy | Verdict | Reboot |
|---|---|---|
| Local directory scan (mp3/wma), 2 s debounced file watcher, artist/album from folders then tags | 🔁 | Tags first, folders as a fallback. Formats: mp3, flac, ogg/opus, m4a/aac. WMA is dropped. The debounced watcher is kept. |
| Spotify via libspotify; search merged with the local library; requested tracks copied into the library | 🔁 | libspotify ❌ (discontinued). Spotify returns as **Spotify Connect control** of the host's own device ([music-sources.md](music-sources.md)). Merged search is kept, with results grouped by source. |
| Client library filters: All, Recently added (7 d), Rated, 1/2/3★, another user's (public) ratings, Search | ✅ | |

## 6. Client UX (recreate the feel, not the 2008 look)

| Legacy element | Verdict | Reboot |
|---|---|---|
| Borderless window titled "kook|BOX" | 🔁 | Web app (installable PWA), with the kook|BOX wordmark kept. |
| Toolbar built from the user's permissions | ✅ | |
| Accordion tab bar (Playlist / Music / Users / Charts): icon only when inactive, the active tab expands with a label and dropdown, 150 ms slide, keyboard shortcuts | ✅ | |
| Soft gradient surface with scanline texture | 🔁 | Becomes a shader-driven, theme-controlled background ([client.md](client.md)). |
| Back/forward history | ✅ | Implemented as router history. |
| Status overlay (play/pause/volume/stall glyph plus the avatar of whoever caused it, fading after 1.5 s) | ✅ | |
| Tween engine with **retargeting** (a new animation on the same property starts from the current value); easings InOutSine/InOutCubic/Bounce/Elastic/OutBack; 500 ms standard, 400 ms for polls | ✅ | This is the core of the motion system ([client.md](client.md#motion-system)). |
| Tile recipes: new tile fades in and grows, comment and avatar slide in with OutBack; played tiles shrink to 35 px at half alpha; playing tile grows with a bounce; a won poll collapses; chart entries slide in with OutBack | ✅ | |
| Glossy gel highlight frames; 32 px rounded avatars with a white frame and shadow; yellow speech balloons for comments | 🔁 | The "neo-gel" default skin. |
| PlayQueue: 35 px tiles, playing tile 70 px and sticky; 2 played tracks kept dimmed; detail line; requester avatar or autoplay icon; skip/lock overlays; yellow progress bar; 3-star click-drag rating | ✅ | |
| Poll pie: one wedge per vote (green keep, red skip) with a silver countdown pie | ✅ | Signature element, rebuilt with a shader and particles. |
| Tooltips: poll outcome prediction; history ("Skipped after Xm by Y"); "Due to play at HH:MM"; locked notice | ✅ | |
| Context menus: Information, Find in Library, Skip, Vote…, Requests chart | ✅ | |
| Library tree: queued badge, "New" overlay, banned in red, type-ahead, lazy "Fetching…" nodes | ✅ | |
| Users view (Connected/Offline, ban, permissions, requests chart); Charts view (big outlined rank numbers, slide-in) | ✅ | |
| Toasts: avatar + title + detail; 2 s (6 s with actions); hover pauses; "n of m" queue; vote toasts jump the queue | ✅ | |
| Quota strip with countdowns computed on the client ("You can request in 12:34", "N requests left", "unlimited until 5:30 PM") | ✅ | The server sends the evaluated policy window so the client can count down without polling. |

## 7. Dropped outright

- ❌ Committed secrets, MD5 auth, no TLS.
- ❌ libspotify, the reverse-engineered "Fistify" client, librespot-style approaches.
- ❌ Business logic in SQL stored procedures.
- ❌ Duplicated messaging code and the untyped binary protocol.
- ❌ Multithreaded mutation of jukebox state ([ADR-0004](adr/0004-room-actor.md)).
- ❌ Chat (unfinished in the legacy code; out of scope).

## 8. Kept tooling idea

- ✅ **Whiplash** bots become a Go soak tester (`cmd/kookbot`), e.g. *CrazySkippingGimp* (skips every 750 ms) and *LemmingRequesterGimp* (requests randomly up to once a second). It runs in CI against the room actor.
