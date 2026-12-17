# Spike S3: Spotify Connect control on a Personal-tier app

- Date: 2026-12-17
- Harness: [`spikes/spotify/`](../../spikes/spotify/) (throwaway, own Go module, stdlib only). Raw results: [`spikes/spotify/results/`](../../spikes/spotify/results/). Device IDs and names are redacted.
- Setup: a fresh Personal-tier app; the host's Premium account; the Spotify desktop app on the dev Mac as the Connect device.
- Context: [ADR-0009](../adr/0009-mvp-music-sources.md), [music-sources.md](../music-sources.md#spotify)

## Verdict

**Go: Spotify via Connect control stays in the MVP**, as ADR-0009 says. Every mechanism the design needs works on a Personal-tier app today, with sub-second control latency and no rate limiting at our polling rate. The policy fits a home jukebox, provided the guard rails already in ADR-0009 are mandatory.

The real source needs four things this spike found:
1. **Don't match on track URIs.** Spotify relinks tracks, and the URI reported back differs from the one requested.
2. **Detect the end from progress, not from `duration_ms`.** Progress freezes about 1 s before `duration_ms`, then the player stops at 0.
3. **Check the granted scopes**, and tell the host to use a dedicated app. Spotify accumulates grants per app, and our first app came back with nine scopes.
4. **Plan for re-linking every 180 days**, and handle `QUOTA_EXCEEDED` by stopping, not retrying.

The policy has to be re-read once it takes effect on 7 Jan 2027. The search cap in particular is documented but not yet enforced.

## Running it

```sh
# once: KOOKBOX_SPOTIFY_CLIENT_ID=<id> in the main checkout's .env.local (git-ignored)
cd spikes/spotify
go run . auth                      # opens the browser; the host clicks Allow
go run . devices
go run . watch -strategy poll -from-end 30s -after 20s
go run . handback -rounds 3 -segment 6s
go run . search
go run . refresh                   # forces a token refresh and records the scopes and rotation
```

The first run appends a random `KOOKBOX_SECRET_KEY` to `.env.local`. The token store (`token.db`, git-ignored) is sealed with AES-256-GCM using that key. Results contain device IDs and names, so redact them before committing.

## Questions and answers

| # | Question | Answer |
|---|---|---|
| 1 | PKCE, host only, minimal scopes | **Works.** Consent took one click and granted exactly `user-read-playback-state user-modify-playback-state`. No client secret exists anywhere. **But** a reused app returned 9 scopes on refresh (see [Scope accumulation](#scope-accumulation)). |
| 2 | Refresh token encrypted at rest | **Works.** AES-256-GCM with associated data. Tests prove: no plaintext on disk, tampering rejected, wrong key rejected. A refresh did **not** rotate the refresh token in 4 tries, but the code must still store a new one when it comes back. |
| 3 | Device listing | **Works.** The desktop app shows as type `Computer` with volume control. It is listed even when inactive. Sleep and app-closed behaviour were not tested. |
| 4 | Play a URI on a chosen device | **Works.** `PUT /me/player/play?device_id=` returns 204 in about 55 ms. `/me/player` shows the new track progressing **0.2–0.7 s** after the call. The reported URI is a **relinked** one (`4cOdK2…` requested, `0yNttA…` played). |
| 5 | End-of-track detection | **Works, ~0.4–1.5 s after the audio ends.** Progress froze at 212,573 ms on a 213,560 ms track in both runs, then `is_playing=false` and `progress_ms=0`. Polling every 2 s in the last 20 s, and every 0.5 s in the last 5 s, detected the stop within 0.4 s of the prediction. A timer-only pause never fires first, because the track stops on its own. Prediction jitter is ±250 ms per poll. |
| 6 | Autoplay bleed | **None observed.** After a single-URI play with repeat off, the player stayed stopped at progress 0 for 10–20 s. We still send a pause after the end, as a cheap safety net, since the host's Autoplay setting might differ. |
| 7 | Hand-back gaps, no overlap | Our audio → Spotify: **0.59–0.94 s**. Spotify → our audio: **0.48–0.60 s**, waiting for a confirmed pause each time. These are measured from API state over 3 rounds. **There is no overlap by construction**, because each side is confirmed stopped before the other starts. Nobody listened to confirm. |
| 8 | Search under the cap | **The cap is documented but not enforced yet.** `limit=50` returned 50 results, and no `limit` returned 20, not the documented 5. `total` is not a real total: it grows as you page (16 → 20 → 25 → 31). The real source should request `limit=10`, paginate until a short page, and ignore `total`. |
| 9 | Policy | Fits a home jukebox with ADR-0009's guard rails. See below. |

API latency over 203 calls (p50 / max): `GET /me/player` 93 / 575 ms; `GET /me/player/devices` 73 / 185 ms; `PUT …/play` 56 / 113 ms; `PUT …/pause` 56 / 62 ms; `GET /search` 279 / 476 ms. **No 429s** at all, including about 1 poll per second near track ends.

## Scope accumulation

The first Client ID came from an **older app**. Consent granted the 2 requested scopes, but every refresh returned 9 of them, including `streaming`, `playlist-modify-private`, `user-read-email` and the retired `user-read-birthdate`. Spotify keeps every grant a user has ever given to the same app, and a refresh returns all of them. A fresh app fixed this: consent and refresh both returned exactly 2 scopes.

What the real source must do:
- Compare the granted `scope` with the expected set after consent **and after every refresh**.
- If the grant is broader, warn the host in the admin UI. The fix is to remove access at spotify.com/account/apps, or to use a new app.
- Tell self-hosters to register a **dedicated** app for Kookbox, never a reused one.

## API facts (docs read 2026-12-17)

- **All the endpoints we need are still available** after the February 2026 changes: `GET /me/player`, `GET /me/player/devices`, `PUT /me/player/play`, `PUT /me/player/pause`, `PUT /me/player/seek`, `GET`/`POST /me/player/queue`, `GET /tracks/{id}`. The batch `GET /tracks` was removed.
- **The user object no longer has `product`**, so Premium can't be checked from the profile. Detect it from player errors (`PREMIUM_REQUIRED`) instead.
- **`linked_from` was removed from tracks**, which is why relinked URIs can't be mapped back. Identify "our" track by the change after the play call, then follow whatever URI is actually playing.
- **Rate limits are not published.** Personal quotas are per account and shared across all of the developer's Personal apps. A 429 with `reason: QUOTA_EXCEEDED` means stop, with no retry. A 429 with no reason is a rate limit: honour `Retry-After` and retry 3–5 times at most.
- **Refresh tokens** last **180 days from consent**, and refreshing does not extend them. A refresh may return a new token, and if it does, the old one dies. `invalid_grant` means re-link.
- **Redirect URI**: `http://127.0.0.1:<port>/callback` is allowed, and `localhost` is not. With PKCE, any loopback port works if the path matches.

## Policy (Developer Policy effective 7 Jan 2027, read 2026-12-17)

| Clause | Text (short quote) | Our design | Assessment |
|---|---|---|---|
| III.4 | "Do not create … any non-interactive internet webcasting service", e.g. "plays content from a single source to several simultaneous listeners" | Audio plays only on the host's own Connect device, in one room. Guests choose songs. Nothing is streamed over the internet. | Not webcasting, and guests choosing songs makes it interactive. **Grey area: acceptable for a home party; re-check the wording after 7 Jan.** |
| III.7 | "Do not permit any device or system to segue, mix, re-mix, or overlap any Spotify Content with any other audio content" | Hard cuts. Each side is confirmed stopped before the other starts. No ducking or announcements over Spotify. | **Compliant as measured** (no overlap by construction; gaps of 0.5–0.9 s). |
| III.10 | "personal, non-commercial use … can't be broadcast or played publicly from a business"; "Do not build products … targeted for use by businesses" | Home use. A room flag for "venue / commercial use" disables Spotify. | Compliant for home use. The venue flag is **mandatory**. |
| IV.2 | "commercial uses are not permitted" | No paid entry, tips or sponsorship tied to Spotify rooms | Compliant. Keep monetisation out of Spotify rooms. |
| III.3 | "Do not create an agent or assistant (including any AI agent…)" | Not applicable today | **A constraint on future features**: no voice or AI DJ driving Spotify. |
| Tiers | Personal: owner + up to 5 added users; "The app owner needs Spotify Premium" | Only the host authorises | Compliant. Each self-hoster registers their own app. |

## Not tested

- The device asleep, the app closed, or a second device such as a phone or speaker: `devices` only showed the Mac.
- How long the gaps are by ear, beyond the API timings. Nobody listened during the hand-back run.
- Behaviour when the host pauses or skips from the Spotify app mid-track. The poll strategy would treat that as "ended". The real source should tell the two apart.
- Two consecutive Spotify tracks, which could use `POST /me/player/queue` to avoid the gap. This is a later optimisation.

## Also found

- **Spotify Soloist** (announced 2026-12-08): an official headless player for Linux, Mac and Windows, "available for personal use". It could make the `/display` box or the server itself a Connect device, with no desktop app needed. **Follow-up spike candidate.**

## Design notes for the real source

- **Auth:** PKCE with the two scopes. Validate the granted scope on consent and on every refresh. Seal the refresh token in SQLite with AES-256-GCM, keyed from env (ADR-0005, architecture.md). Show "re-link needed" on `invalid_grant`, and a reminder before the 180-day expiry.
- **Player (`ConnectDevice`):**
  - **Start:** set repeat off on the device, `play(uris=[one])`, then poll at 150 ms until a fresh track is progressing (≤10 s, otherwise an error). Adopt the reported URI.
  - **End:**
    1. Re-predict the end from every poll.
    2. Poll every 10 s mid-track, every 2 s in the last 20 s, and every 0.5 s in the last 5 s.
    3. Treat `is_playing=false && progress=0`, a changed item, or progress frozen across two polls near the end as the end.
    4. Then send a pause as a safety net.
  - **Hand-back:** stop our stream, then `play`. In the other direction, `pause`, wait for a confirmed pause, then start ours. Budget about 1 s of silence at each Spotify boundary in the queue timing.
  - **Errors:** a 429 with no reason uses `Retry-After` with at most 3 retries. `QUOTA_EXCEEDED` disables the source for the room until the next hour. `PREMIUM_REQUIRED` and `NO_ACTIVE_DEVICE` show up as room-level states for the host.
- **Search:** `limit=10`, paginate until a short page, ignore `total`. Expect about 280 ms per page.
- **Policy guard rails** (ADR-0009, now confirmed as requirements): hard cuts only; the venue/commercial room flag disables Spotify; host-only auth; no AI/voice agent driving Spotify; re-review after 7 Jan 2027.
