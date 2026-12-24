kookbox
=======

kookBOX - social jukebox

A self-hosted group jukebox. A room keeps playing a no-repeat shuffle of its library. Listeners scan a QR code to join, then request tracks, vote them off, dedicate and rate them, and watch the charts, all in a polished, animated, themeable Flutter web client. It is the 2026 reboot of Chewnz / kook|BOX.

Start with [docs/architecture.md](docs/architecture.md). Then read the [legacy spec](docs/legacy-spec.md), [music sources & playback](docs/music-sources.md), the [client](docs/client.md), the [roadmap](docs/roadmap.md) and the [ADRs](docs/adr/).

Setting up a home server: [optional https](docs/guides/https.md), [a Mac host](docs/guides/mac-host.md), [a display kiosk](docs/guides/display-kiosk.md) and [Snapcast speakers](docs/guides/speakers-snapcast.md).

Development
-----------

You need Go 1.27.5, buf 1.76.0 and Flutter 3.50.3. `make doctor` checks them. If `flutter` isn't on `PATH`, the Makefile falls back to `~/development/flutter/bin/flutter`, or you can set `FLUTTER=/path/to/flutter`.

```sh
make tools      # fetch the pinned code generators (once)
make build      # Flutter web (wasm) build, embedded into bin/kookbox
bin/kookbox     # serves http://localhost:8080 (set KOOKBOX_ADDR to change)
```

On first start, open the owner link it prints, on this computer. The log also names the address phones on your network open. Show the join QR (on `/display` or in the room menu), and guests scan it. https and passkeys are optional; kookbox can serve https by itself ([built-in https](docs/guides/https.md#built-in-https-kookboxdirect)).

| Target | What it does |
|---|---|
| `make test` | Go tests (with `-race`) and Flutter tests |
| `make lint` | go vet, golangci-lint, buf lint/format, flutter analyze, dart format, actionlint |
| `make gen` / `make check-gen` | Regenerate the protobuf code for Go and Dart / fail if it is stale |
| `make cross` | Static linux/amd64, linux/arm64, darwin/arm64, darwin/amd64 and windows/amd64 binaries (needs `make client embed` first) |
| `make docker` / `make docker-smoke` | Build the image for this machine as `kookbox:local` / and check it runs (health, uid, ffmpeg, backup) |
| `make docker-multi` | Build the linux/amd64 + linux/arm64 image without loading it |
| `make smoke` | Build, start the binary and check it serves the client |
| `make soak-bots` / `make soak-bots-long` | Soak-test the room actor and gateway with kookbot bots: 10 min on a `-race` build / 1 h with memory bounds (see [Soak testing](#soak-testing)) |
| `make secrets` | Scan the history and working tree with gitleaks |

Configuration (environment):

| Variable | Default | Meaning |
|---|---|---|
| `KOOKBOX_ADDR` | `:8080` | Listen address |
| `KOOKBOX_DATA` | `data` | Data directory (SQLite database) |
| `KOOKBOX_ALLOWED_ORIGINS` | – | Extra origins allowed to open `/ws`, comma-separated (e.g. `https://kookbox.example.ts.net`). Same-host origins are always allowed |
| `KOOKBOX_PUBLIC_URL` | `http://localhost:<port>` | The address people use on this computer. Passkeys work on it when it is `https://<hostname>` or `http://localhost`, and on the [built-in https](docs/guides/https.md#built-in-https-kookboxdirect) name; changing the host orphans passkeys made on it |
| `KOOKBOX_JOIN_URL` | the https name once ready, else this computer's LAN address | The address other devices open from the owner link and the join, pairing and handoff QR codes. Set it for your own https address ([docs/guides/https.md](docs/guides/https.md)); it wins over the built-in https name |
| `KOOKBOX_LAN_IP` | detected | This computer's private IPv4 address. Set it in Docker, where kookbox only sees the container's address. It becomes the http join address and the built-in https name's DNS record |
| `KOOKBOX_NAME_SERVICE` | `https://api.kookbox.direct` (unless a proxy setup) | The name service for [built-in https](docs/guides/https.md#built-in-https-kookboxdirect), or `off` |
| `KOOKBOX_HTTPS_ADDR` | `:8443` | Listen address for built-in https, e.g. `:443` where that port is free |
| `KOOKBOX_PASSKEYS` | on | `0` turns passkey sign-in off |
| `KOOKBOX_TRUSTED_PROXIES` | – | Comma-separated proxy addresses or CIDRs (e.g. `127.0.0.1`) whose `X-Forwarded-For` is trusted for rate limiting |
| `KOOKBOX_BOOTSTRAP` | – | `1` issues a new single-use owner link at startup even when an owner exists (recovery) |
| `KOOKBOX_DEV_AUTH` | – | `1` enables name-only sign-in (`POST /api/dev/session`, or `/ws?dev_name=` for scripts); dev users own every room. Their sessions stop working when it is off. Development only |
| `KOOKBOX_DEV_PROXY` | – | Serve the client from a `flutter run` web server instead of the embedded build |
| `KOOKBOX_PPROF_ADDR` | – | Serve the goroutine and heap profiles (`/debug/pprof/goroutine`, `/debug/pprof/heap`) on this separate address, e.g. `127.0.0.1:6060`. No authentication: keep it on loopback |
| `KOOKBOX_SINKS` | – | Extra outputs for room streams, `;`-separated `<room>=<sink>`: `snapcast://host[:4953][?control=host:1705\|off&stream=kookbox]` or `soundcard:[device]` (ALSA name on Linux, e.g. `plughw:1,0`; AudioToolbox device index on macOS; no device on Windows, see [Windows](#windows)) or `sonos:<ip>[?latency=4s]`. See [Snapcast](#snapcast) and [Sonos](#sonos) |
| `KOOKBOX_LAN_URL` | `http://<LAN IP>:<port>` | The plain-http address Sonos speakers fetch the room stream from. Set it when the detected one is wrong, e.g. a remapped Docker port |
| `KOOKBOX_FFPLAY` | `ffplay` | Path to ffplay, which plays `soundcard:` on Windows |
| `KOOKBOX_CAPTURE` | – | Live audio input per room, `;`-separated `<room>=<format>:<device>` (an ffmpeg input device). Mixed into the room stream while the room plays tracks on a device. See [Capture input](#capture-input) |
| `KOOKBOX_SUBSONIC` | – | Navidrome/OpenSubsonic servers, comma-separated `<name>=<base URL>` (e.g. `home=http://nas.lan:4533`). Each becomes the source `subsonic:<name>` |
| `KOOKBOX_SUBSONIC_<NAME>_API_KEY` | – | Required per server: an API key from Navidrome's **Players & API keys** menu. Or `…_API_KEY_FILE` to read it from a file. It is removed from the environment at startup and never sent to browsers |
| `KOOKBOX_SUBSONIC_<NAME>_FORMAT` | `raw` | Optional stream format to ask the server for (`raw` = original file, or e.g. `mp3`, `opus`). With a bitrate cap and no format, the server picks the format |
| `KOOKBOX_SUBSONIC_<NAME>_MAX_BITRATE` | `0` | Optional cap in kbps; `0` means none |
| `KOOKBOX_SPOTIFY_CLIENT_ID` | – | Optional: the Client ID of your Spotify app. Normally you enter it in the app (**Admin → Server → Spotify account**); when set here it overrides that and the app shows it read-only. See [Spotify](#spotify) |
| `KOOKBOX_SECRET_KEY` | `<data>/secret.key` | Optional: 32 random bytes, base64 (`kookbox admin genkey`), that seal the Spotify token in the database. Or `KOOKBOX_SECRET_KEY_FILE`. Without either, Kookbox creates `secret.key` (mode 600) in the data directory on first start. Removed from the environment at startup. Changing it means linking Spotify again |
| `KOOKBOX_SPOTIFY_REDIRECT_URI` | `http://127.0.0.1:<port>/api/spotify/callback` | Where Spotify sends the host back after consent. Spotify accepts only `https://…` or a loopback IP, so behind HTTPS use `https://<host>/api/spotify/callback` |
| `KOOKBOX_SPOTIFY_HANDOVER` | `1.5s` | Silence held after a streamed track before Spotify starts, so buffered audio never overlaps Spotify (0s–10s) |
| `KOOKBOX_BACKUP` | on | `0` turns nightly database backups off. See [Backups](#backups) |
| `KOOKBOX_BACKUP_DIR` | `<data>/backups` | Where backups go |
| `KOOKBOX_BACKUP_AT` | `03:30` | Local time (`TZ`) of the nightly backup, `HH:MM` |
| `KOOKBOX_BACKUP_KEEP` | `7` | Backups kept; older `kookbox-*.db` files in the backup directory are deleted |
| `KOOKBOX_LOG_FORMAT` | `text` | `json` for structured logs |
| `KOOKBOX_LOG_LEVEL` | `info` | `debug`, `info`, `warn` or `error` |
| `KOOKBOX_METRICS_ADDR` | – | Serve Prometheus `/metrics` on this separate address (e.g. `127.0.0.1:9090`). It has no authentication, so keep it off the internet |

The Spotify settings are checked at every start, even before Spotify is set up: a malformed `KOOKBOX_SPOTIFY_REDIRECT_URI`, `KOOKBOX_SPOTIFY_HANDOVER` or secret key stops the server with an error.

Signing in: on first boot the server prints a single-use link and its QR code (valid 30 minutes) that makes you the owner. `kookbox admin link [--room main]` prints a fresh one against the existing database, even while the server runs (`docker exec <container> kookbox admin link`), on the built-in https name once this install has one; the page shows the owner with a "Sign in as owner" button and signs you in as them on that device, so use it whenever you're signed out. Owners and moderators create invite links with `POST /api/rooms/{room}/invites` `{"role":"listener|dj|moderator|owner","ttlSeconds":3600,"maxUses":10}`; the link is `<public URL>/join#t=<token>`. Each device gets a 180-day sliding session; `GET /api/me/devices` and `DELETE /api/me/devices/{id}` manage them, and a revoked device's sockets close with 4003. Room streams need a member's cookie or the room's stream key (`POST /api/rooms/{room}/stream-key` returns the `/rooms/{room}/stream.mp3?k=<key>` link; the admin console's General & joining section makes one).

## Docker

The image (`ghcr.io/jpmarr/kookbox`, linux/amd64 and linux/arm64) is Debian slim with ffmpeg. It runs as uid/gid 10001 with the database in `/data` and the music library read-only at `/music`. `kookbox healthcheck` backs the container health check, and `docker exec <container> kookbox admin …` runs the admin commands.

```sh
cp deploy/.env.example deploy/.env          # set KOOKBOX_MUSIC_DIR (and TZ)
docker compose -f deploy/docker-compose.yml up -d
docker compose -f deploy/docker-compose.yml logs kookbox    # the first-boot owner link and QR code
```

Then open http://localhost:8080. The compose file builds the image from this checkout on every `up`. To use a release instead, set `KOOKBOX_IMAGE=ghcr.io/jpmarr/kookbox:<version>` and `KOOKBOX_PULL_POLICY=always` in `deploy/.env`. Every line of `deploy/.env` is also passed to kookbox, so any setting from the table above can go there.

- The database lives in the named volume `kookbox-data`. To bind a host directory instead, make it writable by uid 10001 (`sudo chown 10001:10001 ./data`). To move the database from an older compose file that mounted `deploy/data`, stop kookbox, then run `docker run --rm -v kookbox_kookbox-data:/data -v "$PWD/deploy/data":/old alpine sh -c 'cp -a /old/. /data/ && chown -R 10001:10001 /data'`.
- `--profile snapcast` adds a snapserver. Set `KOOKBOX_SINKS=main=snapcast://snapserver`, then point each speaker's snapclient at this host on port 1704. Its control ports stay inside the compose network.
- `--profile navidrome` adds Navidrome over the same music folder, published on 127.0.0.1:4533 only, because its first visitor creates the admin user. Create its admin user and an API key under **Players & API keys**, then set `KOOKBOX_SUBSONIC=navidrome=http://navidrome:4533` and `KOOKBOX_SUBSONIC_NAVIDROME_API_KEY`.
- The sound-card sink works on Linux only: uncomment `devices: [/dev/snd]`. The image's user is already in the `audio` group.
- On Docker Desktop, file-change events from the Mac's music folder may not reach the container. kookbox also rescans hourly.
- Set `KOOKBOX_LAN_IP=<this computer's LAN IP>` in `deploy/.env`, because inside a container kookbox can't see that address. Phones then join at `http://<that IP>:8080`. If you changed the host side of `KOOKBOX_PORT`, set `KOOKBOX_JOIN_URL=http://<LAN IP>:<port>` instead. An older `deploy/.env` with `KOOKBOX_JOIN_URL=http://<LAN IP>:8080` keeps working, but swap it for `KOOKBOX_LAN_IP`, or the QR will never switch to built-in https.
- Built-in https is on by default once `KOOKBOX_LAN_IP` is set, on the `8443:8443` port in `deploy/docker-compose.yml`. Keep both sides 8443. The certificate and the name's credentials live in the `kookbox-data` volume. See [docs/guides/https.md](docs/guides/https.md).

Releases: pushing a tag `vX.Y.Z` (or `vX.Y.Z-rc.N` for a prerelease) builds the client, embeds it, and attaches static linux/darwin binaries (`.tar.gz`) and a windows/amd64 `.zip` with `SHA256SUMS` to a GitHub release. It also pushes the multi-arch image to GHCR, tagged `X.Y.Z`, `X.Y` and `latest`; prereleases get only `X.Y.Z-rc.N`. Running the workflow by hand builds everything without publishing. The first push creates the GHCR package as private, and the repository owner makes it public in the package settings.

## Linux

Run the release binary under systemd with [`deploy/systemd/kookbox.service`](deploy/systemd/kookbox.service) ([on GitHub](https://github.com/jpmarr/kookbox/blob/master/deploy/systemd/kookbox.service)): install ffmpeg (`apt install ffmpeg`), copy the binary to `/usr/local/bin/kookbox`, and set `KOOKBOX_MUSIC` (and `TZ`) in the unit. Save it as `/etc/systemd/system/kookbox.service`, then run `sudo systemctl enable --now kookbox`, and `journalctl -u kookbox` shows the first-boot owner link. The database goes in `/var/lib/kookbox`. The unit runs kookbox as a throwaway user (`DynamicUser`), so the music folder must be world-readable. The sound-card sink also needs `SupplementaryGroups=audio`.

## Windows

Download `kookbox_<version>_windows_amd64.zip` (it also runs on Windows on Arm) and check it against `SHA256SUMS` (`Get-FileHash kookbox_<version>_windows_amd64.zip`). Then:

1. Install ffmpeg so that `ffmpeg` and `ffprobe` are on `PATH`, e.g. `winget install Gyan.FFmpeg`, then open a new terminal.
2. Start it from PowerShell with an absolute data folder. The default, `data`, is relative to wherever you start it:
   ```powershell
   $env:KOOKBOX_DATA = "$env:LOCALAPPDATA\kookbox"
   $env:KOOKBOX_MUSIC = "$env:USERPROFILE\Music"
   .\kookbox.exe
   ```
   `%LOCALAPPDATA%` is private to your Windows account. Keep the data folder there, because kookbox can't check Windows permissions on the Spotify `secret.key` the way it does on Linux and macOS.
3. When Windows Defender Firewall asks, allow kookbox on **Private networks**, or phones on your Wi-Fi can't join. Your network must be set to Private.

`soundcard:` plays through `ffplay`, which comes with the Gyan and BtbN ffmpeg builds. It plays to the default output device. To use another device, set `SDL_AUDIO_DEVICE_NAME` to its name as shown in Sound settings, e.g. `Speakers (Realtek(R) Audio)`.

### Start with Windows

The zip includes `kookbox.cmd`, a launcher, and `install-task.ps1`, which installs a scheduled task (both also in [`deploy/windows`](https://github.com/jpmarr/kookbox/tree/master/deploy/windows)). Keep them next to `kookbox.exe` and edit the settings in `kookbox.cmd`. Then run this in an administrator PowerShell, signed in as the Windows user that kookbox should run as:

```powershell
powershell -ExecutionPolicy Bypass -File .\install-task.ps1
```

The task starts kookbox when Windows starts, before anyone signs in, and `kookbox.cmd` starts it again if it stops. It also allows kookbox through the firewall on Private networks. kookbox appends its output, including the first-run owner link, to `kookbox.log` in the data folder. The task can't use network credentials, so keep the music folder on this PC rather than on a password-protected share. Stopping the task doesn't stop kookbox itself, so stop both: `Stop-ScheduledTask kookbox; Stop-Process -Name kookbox`. To upgrade, stop both, replace `kookbox.exe`, then run the installer again. Running it again also restarts kookbox after you edit `kookbox.cmd`. To remove everything: `Stop-ScheduledTask kookbox; Stop-Process -Name kookbox; Unregister-ScheduledTask kookbox; Remove-NetFirewallRule -DisplayName kookbox`.

## Backups

Every night at `KOOKBOX_BACKUP_AT`, kookbox writes a consistent snapshot of the live database (`VACUUM INTO`) to `<data>/backups/kookbox-YYYYMMDD-HHMMSS.db`, mode 600, and keeps the newest `KOOKBOX_BACKUP_KEEP`. `kookbox admin backup [dest]` takes one immediately, even while the server runs. It never overwrites an existing file.

The backups sit on the same disk as the database, so copy them somewhere else too (for example `docker cp`, or a bind-mounted `KOOKBOX_BACKUP_DIR`). Also keep a copy of `<data>/secret.key` (or your `KOOKBOX_SECRET_KEY`). Without it, a restored database cannot unseal the Spotify link, and Spotify has to be linked again.

To restore, while kookbox is stopped:

1. Move `kookbox.db`, `kookbox.db-wal` and `kookbox.db-shm` aside together.
2. Copy the backup to `<data>/kookbox.db`, owned by the server's user (uid 10001 in Docker) with mode 600.
3. Start kookbox. Restoring a backup from an older version is fine, because migrations run at startup.

## Spotify

Spotify plays on the host's own Spotify Connect device (the desktop app, a speaker…), never through Kookbox's stream. Only the server owner links an account, which needs Spotify Premium.

1. As the server owner, open the room menu → **Admin ↗** → **Spotify account**. It walks you through the rest.
2. Register a new app at developer.spotify.com (Personal tier) just for Kookbox. Reusing an app carries over every scope it was ever granted. Add the redirect URI it shows (by default `http://127.0.0.1:8080/api/spotify/callback`; set `KOOKBOX_SPOTIFY_REDIRECT_URI` to `https://<host>/api/spotify/callback` if you serve Kookbox over HTTPS) and tick **Web API**. No client secret is needed (PKCE).
3. Paste the app's Client ID and save. It takes effect at once; no restart. Changing or removing it later disconnects Spotify. Acknowledge the terms and tap **Connect Spotify**. With the default `http://localhost:8080` public URL, do this on the server computer: Spotify returns to `127.0.0.1` and Kookbox hands you straight back to `localhost`, where your passkey session lives. Any other deployment links from the address Spotify account shows: the redirect URI's origin, so use an `https://` redirect URI to link from another device.
4. Under **Spotify in this room**, choose the Connect device and turn on **Use Spotify in this room** (one room at a time). Guests then get a Library | Spotify switch in search.
5. Optionally, under **Spotify account**, tap **Import a playlist into the library** to add one of your own (or collaborative) playlists, tagging every track. Spotify only shares the tracks of playlists the linked account owns or collaborates on; to import someone else's, add its songs to a playlist of your own first. Accounts linked before playlist import existed need **Link again** once.

**Back up `secret.key` together with `kookbox.db`.** The key seals the Spotify token stored in the database. If they are separated, or the key is lost, Kookbox can't read the token and the owner must link Spotify again; nothing else is affected. Kookbox refuses to start if `secret.key` is damaged or readable by other users, rather than silently replacing it.

A link lasts 180 days, and Spotify account reminds you to link again before it expires. Spotify tracks always start after a hard cut, never crossfaded. Rooms marked **Venue or commercial use** cannot use Spotify. Requested Spotify tracks join the library but never play in the background shuffle.

## Capture input

A room can take live audio from a loopback device, line-in or sound-card input. While the room plays a track on a device (a Spotify Connect device, for example), kookbox captures that input and plays it into the room stream. Browser speakers, Snapcast and sound-card sinks then hear it, and the timing stays lined up as for any other track. The rest of the time the input is closed.

```sh
KOOKBOX_CAPTURE="main=avfoundation::BlackHole 2ch"     # macOS: BlackHole, by its name in Audio MIDI Setup
KOOKBOX_CAPTURE="main=pulse:kookbox.monitor"            # Linux: a PulseAudio/PipeWire monitor source (pactl list short sources)
KOOKBOX_CAPTURE="main=alsa:hw:Loopback,1"               # Linux: the ALSA loopback module
KOOKBOX_CAPTURE="main=dshow:audio=CABLE Output (VB-Audio Virtual Cable)"   # Windows: ffmpeg -list_devices true -f dshow -i dummy
```

- Leave the device's own volume at 100%. The room's volume control sets the stream's level.
- Everything that reaches the captured input is mixed in, so route only the app you mean to capture.
- On macOS, kookbox reads the input through CoreAudio and needs microphone permission (System Settings → Privacy & Security → Microphone). Without it the input is silent. The other platforms capture with ffmpeg.
- If the input fails, kookbox logs it and retries every 2 s.
- You are responsible for having the right to capture and redistribute whatever you route into this input.

## Snapcast

[Snapcast](https://github.com/snapcast/snapcast) plays a room in sync on several speakers. kookbox writes the room's PCM into a snapserver TCP source, and each speaker runs `snapclient`.

```sh
brew install snapcast                                   # or: apt install snapserver snapclient
snapserver -c deploy/snapserver.conf                    # a "kookbox" source on 127.0.0.1:4953
KOOKBOX_MUSIC=~/Music KOOKBOX_SINKS="main=snapcast://127.0.0.1:4953" bin/kookbox   # needs ffmpeg on PATH
snapclient tcp://<server>:1704                          # on each speaker (before 0.32: --host <server>); Snapdroid on Android
```

Setting up speakers that keep running: [docs/guides/speakers-snapcast.md](docs/guides/speakers-snapcast.md).

- Each room needs its own `source` line (its own port and `name`) in `snapserver.conf`.
- kookbox logs the stream's status and connected client count from snapserver's JSON-RPC port (1705). Set `?control=off` to skip this.
- Snapclients play about 1 s (snapserver's `buffer`) behind the stream clock.
- In Docker, `--profile snapcast` runs a snapserver next to kookbox. See [Docker](#docker).
- `soundcard:` plays the room on the server's own audio output through ffmpeg (ffplay on Windows). In Docker it needs `/dev/snd` and the `audio` group. On Linux, use `plughw:` or `default` rather than `hw:`, which only accepts the card's native format.

Client development against a live server: run the Flutter web server, then point kookbox at it, so `/ws` and the client share an origin and stay cross-origin isolated.

```sh
cd client && flutter run -d web-server --web-port 5050 --no-web-resources-cdn          # hot reload (JS)
cd client && flutter run -d web-server --web-port 5050 --no-web-resources-cdn --wasm   # wasm check, no hot reload
KOOKBOX_DEV_AUTH=1 KOOKBOX_DEV_PROXY=http://localhost:5050 go run ./cmd/kookbox         # open http://localhost:8080
```

## Sonos

Kookbox can play a room on a Sonos speaker on the same network, without a Sonos account. The server owner chooses it under Admin > Speaker, which lists the speakers it finds on the server's own network (the /24 around its LAN address). The choice is saved and takes effect at once, even if the speaker was playing something else.

If the speakers are on another network, name one by address instead. Give it a fixed address (a DHCP reservation on your router); Admin then shows it but can't change it:

```sh
KOOKBOX_SINKS="main=sonos:192.168.1.30" bin/kookbox
```

- It works with S2 speakers (tested on a Sonos Move). S1 speakers are untested. If the speaker is grouped, the whole group plays, so give a group to one room only.
- The speaker must reach kookbox over plain http. The address is detected; in Docker, set `KOOKBOX_LAN_IP` or `KOOKBOX_LAN_URL`.
- If the speaker is playing something else when kookbox starts, or someone picks another source or pauses it on the speaker, kookbox leaves it alone. To take it back, tap it again under Admin > Speaker, pause and play the room in kookbox, or press play on the speaker if it was only paused.
- The room's volume control sets the speaker's own volume, or the group's, and changes made on the speaker or in the Sonos app show in kookbox within a few seconds. Starting to play on a speaker keeps the volume it had. A Sonos with a fixed line-out volume can only be turned up or down on the amplifier.
- Sonos plays about 4 seconds behind. When Sonos speakers are a room's only outputs, `/display` shifts now-playing to match while its own speaker is off; `?latency=` in `KOOKBOX_SINKS` adjusts that.
- If the room also plays Spotify on a device, set `KOOKBOX_SPOTIFY_HANDOVER=5s` so the end of a track on Sonos doesn't overlap Spotify.
- The speaker shows the address it plays from to anyone on your network, and that address includes a key to the room stream. Rotating the room's stream key replaces it.

## Soak testing

`cmd/kookbot` connects bots to a server running with `KOOKBOX_DEV_AUTH=1` over the real protocol:

- `skipper` skips the current track every 750 ms.
- `lemming` requests a random track up to once a second, sometimes searching instead.
- `voter` starts skip polls and votes in open ones.
- `flapper` drops and rejoins, resuming from its cursor or starting fresh.
- `auditor` compares a fresh snapshot with the queue it built from events.

`scripts/soak-bots.sh` generates a sine-tone library with ffmpeg, starts a throwaway server on loopback and runs kookbot against it; `make soak-bots` (`SOAK_DURATION`, `SOAK_MIX`) is what CI runs. A run fails on:

- a seq gap, a bad resume, a queue op the client would reject, a live resync, or an audit mismatch;
- an `INTERNAL` or `UNAVAILABLE` answer, a command timeout, or a connection the server closed;
- a command p99 over `-p99`, or no successful activity for a personality in the mix;
- goroutines not returning to the baseline after the bots leave (`goroutines.txt` is saved), or heap over its bounds (advisory on the `-race` run);
- the server dying, failing `/healthz`, or logging a data race, panic or room handler failure.

`soak-out/report.json` holds the outcome counts, latencies and resource samples. `bin/kookbot -h` lists every flag.

Layout: `cmd/kookbox` (server), `cmd/kookbot` (soak tester), `internal/` (server packages), `proto/` (schema), `gen/go` and `client/lib/proto` (generated), `client/` (Flutter web app), `tools/` (pinned dev tools).

Never commit secrets: configuration comes from the environment and `/data`, and `.gitignore` blocks the usual credential files.
