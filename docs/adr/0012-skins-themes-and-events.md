# ADR-0012: Skinnable from day one: skin × room theme × event overlay

- Status: Accepted (user, 2026-12-16)
- Date: 2026-12-16

## Context
The user wants:
- neo-gel as the starting look, but **skinnable from the start**;
- per-room **themes** (each room has its own vibe);
- occasional **events** (e.g. Christmas) that change things up and then **revert** to the room default;
- a lot of visual flair.

Flutter web can't load new Dart code or new shaders at runtime, but it can apply data (tokens, uniforms, assets) at runtime.

## Decision
Three layers, resolved on the server and tweened on the client:
1. **Skin** (code, compiled in): implements `Skin` and supplies builders for named **slots** (background, queueTile, playingTile, pollPie, toast, tabBar, balloon, avatarFrame, chartRow, statusOverlay, quotaStrip, displayHero), a shader set, FX slots, a motion profile, and default **tokens**. The skin also declares a token schema. The first skin is `neo-gel`. A deliberately different second skin (e.g. `minimal-dark`) is built early, while the API is still small, to prove the slot API is general.
2. **Room theme** (data): a token set, validated against the skin's schema (palette, type ramp choice, radii, gloss, texture/art assets, background shader id + uniforms, particle presets, album-art accent toggle, sound cues). Stored per room and edited in `/admin` with a live preview and a contrast check.
3. **Event overlay** (data plus schedule): a partial token patch plus FX activations (e.g. `weather: snow`), seasonal-track tags, a start/end (or yearly recurrence such as Dec 1 – Jan 1) and a priority. The **room actor schedules it**, emits `ThemeChanged` at the start and end, and reverts automatically. Overlapping events merge by priority.

**Resolution:** `skin defaults ← room theme ← active events (by priority) ← user a11y overrides`. The server sends the resolved tokens. Clients tween tokens (about 800 ms) and cross-fade FX layers.

## Consequences
- Every widget gets its colours, shapes, motion and effects through slots and tokens, never hard-coded. Lints and code review enforce this, and the cost is up-front discipline.
- New effects (shaders or Flame FX) ship with client releases. Themes can only combine and parameterise what the build contains, which is acceptable because the client is embedded in the server binary.
- The `/admin` theme editor and event scheduler are their own roadmap items, and `/display` is the showcase.

## Addendum (user, 2026-12-19): seasonal tracks are library tags
The per-room, per-track seasons (`room_track_seasons`, a tag and/or a yearly window) are replaced by library-wide tags, so there is one tag vocabulary.
- A library tag can be marked **seasonal**. A track carrying a seasonal tag is held back from filler unless an active event's season tags name one of its seasonal tags.
- An event's `season_share` boosts every track carrying one of its season tags, seasonal or not, so an event can also boost an ordinary tag such as `party`.
- Per-track yearly windows are gone; dates come only from events. Per-room restriction is the job of room tag filters, and an event may carry its own while it is active.
- Renaming, merging or deleting a tag rewrites events' season tags to match.
- `SetTrackSeasons` stays in the protocol, deprecated, and is always rejected.
