# Spike: Sonos via local UPnP (`x-rincon-mp3radio` room stream)

- Date: 2026-12-19
- Scope: **desk only**. No Sonos speaker was available (user decision, 2026-12-19), so nothing here has played on a real speaker. The findings come from Sonos docs and dated user reports. The harness is ready so the live test takes minutes once a speaker is on the LAN.
- Harness: [`spikes/sonos/`](../../spikes/sonos/) (throwaway, own Go module, stdlib only, tested against a fake ZonePlayer).
- Context: [ADR-0008](../adr/0008-music-source-and-player-abstractions.md), [ADR-0007](../adr/0007-deployment-home-server.md), [music-sources.md](../music-sources.md)

## Verdict

**Conditional go for a local UPnP URL sink. No-go, for now, on the cloud `loadStreamUrl` fallback.**

The desk research found no blocker. The one-line recipe that SoCo and other libraries have used for years is: rewrite the room stream URL to `x-rincon-mp3radio://`, send concrete DIDL-Lite metadata, then `Play`. It still matches every 2026 report. The cloud API needs a Sonos developer integration, household OAuth and, in practice, a publicly reachable HTTPS stream. Its session rules also forbid reclaiming the speaker automatically. That is the wrong shape for a LAN jukebox, and it stays a fallback only if UPnP fails on S2.

Four things only a live test can settle (see [Live test](#live-test)):
1. that the mp3radio URI and our DIDL play on current S2 firmware;
2. whether our response shape (chunked, no ICY) plays, or needs `icy-name` or a non-chunked body;
3. the speaker's buffering delay, which sets the now-playing offset on `/display`;
4. how the speaker reacts when the room pauses (the mixer keeps sending silence) and when the stream drops.

## Findings

| # | Topic | Finding | Evidence |
|---|---|---|---|
| 1 | URI scheme | A plain `http(s)://` live stream in `SetAVTransportURI` returns **UPnP 714** (Illegal MIME-Type). Rewriting the `http://` or `https://` prefix to `x-rincon-mp3radio://` makes the player treat it as a radio stream. This is undocumented but long-standing. The player then fetches it itself; the scheme carries no TLS, so plan on **plain HTTP**. ADR-0007 already allows plain HTTP on the LAN for speakers. | SoCo PR 443 (2016, still how `play_uri` works); HA core #37444 (comment 2026-09-18); HA core #178020 (https + empty metadata → 714, S2 86.8, 2026-08-02) |
| 2 | Metadata | S2 **98.0-82170** rejects a wildcard MIME in DIDL `protocolInfo` with 714 and accepts `audio/mpeg` (2026-11-23). Send full DIDL-Lite with `upnp:class object.item.audioItem.audioBroadcast` and a `dc:title`, and never a `*` MIME. | tempus #1353 |
| 3 | Chunked MP3 | One 2016 report says chunked HTTP worked for FLAC/WAV but **not MP3**. The workarounds are the mp3radio scheme or a fake huge `Content-Length`. Our `stream.mp3` is chunked with no ICY headers. The harness can serve both shapes (`-fake-length`, `-icy`). | Sonos community "chunked encoding transfer and mp3" (2016) |
| 4 | ICY | Sonos docs (Apr 2026) say players request `icy-metadata: 1` and read `icy-metaint`, `icy-name` and only the `StreamTitle` key. ICY is supported but not stated as required. In-stream `StreamTitle` would give Sonos the now-playing title for free; that's a later nicety. | docs.sonos.com supported audio formats |
| 5 | Format | MP3 at 44.1/48 kHz and "any bitrate" over HTTP/HTTPS. Our 320 kbps CBR room stream is in range. | docs.sonos.com supported audio formats |
| 6 | HTTPS | Only relevant to the cloud path. Players removed RSA-kex cipher suites on 2025-04-24, and some Icecast HTTPS streams broke. The certificate must match the hostname and carry a full chain. Self-signed and Tailscale-only names are not an option. | docs.sonos.com security; Icecast list (2023, 2025) |
| 7 | S1 | Custom and mp3radio streams broke on some **S1 legacy** players after a Mar 2025 update. Sonos support called it a known TuneIn issue, and there is no confirmed fix. Treat S1 as unsupported until tested. | Sonos community, Mar–May 2025 |
| 8 | Auth | The stream gate already admits `?k=<room stream key>` (rotatable, failures rate-limited, rotation ends live listeners). The speaker gets `x-rincon-mp3radio://<lan-host>:<port>/rooms/<slug>/stream.mp3?k=<key>`. Caveat: the key then sits in the speaker's transport state, readable by anything on the LAN via `GetPositionInfo`/`GetMediaInfo`. That's acceptable for a LAN sink and limited by rotation. | `internal/auth/stream.go` |
| 9 | Latency | No documented figure. Radio streams are reported to buffer several seconds. `/display` lines up with listeners through the `sid` anchor, but Sonos can't report one. So now-playing will run ahead of Sonos audio by a fixed, unknown offset. | — |
| 10 | Cloud `loadStreamUrl` | `POST /playbackSessions/{id}/playbackSession/loadStreamUrl` with `streamUrl` (≤1024, "HTTP URL for the radio station stream", **live only**, no on-demand tracks), `playOnCompletion`, `stationMetadata`, and `itemId`. It needs an open playback session, a registered integration, and household OAuth (`playback-control-all`). Any app or user can evict the session, and the docs say an app "must never automatically try to recreate a new session without user input". The docs don't say who fetches the URL. | docs.sonos.com playbackSession/loadStreamUrl, playback sessions (2026-12-16) |

## Sink design

The first **URL sink** (ADR-0008). Chromecast and OwnTone will share its shape.

- **Package** `internal/sink/sonos`, configured per room in `KOOKBOX_SINKS`, e.g. `sonos:192.168.1.20`. It needs a **LAN base URL** for the server (`KOOKBOX_LAN_URL`, plain http), because the speaker can't use the Tailscale/HTTPS origin.
- **Start:** resolve the group coordinator from `ZoneGroupTopology` (commands to a group member fail or detach it). Send `SetAVTransportURI` with the mp3radio URL, the stream key and the DIDL above, then `Play`.
- **Supervise:** every ~5 s, `GetTransportInfo` plus `GetPositionInfo`.
  - The TrackURI is still ours and the state is `STOPPED`, with the room playing: re-issue after a backoff (network blips drop radio streams).
  - The TrackURI has changed (the user picked something else in the Sonos app): **stand down** and report it. Don't fight the user. This mirrors the Spotify takeover rule, where the room keeps playing for its other sinks.
- **Stop:** `Stop` on ctx end and when the sink is removed.
- **Key rotation:** the sink subscribes to the room's stream key and re-issues the URI when it changes.
- **Display offset:** a per-sink `latencyMs` (measured in the live test) shifts now-playing for rooms whose only speaker is Sonos.
- **Volume:** left to the Sonos app at first. `RenderingControl` volume is a later nicety.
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

Record for each variant: whether `SetAVTransportURI` was accepted or which UPnP code came back, the transport state over 10 s, what the serve log shows the speaker sending (`User-Agent`, `Icy-MetaData`, `Range`), and whether it is audible. For E, also record:
- the audible delay against `/display` (clap test);
- behaviour across a room pause and resume;
- reconnect after the server restarts;
- what happens after a stream key rotation.

## What the harness has verified so far

- `go test -race ./...`: the URI rewrite, DIDL escaping and shape, the SOAP envelope and `SOAPACTION` header, response parsing, the **714 fault surfacing as a typed error** with no `Play` after it, SSDP reply parsing, and both stream shapes (chunked vs fake length, ICY on and off).
- Local smoke: `serve` paced a 320 kbps MP3 at 40 kB/s, and `ffprobe` read it back as mp3, 44.1 kHz, 320 kbps.
- `discover` could not send multicast from the dev sandbox ("no route to host"), so it is untested.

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
