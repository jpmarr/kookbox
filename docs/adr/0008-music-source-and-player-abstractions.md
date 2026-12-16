# ADR-0008: Separate MusicSource (catalogue) from Player (output), with two playback models

- Status: Accepted (approved with the plan, 2026-12-16)
- Date: 2026-12-16

## Context
In the 2016 rewrite `IMusicSource` also handed out players (`RequestPlayerAsync`). Today's sources split into ones we can **pull audio from** (local, Subsonic, Jellyfin, Audius) and ones that only **play on their own device** (Spotify Connect, and effectively YouTube and Apple in a browser). Outputs split into ones that **consume a stream URL or PCM** (browser, Snapcast, Cast, Sonos radio, OwnTone) and ones that **are** the source's own device.

## Decision
- `MusicSource` covers catalogue only (search, browse, resolve, art) and declares its `Delivery`: `AudioStream` or `ExternalDevice`. `AudioStream` sources also implement `Open(ref, offset) → AudioReader`.
- `Player` is driven by the room timeline. There are two kinds:
  - **RoomStream player** (the mixer): decodes via ffmpeg, crossfades within stream segments, encodes one stream per room, and fans out to **StreamSinks** (browser speaker, Snapcast; later Cast, Sonos, OwnTone).
  - **ExternalDevice player** (Spotify Connect): controls a remote device and emits Started/Position/Ended events from polling.
- The room **timeline** alternates segments with **hard cuts** at model boundaries (required by Spotify policy III.7) and optional crossfades inside stream segments.
- A source is requestable in a room only if a compatible player is configured there.
- The full interface sketch is in `docs/music-sources.md §1`.

## Consequences
- Adding an output (Chromecast, Sonos) means writing a StreamSink with no change to the room logic.
- Adding a browser-only source later (YouTube, Apple) adds a third player kind, **DisplayEmbed** (the `/display` page plays it visibly and reports events back). The interface already allows it.

## Sources
- See docs/music-sources.md#sources.
