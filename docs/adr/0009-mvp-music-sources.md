# ADR-0009: MVP music sources are local files, Navidrome/OpenSubsonic and Spotify Connect

- Status: Accepted (user, 2026-12-16)
- Date: 2026-12-16

## Context
The full research matrix is in `docs/music-sources.md`. Key facts as of 2026-12-16:
- On 2026-12-08 Spotify replaced Development Mode with a **Personal** tier (owner with Premium plus up to 5 users, non-commercial) and a **Business** tier (verified registered business only). New terms take effect 2027-01-07. Search is capped at 10 results. Player endpoints remain.
- The Web Playback SDK `connect()` hangs for dev-mode apps, and librespot can no longer obtain audio keys.
- TIDAL web playback is still preview-only and Deezer is closed to individuals.

## Decision
The MVP ships three sources:
1. **Local files**: tags plus a watcher; ffmpeg decode.
2. **Navidrome/OpenSubsonic**: API-key auth, proxied streams.
3. **Spotify via Connect control**: a Personal-tier app; **only the host** authorises; play on a chosen Connect device; hard cuts at boundaries; disabled when a room is flagged for venue or commercial use.

Outputs: the `/display` browser speaker, Snapcast, and the server sound card.

A **Spotify Connect spike** comes first, because it carries the most external risk.

## Consequences
- Two playback models from day one (ADR-0008), which costs more up front but makes later sources cheap.
- The policy is re-reviewed after 2027-01-07. If the spike fails (device control is unreliable or policy blocks it), Spotify drops to post-MVP and nothing else changes.
- 2026-12-17, decided by the user while planning the Spotify source: two clauses the spike's policy table missed are accepted as risks, to be re-read after 2027-01-07.
  - Policy III.5 (no integration with streams from another service): rooms keep mixing Spotify with other sources, with hard cuts.
  - Terms IV.3.1.1 (no persistent databases of Spotify Content): requested Spotify tracks stay in the library.
- Rejected for now: Web Playback SDK, librespot/go-librespot, TIDAL, Deezer. Later: Jellyfin, Chromecast, Sonos, AirPlay via OwnTone, Audius, and a spike for Apple.
- 2026-12-19, decided by the user: YouTube is rejected. Its terms allow only a visible player (≥200×200) with its own controls and ads, so YouTube audio would come only from the `/display` device. That wasn't worth building.

## Sources
- See docs/music-sources.md#sources (Spotify blog 2026-12-08, access tiers, policy, migration guide, forum threads).
