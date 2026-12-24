# Spike: Sonos via local UPnP (`x-rincon-mp3radio` room stream)

- Date: 2026-12-19
- Scope: desk research, then a live test on a **Sonos Move (S17), S2, software 98.1-83231 (app 27.5)**, room "Kitchen Move" (see [Live results](#live-results)).
- Harness: [`spikes/sonos/`](../../spikes/sonos/) (throwaway, own Go module, stdlib only, tested against a fake ZonePlayer).
- Context: [ADR-0008](../adr/0008-music-source-and-player-abstractions.md), [ADR-0007](../adr/0007-deployment-home-server.md), [music-sources.md](../music-sources.md)

## Verdict

**Go for a local UPnP URL sink. No-go on the cloud `loadStreamUrl` fallback.**

On a current S2 speaker, the real kookbox room stream (`/rooms/<slug>/stream.mp3?k=<key>`, chunked, no ICY) plays unchanged as `x-rincon-mp3radio://` with minimal DIDL-Lite. The server needs no stream changes. The speaker runs about **4 s** behind the mixer. It rides out room pauses and short outages by itself. After a longer outage or a key rotation it stops, and a re-issue brings it back. The cloud API needs a Sonos developer integration, household OAuth and a publicly reachable HTTPS stream, and its session rules forbid reclaiming the speaker automatically, so it isn't needed.

Still untested: S1 players, firmware other than 98.1, speaker groups (the Move was its own coordinator), `<res protocolInfo>` in the DIDL, and SSDP discovery (multicast couldn't be sent from the test Mac).

## Findings

| # | Topic | Finding | Evidence |
|---|---|---|---|
| 1 | URI scheme | A plain `http(s)://` live stream in `SetAVTransportURI` returns **UPnP 714** (Illegal MIME-Type). Rewriting the `http://` or `https://` prefix to `x-rincon-mp3radio://` makes the player treat it as a radio stream. This is undocumented but long-standing. The player then fetches it itself; the scheme carries no TLS, so plan on **plain HTTP**. ADR-0007 already allows plain HTTP on the LAN for speakers. | SoCo PR 443 (2016, still how `play_uri` works); HA core #37444 (comment 2026-09-18); HA core #178020 (https + empty metadata → 714, S2 86.8, 2026-08-02) |
| 2 | Metadata | S2 **98.0-82170** rejects a wildcard MIME in DIDL `protocolInfo` with 714 and accepts `audio/mpeg` (2026-11-23). Send full DIDL-Lite with `upnp:class object.item.audioItem.audioBroadcast` and a `dc:title`, and never a `*` MIME. | tempus #1353 |
| 3 | Chunked MP3 | One 2016 report says chunked HTTP worked for FLAC/WAV but not MP3, and suggests a fake huge `Content-Length`. **Live result: the opposite on S2 98.1.** Chunked MP3 via mp3radio plays, and a fake 1 TiB `Content-Length` makes the speaker drop the connection within 12 ms and stay STOPPED. | Sonos community "chunked encoding transfer and mp3" (2016); live variants A–D |
| 4 | ICY | Sonos docs (Apr 2026) say players request `icy-metadata: 1` and read `icy-metaint`, `icy-name` and only the `StreamTitle` key. ICY is supported but not stated as required. In-stream `StreamTitle` would give Sonos the now-playing title for free; that's a later nicety. | docs.sonos.com supported audio formats |
| 5 | Format | MP3 at 44.1/48 kHz and "any bitrate" over HTTP/HTTPS. Our 320 kbps CBR room stream is in range. | docs.sonos.com supported audio formats |
| 6 | HTTPS | Only relevant to the cloud path. Players removed RSA-kex cipher suites on 2025-04-24, and some Icecast HTTPS streams broke. The certificate must match the hostname and carry a full chain. Self-signed and Tailscale-only names are not an option. | docs.sonos.com security; Icecast list (2023, 2025) |
| 7 | S1 | Custom and mp3radio streams broke on some **S1 legacy** players after a Mar 2025 update. Sonos support called it a known TuneIn issue, and there is no confirmed fix. Treat S1 as unsupported until tested. | Sonos community, Mar–May 2025 |
| 8 | Auth | The stream gate already admits `?k=<room stream key>` (rotatable, failures rate-limited, rotation ends live listeners). The speaker gets `x-rincon-mp3radio://<lan-host>:<port>/rooms/<slug>/stream.mp3?k=<key>`. Caveat: the key then sits in the speaker's transport state, readable by anything on the LAN via `GetPositionInfo`/`GetMediaInfo`. That's acceptable for a LAN sink and limited by rotation. | `internal/auth/stream.go` |
| 9 | Latency | No documented figure. **Live result: 3.95 s ± 0.25 s** from the server's `TrackChanged` to the change being audible on the speaker (three track changes, mic timestamped against the wall clock). Pause and resume show the same lag (3.83 s and 3.82 s). Sonos can't report a `sid` anchor, so `/display` needs a fixed offset for Sonos-only rooms. | live variant E |
| 10 | Cloud `loadStreamUrl` | `POST /playbackSessions/{id}/playbackSession/loadStreamUrl` with `streamUrl` (≤1024, "HTTP URL for the radio station stream", **live only**, no on-demand tracks), `playOnCompletion`, `stationMetadata`, and `itemId`. It needs an open playback session, a registered integration, and household OAuth (`playback-control-all`). Any app or user can evict the session, and the docs say an app "must never automatically try to recreate a new session without user input". The docs don't say who fetches the URL. | docs.sonos.com playbackSession/loadStreamUrl, playback sessions (2026-12-16) |

## Sink design

The first **URL sink** (ADR-0008). Chromecast and OwnTone will share its shape.

- **Package** `internal/sink/sonos`, configured per room in `KOOKBOX_SINKS`, e.g. `sonos:192.168.1.20`. It needs a **LAN base URL** for the server (`KOOKBOX_LAN_URL`, plain http), because the speaker can't use the Tailscale/HTTPS origin.
- **Start:** resolve the group coordinator from `ZoneGroupTopology` (commands to a group member fail or detach it). Send `SetAVTransportURI` with the mp3radio URL, the stream key and the DIDL above, then `Play`.
- **Supervise:** every ~5 s, `GetTransportInfo` plus `GetPositionInfo`.
  - The TrackURI is still ours and the state is `STOPPED`: send `Play` after a backoff, which is enough because the URI is still set. Fall back to a full `SetAVTransportURI` if `Play` fails. The speaker reconnects by itself only while its ~4 s buffer lasts. A longer outage leaves it STOPPED for good.
  - The TrackURI has changed (the user picked something else in the Sonos app): **stand down** and report it. Don't fight the user. This mirrors the Spotify takeover rule, where the room keeps playing for its other sinks.
  - A room pause needs no handling: the mixer's silence keeps the speaker PLAYING.
- **Stop:** `Stop` on ctx end and when the sink is removed.
- **Key rotation:** the sink subscribes to the room's stream key and re-issues the full URI when it changes. The old key gets 401, and the speaker goes STOPPED about 6 s after the rotation.
- **Display offset:** a per-sink `latencyMs`, default **4000**, shifts now-playing for rooms whose only speaker is Sonos.
- **Volume:** the room volume sets the group's volume (`GroupRenderingControl`), and the speaker plays the `level=full` stream.
- **Not in scope:** UPnP event subscriptions (polling is enough for one stream), S1 support, and the cloud API.

## Live test

Needs a Sonos speaker on the same LAN as a Mac running the harness. **Never use port 8080 or Tailscale addresses.** Use the Mac's LAN IP.

```sh
cd spikes/sonos
go run . discover                                   # model, S1/S2, software version
ffmpeg -f lavfi -i sine=f=440:d=30 -b:a 320k /tmp/t.mp3
go run . serve -file /tmp/t.mp3 -addr :8099 &       # A: chunked, no ICY (our stream's shape)
go run . play -speaker <ip> -url http://<mac-lan-ip>:8099/stream.mp3
go run . status -speaker <ip>
go run . stop -speaker <ip>
# B: -icy   C: -fake-length   D: -icy -fake-length   (restart serve between runs)
# E: a real room: KOOKBOX_LAN_URL-style URL to /rooms/<slug>/stream.mp3?k=<key>
```

Record for each variant: whether `SetAVTransportURI` was accepted or which UPnP code came back, the transport state over 10 s, what the serve log shows the speaker sending (`User-Agent`, `Icy-MetaData`, `Range`), and whether it is audible. For E, also record the audible delay, a room pause and resume, reconnect after a server restart, and stream key rotation.

macOS Local Network privacy applies per app and per binary. A process without the grant gets `no route to host` to every LAN host except the gateway. On the test Mac, Terminal.app had the grant, while the i-claudius build and a freshly built harness binary did not. So the SOAP calls went out with `curl` from Terminal (the same envelope as `upnp.go`), and only `serve` ran as Go, because inbound connections aren't affected.

## Live results

2026-12-19, Sonos Move (S17), S2 98.1-83231, Mac at 192.168.1.156:8099. The Move was its own group coordinator. Its prior source (BBC Radio 2) was restored afterwards.

| Variant | Shape | `SetAVTransportURI` | State | Audible |
|---|---|---|---|---|
| A | chunked, no ICY | accepted | TRANSITIONING → PLAYING at 4.2 s | yes, clean |
| B | chunked, `icy-name` + `icy-br` | accepted | PLAYING at 4.3 s | yes, clean |
| C | fake `Content-Length`, no ICY | accepted | STOPPED throughout, no retry | no |
| D | fake `Content-Length` + ICY | accepted | STOPPED throughout, no retry | no |
| E | real room stream, `?k=` key | accepted | PLAYING at ~3 s | yes |

- **Request pattern** (every variant): a probe `GET` with UA `Linux UPnP/1.0 Sonos/98.1-83231 (ZPS17)`, closed after 4 kB, then the real `GET` over HTTP/1.1 with UA `… Nullsoft Winamp3 version 3.0 (compatible)` and `Icy-MetaData: 1`, and no `Range`. The speaker reads at the paced rate (2.46 MB in 61.5 s at 320 kbps). It reports TrackURI as `x-rincon-mp3radio://http://<host>/…`.
- **DIDL:** the minimal SoCo-shape DIDL (no `<res>`) is accepted. The wildcard-MIME 714 (finding 2) can't occur with it, and `protocolInfo` is untested.
- **ICY:** B made no audible difference from A. The headers are optional, and `icy-name`/`icy-br` were only tested together.
- **Delay (E):** 3.82, 4.23 and 3.80 s from `TrackChanged` to the audible pitch change, so **3.95 s**. The mic capture drops about 10 % of samples, so each audio frame was mapped to its wall-clock pts.
- **Pause (E):** the speaker stays PLAYING on the mixer's silence. Silence was heard 3.83 s after the pause and sound 3.82 s after the resume.
- **Server restart (E):** a 6 s outage stayed PLAYING, then the speaker reconnected by itself 1 s after the server was back (TRANSITIONING → PLAYING in 3 s). A 30 s outage went STOPPED about 8 s after the server went down and stayed STOPPED. A bare `Play` restored it within 3 s.
- **Key rotation (E):** the old key gets 401, and the speaker goes STOPPED about 6 s after the rotation. `SetAVTransportURI` with the new key plays again.
- **Takeover:** picking another source in the Sonos app changes TrackURI to that source (`x-sonosapi-stream:…`, then `hls-radio://…`), so the stand-down rule can detect it.
- **Key exposure:** confirmed. `GetPositionInfo` returns the full keyed URL to anyone on the LAN.

## What the harness has verified so far

- `go test -race ./...`: the URI rewrite, DIDL escaping and shape, the SOAP envelope and `SOAPACTION` header, response parsing, the **714 fault surfacing as a typed error** with no `Play` after it, SSDP reply parsing, and both stream shapes (chunked vs fake length, ICY on and off).
- Local smoke: `serve` paced a 320 kbps MP3 at 40 kB/s, and `ffprobe` read it back as mp3, 44.1 kHz, 320 kbps.
- Live: `serve` (all variants) and the `upnp.go` envelope and DIDL (sent via curl). `discover` stays untested, because multicast failed with "no route to host" even from Terminal.

## Sources

Retrieved 2026-12-19.

- HA core #178020, Sonos error 714 on https: <https://github.com/home-assistant/core/issues/178020>
- HA core #37444, x-rincon-mp3radio fix: <https://github.com/home-assistant/core/issues/37444>
- tempus #1353, wildcard MIME → 714 on S2 98.0: <https://github.com/eddyizm/tempus/issues/1353>
- SoCo PR 443: <https://github.com/SoCo/SoCo/pull/443>
- Sonos AVTransport (unofficial docs): <https://sonos.svrooij.io/services/av-transport>
- Sonos supported audio formats: <https://docs.sonos.com/docs/supported-audio-formats>
- Sonos `loadStreamUrl`: <https://docs.sonos.com/reference/playbacksession-loadstreamurl-sessionid>
- Sonos playback sessions: <https://docs.sonos.com/docs/playback-sessions>
- Chunked MP3 thread: <https://en.community.sonos.com/advanced-setups-229000/chunked-encoding-transfer-and-mp3-a-technical-question-6763502>
- S1 custom radio breakage: <https://en.community.sonos.com/controllers-and-music-services-229131/custom-radio-url-completely-broken-sonos-s1-app-legacy-system-6927934>
- Icecast HTTPS and Sonos: <https://lists.xiph.org/pipermail/icecast/2025-June/016233.html>
