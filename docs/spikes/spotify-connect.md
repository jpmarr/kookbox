# Spike S3: Spotify Connect control on a Personal-tier app

- Date: 2026-12-17
- Harness: [`spikes/spotify/`](../../spikes/spotify/) (throwaway, own Go module, stdlib only). Raw results: `spikes/spotify/results/`
- Context: [ADR-0009](../adr/0009-mvp-music-sources.md), [music-sources.md](../music-sources.md#spotify)
- Status: **desk research done; live measurements pending the host's one-time consent** (see [Running it](#running-it)).

## Verdict

_Pending live measurements._ Desk findings so far change nothing in ADR-0009's design, and add three requirements for the real source (quota handling, refresh-token lifetime, Premium check). See [Design notes](#design-notes-for-the-real-source).

## Running it

```sh
# once: KOOKBOX_SPOTIFY_CLIENT_ID=<id> in the main checkout's .env.local (git-ignored)
cd spikes/spotify
go run . auth                      # opens the browser; host clicks Allow
go run . devices
go run . watch -strategy timer -after 20s -uri spotify:track:<short track>
go run . watch -strategy poll  -after 20s -uri spotify:track:<short track>
go run . handback -rounds 3 -segment 8s
go run . search
```

The first run appends a random `KOOKBOX_SECRET_KEY` to `.env.local`. The token store (`token.db`, git-ignored) is AES-256-GCM sealed with that key.

## Questions and answers

| # | Question | Answer | Evidence |
|---|---|---|---|
| 1 | PKCE, host only, minimal scopes | _pending_ | |
| 2 | Refresh token encrypted at rest | Harness seals it with AES-256-GCM; tests prove no plaintext, tamper and wrong-key rejection | `spike_test.go` |
| 3 | Device listing | _pending_ | |
| 4 | Play a URI on a chosen device | _pending_ | |
| 5 | End-of-track detection | _pending_ | |
| 6 | Autoplay bleed after our URI | _pending_ | |
| 7 | Hand-back gaps, no overlap | _pending_ | |
| 8 | Search under the cap | Docs: `limit` max is **10**, default **5** (Feb 2026 changelog). Live probe _pending_ | |
| 9 | Policy | See below | |

## API facts (docs read 2026-12-17)

- **Endpoints we need are all still available** after the February 2026 changes: `GET /me/player`, `GET /me/player/devices`, `PUT /me/player/play`, `PUT /me/player/pause`, `GET`/`POST /me/player/queue`, `GET /tracks/{id}`. The batch `GET /tracks` is gone.
- **The user object no longer has `product`**, so we cannot check for Premium from the profile. The real source must detect it from the player's error responses (`PREMIUM_REQUIRED`).
- **Rate limits are not published.** Personal quotas are per account and shared across all of the developer's Personal apps. There are two kinds of 429:
  - `reason: QUOTA_EXCEEDED`: stop and do not retry. The harness does this.
  - No reason: a rate limit. Wait for `Retry-After` and retry 3–5 times at most.
- **Refresh tokens**: a refresh *may* return a new refresh token, and if it does, the old one stops working. Store it. Tokens last **180 days from consent**, and refreshing does not extend them. So the host must re-authorise twice a year. After `invalid_grant`, the admin UI must ask the host to re-link.
- **Redirect URI**: loopback `http://127.0.0.1:<port>/callback` is allowed, and `localhost` is not. With PKCE, any loopback port works if the path matches. For a server reached on the LAN as `http://kookbox.lan`, the redirect needs either HTTPS or a loopback hop. See [Design notes](#design-notes-for-the-real-source).

## Policy (Developer Policy effective 7 Jan 2027, read 2026-12-17)

| Clause | Text (short quote) | Our design | Assessment |
|---|---|---|---|
| III.4 | "Do not create … any non-interactive internet webcasting service", e.g. "plays content from a single source to several simultaneous listeners" | Playback happens only on the host's own Connect device, in one room. Guests choose the songs. Nothing is streamed over the internet. | The audio is not webcast. Guests interacting by choosing songs is the opposite of "non-interactive". **Grey area: acceptable for a home party; re-check the wording after 7 Jan.** |
| III.7 | "Do not permit any device or system to segue, mix, re-mix, or overlap any Spotify Content with any other audio content" | Hard cuts. Spotify is paused before our stream resumes, and our stream stops before Spotify starts. No ducking or announcements over Spotify. | **Compliant if the hand-back never overlaps.** Live measurement _pending_ |
| III.10 | "personal, non-commercial use … can't be broadcast or played publicly from a business"; "Do not build products … targeted for use by businesses" | Home use. A room flag for "venue / commercial use" disables Spotify. | Compliant for home use. The venue flag is **mandatory**, not optional. |
| IV.2 | "commercial uses are not permitted" | No paid entry, tips or sponsorship tied to Spotify rooms | Compliant. Keep monetisation features out of Spotify rooms. |
| III.3 | "Do not create an agent or assistant (including any AI agent…)" | Not applicable today | **Constraint on future features**: no voice or AI DJ that drives Spotify. |
| Tiers | Personal: owner + up to 5 added users; "The app owner needs Spotify Premium" | Only the host authorises | Compliant. Every self-hoster registers their own app. |

## Also found

- **Spotify Soloist** (announced 2026-12-08): an official headless player for Linux, Mac and Windows, "available for personal use". It could turn the `/display` box or the server itself into a Connect device without the desktop app. **Follow-up spike candidate.** It is not evaluated here.

## Design notes for the real source

_To be completed after the live runs._
