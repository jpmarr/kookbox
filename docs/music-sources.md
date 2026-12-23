# Music sources and playback strategy (Dec 2026)

Status: MVP set **accepted by the user on 2026-12-16**: local files + Navidrome/OpenSubsonic + Spotify Connect. Research date: 2026-12-16. Every external claim is linked in [Sources](#sources). This is not legal advice; re-check the Spotify terms after **7 Jan 2027**.

## 1. Abstractions ([ADR-0008](adr/0008-music-source-and-player-abstractions.md))

The 2016 rewrite merged "where music comes from" and "where it plays" into `IMusicSource.RequestPlayerAsync`. The reboot separates them, because sources and outputs combine in many ways (a Navidrome track can play in a browser tab, on Snapcast or on a Chromecast), and some sources can only play on specific outputs (Spotify only on a Connect device).

```go
// Catalogue: search, browse and resolve tracks. Knows nothing about speakers.
type MusicSource interface {
    ID() string                          // "local", "subsonic:home", "spotify"
    Capabilities() SourceCaps            // Search, Browse, Art, ISRC, Delivery
    Search(ctx, q Query, page Page) (Results, error)
    Browse(ctx, node NodeRef, page Page) (Results, error)
    Resolve(ctx, ref TrackRef) (Track, error)
    Art(ctx, ref ArtRef) (io.ReadCloser, string, error)
    Delivery() DeliveryKind              // AudioStream | ExternalDevice
    // AudioStream sources only:
    Open(ctx, ref TrackRef, offset time.Duration) (AudioReader, error)
}

// Output: where sound comes out. The room drives exactly one per segment kind.
type Player interface {
    ID() string
    Kind() PlayerKind                    // RoomStream | ExternalDevice
    Accepts(d DeliveryKind) bool
    Play(ctx, item PlayItem) error       // RoomStream: the mixer pulls AudioReader; Device: remote play
    Pause(ctx) error; Resume(ctx) error; Stop(ctx) error
    SetVolume(ctx, v int) error
    Events() <-chan PlayerEvent          // Started, Position, Ended, Stalled, Unstalled, Error
}

// Outputs that consume the room stream (they don't decide what plays):
// PCM sinks (internal/sink: Snapcast, server sound card) take the mixer's paced PCM via Mixer.SubscribePCM.
type Sink interface { Name() string; Run(ctx, subscribe Subscribe) error }
// URL sinks (later: Chromecast, Sonos, OwnTone) will point the device at /rooms/{id}/stream.mp3.
```

- **Two playback models:**
  1. **Room stream:** `AudioStream` sources feed the **mixer**, which crossfades and encodes one continuous stream per room. *Sinks* (browser speaker tab, Snapcast, later Chromecast/Sonos/AirPlay) consume it.
  2. **External device:** `ExternalDevice` sources (Spotify) are played by a device player that remote-controls hardware we don't own the audio for.
- The room's **timeline** switches between models per track, with hard cuts at model boundaries.
- A source can be used for requests in a room only if that room has a player that accepts its delivery kind. For example, a room with no Spotify Connect device simply hides Spotify results.
- **Track identity:** `TrackRef` is source-qualified. A local track's id is its library id; every other source's id is the source's own id, including tracks already in the library. ISRC is captured when available and drives the "also on" note in search. The queue treats tracks with the same ISRC as one song: requesting one release replaces the shuffle filler of another, and a song that is playing or already requested can't be requested again as another release. Each copy plays from its own source.

## 2. Candidate matrix

| Candidate | Type | Legality / ToS for a private group jukebox | Cost | Accounts needed | Dev-mode / quota limits | Search API | Playback control | Verdict |
|---|---|---|---|---|---|---|---|---|
| **Local files** | Source (stream) | ✅ your own files, private use | Free | None | None | Our index (FTS5) | Full (mixer) | **MVP** |
| **Navidrome / OpenSubsonic** | Source (stream) | ✅ self-hosted | Free | One API key for the server | None | `search3` | Full (proxied `stream.view`) | **MVP** |
| **Spotify (Connect control)** | Source (external device) | ⚠ Personal tier is for "personal, non-commercial" projects; no use in a business venue; no mixing or overlapping with other audio (III.7); III.4 single-source-to-many-listeners is a grey area for a home party | Host needs Premium | **Only the host** authorises; listeners never touch Spotify | Personal tier: owner + 5 users, one client ID per developer, search capped at **10 results**; Business tier needs a verified registered business | Web API `/search` (10 per page) | Web API player endpoints on the host's Connect device | **MVP** (spike first) |
| Spotify Web Playback SDK | Player (browser) | As above | Premium | Host | `connect()` reported to hang for dev-mode/Personal apps (2026, unanswered) | n/a | Browser | **Reject** (re-test later) |
| librespot / go-librespot | Source+player | ❌ against ToS; audio keys refused for newer accounts | n/a | n/a | n/a | n/a | n/a | **Reject** |
| **Jellyfin 12** | Source (stream) | ✅ self-hosted | Free | API key (new `Authorization: MediaBrowser` header only) | None | Yes | `/Audio/{id}/universal` | **Post-MVP** |
| Plex | Source (stream) | ✅ but remote streaming now needs Plex Pass / Remote Watch Pass; reportedly extended to third-party apps Sept 2026 | Plex Pass for remote use | Plex account token | Unclear; "no new API" | Yes | LAN stream | **Defer** |
| Apple Music (MusicKit JS) | Source + browser player | ⚠ "users must initiate playback"; MusicKit JS only as a standalone library; venue/kiosk use unconfirmed by Apple (Oct 2026) | $99/yr developer + host subscription | Host | n/a | Apple Music API | Browser only | **Spike later** |
| YouTube (IFrame embed) | Source + browser player | ⚠ player must be visible (≥200×200), no background or audio-only playback, no altering the player | Free API key | None | 10k units/day; search in its own bucket (default 100 calls/day since 1 Jun 2026); cache aggressively | Data API v3 | Visible embed in `/display` | **Reject** (host decision, 2026-12-19: the only compliant form, a visible player with ads on `/display` alone, isn't worth it) |
| TIDAL | Source | Consumer terms are personal and non-commercial; playback only via the TIDAL Player SDK | Host subscription | Host | Beta; full-length web playback still not shipped (Nov 2026) | JSON:API catalogue | SDK only | **Reject for now** |
| Deezer | Source | New API apps closed to individuals (Oct 2025 – Mar 2026) | — | — | — | — | — | **Reject** |
| SoundCloud | Source (stream) | API keys only with paid Artist Pro (Nov 2026) | Artist Pro | Host | Unverified ~15k streams/day | Yes | Stream | **Optional later** |
| Audius | Source (stream) | Independent catalogue; terms not yet checked | Free API key | None | Free plan | Yes | Plain MP3 with range support | **Optional later** (cheap add) |
| **Browser speaker tab** (`/display`) | Sink | ✅ | Free | Signed-in display device | Autoplay needs one gesture (or a kiosk flag) | — | Our WS | **MVP** |
| **Snapcast** | Sink | ✅ | Free | — | — | — | JSON-RPC; we write PCM over TCP | **MVP** (synced multi-room) |
| Server sound card | Sink | ✅ | Free | — | — | — | oto/ALSA, or ffmpeg/aplay | **MVP-adjacent** (cheap) |
| Chromecast | Sink | ✅ Default Media Receiver plays HTTP MP3/AAC/FLAC/Opus | Free | — | — | — | Cast protocol (go-chromecast) | **Post-MVP** |
| Sonos (local UPnP) | Sink | ⚠ unofficial; `x-rincon-mp3radio://` with the room stream and concrete DIDL; plain http(s) or a wildcard MIME gives error 714 (2026) | Free | — | — | — | UPnP/SOAP | **Go** (live-tested on S2 98.1: the room stream plays unchanged, ~4 s delay; [report](spikes/sonos-upnp.md)) |
| Sonos (official Control API) | Sink | ✅ but cloud only; `loadStreamUrl` only takes live streams; needs a public HTTPS URL in practice; sessions can't be auto-reclaimed | Free | Sonos account + app registration | — | — | Cloud REST | No-go for now |
| AirPlay 2 | Sink | ✅ via an OwnTone sidecar (29.1.1, 2026) | Free | — | — | — | OwnTone API | **Later** |

## 3. MVP set (accepted)

1. **Local files**: scan with `dhowden/tag` (MP3, MP4/M4A/ALAC, OGG, FLAC), folder names as a fallback, debounced watcher. Decode with **ffmpeg** (a subprocess, shipped in the Docker image and required on bare installs). It covers every format and resampling, which keeps the Go code small.
2. **Navidrome / OpenSubsonic**: OpenSubsonic **API-key auth** (don't also send `u`), `search3`, browse, `getCoverArt`, and server-side `stream.view` (format, maxBitRate). Keys stay on the server. Implemented with a thin client; see [Navidrome / OpenSubsonic](#navidrome--opensubsonic).
3. **Spotify Connect**: a Personal-tier app registered by the host. The host authorises once (OAuth PKCE, scopes `user-read-playback-state user-modify-playback-state`, plus `playlist-read-private playlist-read-collaborative` for playlist import), and the server keeps the refresh token encrypted. The server searches (10 results per page; paginate) for tracks, artists and albums, opens an artist's albums and singles and an album's tracks on demand, and plays on a **chosen Connect device** in the room (the Spotify desktop app on the `/display` box, a Spotify Connect speaker, a Sonos with Connect…). Track end is detected by duration timers plus `GET /me/player` polling, backing off within rate limits. Boundaries are hard cuts. Requested Spotify tracks are added to the room library like the legacy Spotify behaviour.
4. **Outputs**: the `/display` browser speaker tab (plays `stream.mp3`), **Snapcast** (the mixer writes PCM to snapserver over TCP for synced multi-room) and, cheaply, the server sound card. The sound card goes through an ffmpeg output device (AudioToolbox on macOS, ALSA on Linux) rather than oto: ffmpeg is already required, and oto needs cgo for ALSA. Both are configured per room with `KOOKBOX_SINKS`.

**Room stream encoding:** MP3 (320 kbps CBR) by default, which is universally playable and later works with Sonos `x-rincon-mp3radio` and Chromecast. Ogg/Opus is optional once browser support is confirmed on target devices.

### Spotify

- **Why Connect and not the Web Playback SDK?** The SDK's `connect()` is reported to hang for dev/Personal apps, and it would put Spotify audio in our browser tab, inviting a III.7 mixing violation. Connect keeps Spotify playback inside Spotify's own app.
- **Policy guard rails built into the product:** (a) no crossfading or ducking across Spotify boundaries; (b) the room setting "venue / commercial use" disables the Spotify source; (c) only the host authorises, so the five-user cap is never hit; (d) a terms-version check in the admin UI linking to the policy, re-reviewed after 7 Jan 2027.
- **Spike result (2026-12-17): go.** See [spikes/spotify-connect.md](spikes/spotify-connect.md). Control latency is under a second, the gaps at each boundary are about 0.5–0.9 s, there is no autoplay bleed, and no 429s occurred. The real source must:
  - follow relinked track URIs;
  - detect the end from progress, which freezes about 1 s before `duration_ms`;
  - validate the granted scopes on every refresh (grants accumulate per app, so use a dedicated app);
  - prompt the host to re-link every 180 days;
  - stop on `QUOTA_EXCEEDED`.

  The 10-result search cap is documented but not yet enforced.
- **Implementation (2026-12-17):**
  - The server owner links through the web, with a callback at `/api/spotify/callback` (`KOOKBOX_SPOTIFY_REDIRECT_URI`; Spotify accepts only HTTPS or a loopback IP).
  - The refresh token is sealed with AES-256-GCM using `KOOKBOX_SECRET_KEY`, or else `<data>/secret.key`, which is generated on first start (mode 600, written to a temp file and linked into place so racing starts agree).
  - The server owner enters the client ID in the Spotify sheet (`PUT /api/spotify/client`). It is stored in `spotify_account.client_id` and used at once. `KOOKBOX_SPOTIFY_CLIENT_ID` overrides it and makes it read-only. Changing it unlinks in the same transaction as the update, bumping the generation so a consent already under way for the old app can't be installed. Each link records the client ID it was issued to (`linked_client_id`). A token issued to a different app than the current one needs linking again.
  - One room at a time drives the account's Connect device.
  - Search fetches limit=10 pages.
  - Search and track lookups send no `market`: `market=from_token` needs the `user-read-private` scope, which Kookbox does not request. Spotify still applies the account's country. A track unavailable there can appear in search and then fail at play, and the room skips it.
  - Playlist import ([ADR-0014](adr/0014-spotify-playlist-scopes.md)): the server owner imports one of the linked account's own or collaborative playlists (`GET /api/spotify/playlists`, `POST /api/spotify/imports`, polled at `GET /api/spotify/imports/current`). Personal-tier apps get no items for other playlists. One import runs at a time, 100 items a page, stopping on `QUOTA_EXCEEDED` and keeping what it added. New tracks are admitted with filler on; tracks already in the library keep their filler setting; the chosen tags go on all of them. Links without the playlist scopes keep playing.
  - Requested tracks fill background play like any other source's (board decision, 2026-12-18). A room draws them only while it can play Spotify: it needs a device, a linked account that doesn't need relinking, no quota rest, and no venue flag. Otherwise the draw falls through to other sources, and Spotify fillers not yet started are taken out of the queue. Rooms are told when any of these change, including when a quota rest ends. Migration 0022 turned autoplay on for Spotify tracks admitted earlier, including any requested with `non_autoplay`, which can't be told apart.
  - Each track carries a link to open.spotify.com for attribution (Policy II.4).
  - **Attribution in the client (checked against the [design guidelines](https://developer.spotify.com/documentation/design) and [policy](https://developer.spotify.com/policy) on 2026-12-18):**
    - Every track row (library, search, queue, history, now playing, the display hero) shows a badge for its source. Spotify tracks get Spotify's own icon, drawn from the path in Spotify's official icon download.
    - The guidelines allow the icon alone "if you do not have enough room for the full logo", and browsing and playing views may use "the Spotify logo or icon".
    - The icon is never smaller than 21 px (the digital minimum). It is pure white on dark themes and pure black on light ones. The green version is allowed only on pure black or white, which no skin background is. It is never recoloured, faded or placed over artwork. History rows dim their own content, but the mark stays at full strength.
    - The mark has half its height of clear space on each side. Rows are shorter than icon plus clear space vertically, so above and below it there is only the row's own background.
    - Link-back: metadata "must always link back to the Spotify Service". The link must be "accessible", and must point to the specific item. Neither page requires the link on the row. The track info popup (from any row's menu) has an "Open Spotify" button that opens the track's open.spotify.com page. That page opens the app if it is installed and the web player otherwise, so "GET SPOTIFY FREE" isn't needed. To be safe, the row badge itself is also a link (tooltip "From Spotify · Open Spotify", keyboard-activatable).
    - The policy page says "Effective as of 7 January, 2027"; re-read it with the risks below.
  - The router holds Spotify back for `KOOKBOX_SPOTIFY_HANDOVER` after streamed audio ends. It starts streamed audio only after Spotify confirms the device has stopped, including when a Spotify start is withdrawn. While Spotify can't be reached the handover stays blocked. If Spotify refuses to answer (quota, lost link), it stays blocked until the track would have ended.
  - A Play that Spotify accepted but that lands after the player gave up on it (start timeout, or the start was withdrawn) is paused if it appears within one more start timeout. Before that, it could play over the next streamed track.
  - A Spotify start after streamed audio takes the handover plus the device's start latency, longer than the room's 2 s end grace. While the next item is cued but not yet started, the room keeps the ended track and any skip credit for up to handover + the start timeout, so clients don't flash "nothing playing".
  - `make soak-spotify` (1 h; `make soak-spotify-smoke` runs 3 minutes) plays an alternating local/Spotify schedule on the real device, with the server stopped. It reports, per direction: skip → confirmed stop; end → next start; and last sound → first sound, measured from the mixer's PCM and Spotify's reported state. Spotify's state is sampled, so "no overlap" means none observed at that sampling rate.
  - Every Spotify start and resume re-checks the room's settings. Changing them (venue use, disabling, enabling another room) stops Spotify playback. Linking again and unlinking stop it first and change the token only once it has stopped; otherwise they fail and the token is kept.
  - If the host plays something else on the device, the room carries on without pausing them, so their song can overlap the room's next streamed track.
  - A device that refuses volume changes is paused while the room is muted. Its first moments can still be heard if a track starts while muted.
  - When Spotify can't find the room's device (a 404 from a player call, e.g. the app is closed), the room holds its queue and shows that the device is offline. The server looks for the device every 15 s and carries on with the same song once Spotify lists it again. Until then new Spotify requests are refused. A song that is paused when the device goes offline stays paused; pressing play once the device is back carries on with it.
  - Spotify unloads a track that has been paused for a long time. Pressing play then starts the same track again from where it was paused.
  - `PREMIUM_REQUIRED` during playback makes Spotify unavailable in the room until the host saves its device or enabled setting again.
  - Requested Spotify tracks are fetched as pending rows. They join the library only when the request is accepted (see [Merged search](#merged-search-and-adding-to-the-library)).
  - Without a client ID, Spotify tracks already in the library can't be requested, and the room reports "Spotify isn't set up on this server".
- **Risks the user accepted (2026-12-17); re-check after 7 Jan 2027:**
  - **Policy III.5** ("Do not create any product or service which is integrated with streams or any other content from another service"): rooms still mix Spotify with local and Navidrome tracks, using hard cuts.
  - **Terms IV.3.1.1** (no persistent databases of Spotify Content): requested Spotify tracks stay in the library permanently.

### Navidrome / OpenSubsonic

Implemented in `internal/source/subsonic`, with a small stdlib client. `supersonic-app/go-subsonic` is GPL-3 and kookbox has no licence yet, so it isn't used.

- **Config:** `KOOKBOX_SUBSONIC=home=http://nas.lan:4533,…`, plus `KOOKBOX_SUBSONIC_<NAME>_API_KEY` (or `_API_KEY_FILE`), `_FORMAT` and `_MAX_BITRATE`. Each server is the source `subsonic:<name>`.
- **Auth:** API key only. `getOpenSubsonicExtensions` is called without the key first. The server must offer `apiKeyAuthentication`. With `formPost` (Navidrome has it) every call is a POST, so the key stays out of URLs and access logs. Errors 40–44, including on non-200 responses, stop the source until restart: Navidrome rate-limits failed keys, so it doesn't retry. When the server is unreachable, returns an HTTP error or breaks off a response, at startup or later, calls fail fast and it is retried with backoff (1 s up to 5 min, one probe at a time). A missing item (404 or error 70) and a caller cancelling its own request never trigger backoff.
- **Keeping the key private:** errors are redacted, redirects are refused, the key formats as `REDACTED`, and `KOOKBOX_SUBSONIC_*_API_KEY` variables are removed from the environment at startup, so ffmpeg and ffprobe never inherit them.
- **Catalogue:** `search3` (songs), `getArtists` → `getArtist` → `getAlbum` for browsing (the artist list is cached for a minute), `getSong`, and `getCoverArt` (600 px).
- **Playback:** `stream` with the configured `format` and `maxBitRate`. The format defaults to `raw`, or to the server's choice when a bitrate cap is set. The body is piped into ffmpeg's stdin (`internal/source/decode`), and a read that waits 30 s fails the track. MP4-family files (m4a, mp4, recognised by type or by the `ftyp` box) may keep their index after the audio, so ffmpeg can't read them from a pipe. They are downloaded to a temp file first (up to 1 GiB), which is removed when playback ends. Offsets are applied by ffmpeg with output-side `-ss`: Navidrome 0.65 ignores `timeOffset` whenever it serves the file raw, which it may do even when a format is requested, and input-side `-ss` on a pipe lands short. ffmpeg may only use common audio demuxers on the server's bytes, and only its own input, so a response can't make it open a playlist of other files. The next track is cued while the current one plays, and it holds its connection open, paused, until it starts. A reverse proxy with a write timeout shorter than a song can cut that connection, so set none, or a long one, for `/rest/stream`.
- **Rooms:** a Navidrome track plays once it is in the library (`tracks.source = 'subsonic:<name>'`, `source_ref` = the song id). Adding requested tracks to the library belongs to merged search.
- **Artwork:** `GET /art/{source}/{id}` proxies art for every source. It is for signed-in members of some room, displays included. Only JPEG, PNG, GIF and WebP up to 10 MiB are served, sniffed from the bytes. Local cover files must be regular files; symlinks are not followed. Browsers revalidate each use (ETag, `no-cache`), so losing access takes effect at once. Search results carry the path in `art_url`.
- **Integration test:** `make test-navidrome` (also a CI job) generates six tagged tracks with ffmpeg (mp3 with cover art, flac, and an m4a with its index at the end) and starts `navidrome/navidrome:0.65.0` (pinned by digest). It creates an admin, then a player (a ping with the password), then sets the player's API key with `PUT /api/player/{id}`. It waits for the scan and runs the `Navidrome` tests: catalogue, ISRC, art, bad key, decoding with offsets for raw/default/mp3, and a track played through the mixer.

### Local files

Implemented in `internal/library` (the scanner, watcher and probe queue) and `internal/source/local` (the MusicSource).

- **Tags:** `dhowden/tag` reads ID3v2, FLAC/Ogg Vorbis comments and iTunes-style MP4 atoms. ISRC comes from `TSRC`, `TXXX:ISRC`, Vorbis `ISRC` or the MP4 freeform `ISRC`. Some files have tags that dhowden/tag can't parse: Ogg FLAC, and MP4 written with ffmpeg's `use_metadata_tags`. Those, like untagged files, take their values from the folder layout `Artist/Album (Year)/NN Title.ext`.
- **Durations:** MP3 (Xing/Info/VBRI, else CBR) and FLAC (STREAMINFO) are read from headers. Other formats are queued and filled in by ffprobe in the background. The queue lives in the DB, so it survives restarts. Files that are currently unreachable stay queued.
- **Art:** a `cover`/`folder`/`front` `.jpg`/`.png` sidecar wins. Otherwise the album uses the first track (by disc and track number) with an embedded picture. Art is recomputed whenever the album's files change.
- **Scanning:** each scan reconciles one scope (a root, a directory or a file). It only removes tracks inside that scope. It removes nothing when the root is missing (an unmounted disk), when the walk was cut short, or below a directory or file it couldn't stat. Hidden paths and non-regular files are ignored.
- **Roots:** symlinks in roots are resolved. Dangling links are followed too, so a root on an unmounted disk keeps its indexed paths. Empty entries are dropped. On startup, tracks under roots that are no longer configured are tombstoned. Pruning waits until every configured root is present and resolved (it's retried at each reconcile), and when `KOOKBOX_MUSIC` is empty the library doesn't start at all. A configured root that is missing is left alone. An album keeps its art while the directory holding that art can't be read.
- **Watching:** fsnotify (inotify) on Linux. A root that was missing or deleted is re-watched within a minute of reappearing. Polling (every 30 s) on macOS, because kqueue needs one open descriptor per file. Paths are debounced for 2 s. Files that change while being read are retried with backoff (5 attempts). An hourly full reconcile, plus one after a watcher overflow, catches anything missed. `Changed` events are coalesced to at most one per second. `Updated` includes durations filled in by ffprobe and album-art changes.
- **Decoding:** `Open` runs `ffmpeg -ss <offset> -i file:<path> -map 0:a:0 -f s16le -ac 2 -ar 48000 pipe:1`. A failed decode surfaces ffmpeg's stderr, and Close or context cancellation kills and reaps the process.

**Scan budget** (acceptance, 50k tracks): `KOOKBOX_SCAN_BENCH=1 go test -run TestScan50k -v ./internal/library`. The fixture is generated: 50k MP3/FLAC files in 12-track albums, a quarter of them with 30 KB embedded art, plus compilations, untagged albums and accented artist case variants.

| Measure | Budget | Dev Mac (M3 Max, 14 cores, 2026-12-16) |
|---|---|---|
| Cold scan until searchable | ≤ 60 s | 7.7 s (heap in use 25 MiB) |
| No-change rescan | ≤ 5 s | 0.5–0.8 s |
| 100-file burst searchable (poll watcher, 1 s interval) | ≤ 5 s | 3.1–3.6 s |
| Search p95, selective (two word prefixes of 3–4 characters) | ≤ 20 ms | 4–12 ms (p50 3.5–4 ms) |
| Browse: slowest 500-artist page, or artist → albums → tracks step | ≤ 100 ms | 15 ms |
| Search, broad one- to five-character prefixes (reported only) | — | 10–14 ms |

Real libraries add disk reads that the freshly written fixture doesn't have (it is in the page cache), plus ffprobe time for m4a/ogg/opus. Re-measure on the Pi when it arrives.

### Merged search and adding to the library

- `Search{merged}` searches, in parallel and within **1.5 s**:
  - the library (every source's admitted tracks);
  - each remote source that can play in the joined room: Subsonic servers in `KOOKBOX_SUBSONIC` order, then Spotify.
- Sources that can't play in the room are left out, not shown as errors.
- The answer has one `SearchGroup` per source, library first. A group still running at the deadline comes back `TIMED_OUT`; one whose source is down comes back `UNAVAILABLE` with a reason.
- A remote hit already shown in the library group is dropped from its source's group.
- Groups page separately with `Search{source, page}`: 20 per page for the library, 10 for remote sources.
- Remote pages are cached for 30 s, which spares Spotify's rate limit while someone is typing.
- **Recently added** (the last 7 days) filters the library only, and works with an empty query.
- **Requesting a track that isn't in the library** fetches it from its source as a *pending* row (`tracks.admitted = 0`). A pending row is not visible in search or background play.
- When the request is accepted, the same transaction:
  - admits the row;
  - records `added_by`;
  - sets autoplay. Autoplay is off when the request asked for `non_autoplay`.
- A request rejected by a ban, quota or rule leaves only an invisible pending row.
- Bans address tracks by the same refs, and never fetch a track.
- **Sources no longer configured** (a server removed or renamed in `KOOKBOX_SUBSONIC`, or Spotify without a client id) are left out of:
  - queue restoration, where their queue entries are dropped;
  - every shuffle-bag query;
  - library search;
  - requests, which answer "isn't set up on this server".

## 4. Later

- Jellyfin 12, Chromecast (go-chromecast `load` of the room stream URL), Sonos UPnP sink (see [spikes/sonos-upnp.md](spikes/sonos-upnp.md)), AirPlay via OwnTone, Audius.
- Spike: Apple MusicKit JS (only if the $99/yr and "user initiates playback" risk are accepted).
- Re-test: Spotify Web Playback SDK once Personal-tier reports improve; TIDAL once full-length web playback ships.

## Sources

Retrieved 2026-12-16.

**Spotify**
- Updates to Spotify for Developers (2026-12-08): <https://developer.spotify.com/blog/2026-12-08-updates-to-spotify-for-developers>
- Access tiers: <https://developer.spotify.com/personal/documentation/web-api/concepts/access-tiers>
- Developer access and platform security (2026-02-06): <https://developer.spotify.com/blog/2026-02-06-update-on-developer-access-and-platform-security>
- February 2026 migration guide: <https://developer.spotify.com/documentation/web-api/tutorials/february-2026-migration-guide>
- Developer policy (III.4, III.7, III.10, IV.2): <https://developer.spotify.com/personal/documentation/policy.md>
- Web Playback SDK `connect()` hang: <https://community.spotify.com/t5/Spotify-for-Developers/Web-Playback-SDK-player-connect-never-resolves-in-Development/td-p/7392190>
- librespot: <https://github.com/librespot-org/librespot>
- go-librespot #279: <https://github.com/devgianlu/go-librespot/issues/279>

**Apple Music**
- Apple Developer Program: <https://developer.apple.com/programs/>
- Forum, kiosk/headless playback (Oct 2026): <https://developer.apple.com/forums/thread/852793>
- Forum, venue use (Mar 2026): <https://developer.apple.com/forums/thread/817812>
- Forum, `authorize()` failures: <https://developer.apple.com/forums/thread/853567>

**TIDAL**
- Provider overview: <https://apis.io/providers/tidal/>
- Discussion #8, full-length playback: <https://github.com/orgs/tidal-music/discussions/8>
- Terms: <https://tidal.com/terms>

**YouTube**
- Developer policies: <https://developers.google.com/youtube/terms/developer-policies>
- Required minimum functionality: <https://developers.google.com/youtube/terms/required-minimum-functionality>
- Revision history (search quota bucket): <https://developers.google.com/youtube/v3/revision_history>
- Quota costs: <https://developers.google.com/youtube/v3/determine_quota_cost>

**Other streaming services**
- Deezer API access: <https://en.deezercommunity.com/features-feedback-44/api-auth-impossible-80857>
- SoundCloud API #628: <https://github.com/soundcloud/api/issues/628>
- SoundCloud quota (unverified, third-party): <https://crawlfeed.dev/blog/soundcloud-api>
- Audius stream endpoint: <https://docs.audius.org/developers/api/stream-track>

**Navidrome / OpenSubsonic**
- Navidrome v0.65.0 (2026-11-29): <https://www.navidrome.org/blog/2026/11/29/navidrome-v0-65-0/>
- Navidrome Jellyfin-compatible API: <https://www.navidrome.org/docs/usage/features/jellyfin/>
- OpenSubsonic API-key auth: <https://opensubsonic.github.io/docs/extensions/apikeyauth/>
- OpenSubsonic stream endpoint: <https://opensubsonic.github.io/docs/endpoints/stream/>
- go-subsonic: <https://pkg.go.dev/github.com/supersonic-app/go-subsonic>

**Jellyfin**
- Jellyfin 12.0: <https://jellyfin.org/posts/jellyfin-release-12.0/>
- Auth header notes: <https://gist.github.com/nielsvanvelzen/ea047d9028f676185832e51ffaf12a6f>

**Plex**
- 2025 updates: <https://plex.tv/blog/important-2025-plex-updates/>
- Remote playback requirements: <https://support.plex.tv/articles/requirements-for-remote-playback-of-personal-media/>
- Enforcement begins (PrivacyGuides, 2025-11-26): <https://www.privacyguides.org/news/2025/11/26/plex-begins-enforcing-new-restrictions-on-remote-streaming-this-week/>
- Third-party apps (secondary source, Sept 2026): <https://jellywatch.app/blog/plex-remote-streaming-paywall-infuse-third-party-apps-jellyfin-options-2026>
- Forum, no updated API: <https://forums.plex.tv/t/updated-plex-api/928376>

**Audio and tagging libraries**
- dhowden/tag: <https://github.com/dhowden/tag>
- oto: <https://github.com/ebitengine/oto>
- beep: <https://github.com/gopxl/beep>

**Outputs**
- Snapcast configuration: <https://github.com/snapcast/snapcast/blob/develop/doc/configuration.md>
- Cast supported media: <https://developers.google.com/cast/docs/media>
- go-chromecast: <https://github.com/vishen/go-chromecast>
- Sonos `loadStreamUrl`: <https://docs.sonos.com/reference/playbacksession-loadstreamurl-sessionid>
- Sonos local AVTransport docs: <https://github.com/svrooij/sonos-api-docs/blob/main/docs/services/av-transport.md>
- Home Assistant issue #178020 (Sonos error 714): <https://github.com/home-assistant/core/issues/178020>
- OwnTone changelog: <https://owntone.github.io/owntone-server/changelog>
- Chrome autoplay policy: <https://developer.chrome.com/blog/autoplay>
