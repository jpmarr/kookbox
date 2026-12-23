# Client: Flutter web (wasm), skins, themes, motion and flair

The user accepted these on 2026-12-16:
- **neo-gel** as the starting skin;
- **skinnable from day one**;
- per-room **themes** plus time-boxed **event themes** (for example Christmas) that revert to the room's default;
- **high visual flair**: expect requests for shaders, particles and similar effects, using Flame where it helps (it worked well in *wordgame*).

The decisions are in [ADR-0010](adr/0010-flutter-web-client.md) and [ADR-0012](adr/0012-skins-themes-and-events.md).

## 1. Platform constraints (Flutter 3.50, Nov 2026)

| Browser | Default build | Notes |
|---|---|---|
| Chromium 137+ (desktop and Android) | **dart2wasm + skwasm** | Older versions fall back to dart2js + CanvasKit |
| Safari 26.2+ (macOS and iOS) | dart2js + CanvasKit by default | Opt in to wasm with `wasmAllowList: { webkit: true }` |
| Firefox 147+ | dart2js + CanvasKit by default | Opt in with `wasmAllowList: { gecko: true }` |

Consequences for us:

- **Every visual must look right on both renderers** (skwasm and CanvasKit). CI builds `--wasm`. A visual-regression job renders golden screens under Chromium (wasm) and WebKit (CanvasKit). We also trial the Safari/Firefox allow-list opt-in behind a flag; most listeners will be on iPhones.
- **Visual goldens.** `client/lib/visual_main.dart` is a separate entry point. It renders fixture scenes (queue, polls, toasts, display) for each skin, with and without the Christmas event, at `fx=lite` with a frozen frame clock and no server. `client/visual` screenshots every scene and diffs it against the goldens in `client/visual/goldens/<browser>/` (pixelmatch, at most 0.1 % of pixels may differ). Chromium must report `flt-renderer=skwasm` and runs in the pinned Playwright arm64 Linux image. WebKit must report `canvaskit` and runs natively on macOS, because Linux WebKit cannot render our fragment shaders. The `Visual` workflow runs both on every PR and uploads expected/actual/diff images when a scene fails. Run `make visual`, or `make visual-update` to rewrite the goldens (the workflow's `update` dispatch does the same). Any golden change must be reviewed in the PR. Until the CanvasKit shader bug is fixed, the WebKit neo-gel goldens record its broken shader surfaces.
- **Multi-threaded skwasm** (rendering on a worker with OffscreenCanvas) needs `Cross-Origin-Opener-Policy: same-origin` and `Cross-Origin-Embedder-Policy: credentialless` (or `require-corp`). The Go server sets these on the app shell. Album art and the audio stream come from the same origin (proxied), so COEP doesn't block them.
- **Fragment shaders** (`FragmentProgram.fromAsset`) work on web (CanvasKit and skwasm), are **GLSL fragment-only** (no vertex shaders), and are **compiled at build time**. Themes can therefore *parameterise* shaders (uniforms, textures, colours) but cannot ship new shader code at runtime. New effects need a client release, which is fine because the web build is embedded in the server binary.
- **Flame 1.38.2** is pub.dev "WASM-ready" and supports Web. Device APIs (orientation, fullscreen) are no-ops on web, and `flame_audio` pre-caching doesn't work on web. We don't use Flame audio anyway.
- Build with `--web-content-hash` (new in 3.50) for hashed assets. The server serves hashed files `immutable` and the shell `no-cache`.

## 2. App structure

```
client/
  lib/
    app/            router (go_router): /, /room/:id, /admin/:id, /display, /join#t=, /pair#c=, /handoff#t=, /signin
    proto/          generated protobuf (buf → protoc_plugin)
    net/            WebSocket client: reconnect + backoff, snapshot/resume, command futures
    state/          Riverpod 3 providers: session, room projection, library, charts, theme
    domain/         pure Dart: quota countdown, poll prediction, queue diffing → animation ops
    skin/           Skin interface + registry; neo_gel/ (default skin)
    theme/          ThemeTokens, resolver (skin defaults ← room ← event ← user a11y), token tweening
    motion/         retargeting tweens, springs, easing set, choreography (recipes)
    fx/             shaders/*.frag + painters; flame/ (FX layers: particles, snow, confetti)
    features/       queue/, library/, users/, charts/, toasts/, quota_strip/, display/, admin/
  shaders/          *.frag (declared in pubspec)
```

### State management

Use **Riverpod 3** (stable since Sept 2025; 3.4.x current). The room state is a **projection**: `Snapshot` + ordered `RoomEvent`s are applied by a pure reducer to an immutable `RoomState`. The UI reads `RoomState`. Separately, a **queue choreographer** diffs consecutive `RoomState`s into *animation operations* (insert, move, collapse, promote-to-playing, poll-win), so the views animate from the diff rather than from raw events. That keeps animation correct after a resync.

## 3. Motion system

The legacy animator's best trait was **retargeting**: starting a new animation on a property that is already animating continues from its current value, and completions chain. We rebuild that as a first-class primitive:

- `Retarget<T>`: an animated value with `animateTo(target, duration, curve)`. If it is mid-flight, it restarts from the **current value and velocity** (spring or curve blend), so nothing jumps. Completion futures chain or cancel as in the legacy engine.
- Two drivers: **curves** (InOutSine, InOutCubic, Bounce, Elastic, OutBack from the legacy set) for choreographed moments, and **springs** (`SpringSimulation`) for direct manipulation (drag-to-rate, swipe-to-vote). A skin chooses its **motion profile** (durations, overshoot, spring stiffness). neo-gel uses 500 ms standard and 400 ms for polls, as in the legacy client.
- **Recipes** (choreography presets), kept from the legacy client: new tile fades in and grows while the avatar and balloon slide in with OutBack; played tiles shrink to 35 px at half alpha; the playing tile grows (OutBack) with a bounce; a won poll collapses; chart entries stagger in with OutBack; toasts queue with "n of m" and vote toasts jump the queue.
- **Reduced motion:** if the user or OS prefers it, recipes degrade to fades, and particles and shaders become static.
- The legacy "InOutSine" was really out-in (a sign slip in the port of Penner's formula). We use the standard InOutSine; the other curves match the legacy formulas.
- **Choreography:** `domain/choreography.dart` diffs two queue views into ops (insert, collapse, promote, retire, poll-ended, update). The playing entry is never also a queue tile, so the window between TrackChanged and its queue remove can't duplicate one. A snapshot, a replay or a new epoch produces *historical* ops, which use plain fades and moves and never celebrate a poll result the user didn't watch. `motion/queue_choreographer.dart` (`QueueChoreographer`, kept out of `domain/` so the diff stays pure Dart) diffs each state as it arrives, so several events in one frame lose nothing, and only a voted-off result that was seen live leaves with a win. `motion/choreographed_queue.dart` keeps one tile per entry id across the history, playing and queued roles and lays them out as a **flow**: each tile sits below the animated heights of the tiles above it, so insertions grow in and removals collapse, pushing neighbours along without overlapping them however events are timed. A reorder, or a tile leaving the flow to fade in place (reduced motion, snapshot reconcile), is absorbed into a per-tile offset that eases back to zero (FLIP).
- **Demo:** `/motion` (debug builds, or `--dart-define=KOOKBOX_DEMOS=true`) has a retarget playground and a seeded kookbot-style event simulator with a 30 ms burst mode, a reduced-motion toggle and slow motion.
- One `Ticker`-driven frame clock is shared by motion, shaders (`uTime`) and Flame layers, so effects stay in sync with the music. The server sends the stream position and tempo hints (BPM tags where present) for beat-pulsed effects.

## 4. Skins, themes and events

These are three layers. See [ADR-0012](adr/0012-skins-themes-and-events.md).

| Layer | What it is | Where it lives | Changes at runtime? |
|---|---|---|---|
| **Skin** | Structure and rendering: widget builders for each slot (queue tile, playing tile, poll, toast, tab bar, background, balloon), painters, shader set, motion profile, default tokens | Dart code compiled into the client; selected by id (`neo-gel`, later e.g. `retro-2008`, `minimal-dark`) | Switchable by id, but only to skins compiled into the build |
| **Room theme** | Data: palette, typography choice, textures and art, background shader + uniforms, particle presets, corner radii and gloss strength, accent-from-album-art on/off, sound cues | JSON in the DB, edited in `/admin`, pushed to clients via `ThemeChanged` | Yes, live (tokens tween over ~800 ms) |
| **Event overlay** | A *partial* theme patch plus FX (e.g. Christmas: snow layer, red/green/gold palette, frosted gel, seasonal-track boost), with `start`/`end`, recurrence and priority | DB; scheduled by the room actor | Yes: applies at start and **reverts automatically** at end |

**Resolution order:** `skin defaults ← room theme ← active event overlay(s), by priority ← user accessibility overrides` (contrast, reduced motion, text scale). The server computes and sends the resolved theme together with the active event, so every client and the `/display` switch at the same moment. The client only tweens between token sets.

**Contract:** a skin declares which **token keys** and **FX slots** it supports. Themes are validated against the active skin in `/admin` (preview + contrast check), so a room theme can never put the UI into an unreadable state.

**In code:**
- Every skin includes the core token keys in `lib/theme/core_tokens.dart` (palette, radii, spacing, avatar colours) and may add its own.
- Invalid theme values are dropped and reported, never rendered.
- Feature widgets (`lib/features`, `lib/ui`) get colours, curves and animation durations only from the skin, tokens or `MotionScope`. `test/lint/style_guard_test.dart` enforces this. A line can opt out with `// style-guard: <reason>`.
- `/skins` (debug builds, or `--dart-define=KOOKBOX_DEMOS=true`) previews every slot. It can switch skin, room preset, the Christmas event and high contrast at runtime.
- The room and `/display` pages mount `RoomThemeSync`. It converts the room's `ResolvedTheme` with `themeFromProto`, which drops tokens and FX this build doesn't know and fills gaps from the skin's defaults, and feeds `serverThemeProvider`. `SkinScope` then tweens the tokens and cross-fades FX. Leaving the page reverts to the skin's defaults.
- **Accent from album art** (`art.accent`, a core flag, off by default): when on, `SkinScope` replaces `color.accent` with the most saturated dominant colour of the ambient art (`lib/theme/art_accent.dart`). It uses the nearest lightness that passes every skin contrast pair on the accent or onAccent, and accent-as-text pairs are held to 4.5:1. onAccent becomes black or white where needed. If no lightness passes, the theme's own accent stays. The change tweens on each track. On mid-tween frames the accent is nudged so onAccent stays at 4.5:1. High contrast ignores the art. While new art loads, the previous accent stays.
  - **Art source:** the art comes from `AmbientArtSync`, the same source as Neo-gel's `bg.artTint`. The room page uses the **live** now-playing track. `/display` uses the **heard** track, so the accent changes when the room hears the new song. Each surface follows its own art, and its accent and background glow always match.
  - Event packs set `art.accent: false`, so an event's own accent wins.
- **Sound cues** (`sound.request`, `sound.pollStart`, `sound.pollEnd`, `sound.track`, `sound.event`: core choice tokens, `off` or a bundled sound; plus `sound.volume`). Every cue is off by default. The Christmas pack sets a sleigh bell for event start and a jingle for requests. Only `/display` plays cues (`lib/features/display/display_cues.dart`), and only for live, non-replayed server events. The track cue waits until the speaker reaches the new track. An event cue plays once per event per page. The sounds are synthesised by `client/tool/cue_synth.dart` (`make cue-sounds`; see `client/assets/SOUNDS.md`).
- **`/admin/:room`** opens from the room menu (**Theme & events**) for members with `manage_room` and the server owner; anyone else sees a short refusal.
  - **Theme** tab: a split studio. Controls are generated from the skin's schema and grouped (palette, shape & gel, background shader, avatars), with per-skin presets, named themes saved on the server for every room, reset and an *Advanced (JSON)* box. A live preview renders the skin's real slots in phone, poll and display mock-ups inside its own `ProviderScope`, so the room's live theme is untouched until **Save to room**. The contrast panel lists failing pairs first with a nearest-passing suggestion, and Save stays disabled while any token is invalid or any pair fails. A draft with no edits follows the room's theme as it changes.
  - **Events** tab: events grouped as active, upcoming, finished and disabled, with priority and notes on which overlapping event wins. Preview shows the event *as if active* or stacked on the events active now. The form edits name and id, enabled, priority, a one-off (wall-clock times in the room's zone, end not included) or yearly window (last day included), FX, seasonal track tags and share, and a token patch. It blocks Save when the event fails contrast alone or with any overlapping event, and sends the whole record. The list refetches on `RoomEventsChanged` and on reconnect.
- `?skin=minimal` forces a skin on any page. It is a dev override: when it names a different skin from the room's, the room's theme is ignored.
- `?fx=off|lite|full` forces an fx level on any page. Otherwise the level is auto-detected from frame timings with the thresholds in [the FX spike](spikes/fx-spike.md#fx-auto-detect-provisional-thresholds), and reduced motion forces `off`. `/skins` can also switch the fx level and the demo album art (which tints the background).

**Built-in event packs:**
- `internal/theme/packs/*.json` holds yearly events with one patch per skin.
- Each room gets each pack once, enabled, when it loads; a `room_packs` marker records it. That means deleting a pack event, or editing it, sticks. If the room already has an event with the pack's id, that event is kept.
- While a pack event is still unedited, it moves to the matching skin's variant whenever the room's skin changes.
- **Christmas** (Dec 1 – Jan 1, priority 10, the `christmas` season tag at a 40% share) is the "Midnight Frost" look ([mockup](design/christmas/mock-b.png)): navy, an icy glow, a holly-red accent, gold balloons, frosted gel (`gel.frost`) and snow. On minimal it changes only the accent, to green.
- `test/skin/contrast_test.dart` checks every pack variant against the skin's contrast pairs.

**Events and the library:** an event can reference **seasonal tracks**, which extends the legacy month/day seasonal window. During the event, the filler shuffle bag includes (and optionally favours) them. When the event ends they drop out again.

## 5. Neo-gel: design direction for the default skin

**Agreed direction: "Midnight Gel"** (user, 2026-12-17), chosen from three rendered directions. The reference still is [`design/neo-gel/midnight.png`](design/neo-gel/midnight.png), and [`compare.png`](design/neo-gel/compare.png) shows the rejected alternatives. The mockup source is in [`design/neo-gel/mockup/`](design/neo-gel/mockup/) (`mockup.html?d=midnight`); its CSS values are the starting token values.

It is the 2008 feel in a 2026 form: dark, lit by the album, with gel kept for the moments that matter.

- **Palette:** a near-black violet background (`#0D0A1A`). Surfaces are glass (white at 6–14 % with a 1 px light rim and backdrop blur). The accent runs pink → orange (`#FF4D7A` → `#FFB04A`), keep is `#3DDC84` and skip/danger is `#FF4D6A`. Balloons are warm yellow (`#FFE066`).
- **Type:** Figtree (OFL, bundled). The wordmark is "kook" regular + a pink bar + "BOX" extra-bold. Titles are bold, sub-lines are at 55–65 % white, and section labels are spaced capitals.
- **Surfaces:** the fragment-shader background has three large soft blobs on slow orbits over the base colour, plus grain and a dark scanline. The blobs take the **current album art's dominant colours** (falling back to the theme's `bg.blob*` tokens), so each track gives the room its own glow.
- **Gel:** shader highlight frames (specular band, inner glow, rim), used only on the playing tile (glass gel with an accent glow), the primary/skip button and the request button (candy gel). The active tab is a glass pill with a highlight.
- **Play queue** (`features/room/play_queue.dart`): the last two played tracks (dimmed, saying whether they played out, were skipped and by whom, or were voted off), the playing tile with a progress bar showing elapsed and remaining time, and "Up next" with each track's due time (`~HH:MM`), lock and poll markers. The legacy order is kept (played above playing), so tiles never cross on a track change. On a live track change the now-playing frame stays still while the list moves through it at a constant speed. The art, title and artist morph between the playing and row layouts, and the progress and stars fade out and back in (`ChoreographedQueue.layerBuilder`, `motion/content_morph.dart`). It takes 500 ms on Neo Gel and 280 ms on Minimal, and is a plain crossfade with reduced motion. Once the playing tile scrolls out of view, a compact copy pins to the top. Tiles have hover tooltips ("Due to play at…", "Skipped after 2m by Sam", the poll forecast, the lock notice). Right-click (the browser menu is suppressed over a tile), long-press, the hover "⋯", or Enter, Space, the Menu key or Shift+F10 on a focused tile opens a menu built from permissions and the live quota windows: Information, Find in Library, Skip, a skip vote (to start one you need `vote`; anyone can join one that is running), and Remove dedication (for the requester or `moderate_dedications`). A vote is rechecked against the current poll before it is sent. How a played track left comes from the server's `TrackChanged.previous`, so a client that joins mid-room never guesses it; its elapsed time is shown only when the server measured it. Under the progress bar of the playing tile, three stars show your rating; tap a star or drag across them to rate (dragging off the left clears), or use the arrow and digit keys. The stars take the pointer, so a drag on them never swipes a vote. The requests chart comes with its own feature.
- **Library** (`features/room/library/`, the Music tab): with no query it is an Artist › Album › Track tree, fetched with `Browse` 100 rows at a time as windows scroll into view ("Fetching…" rows, at most two in flight). Artists come first by sort name, with each artist's loose tracks under "Other tracks" and the unknown artist last. Typing with the tree focused seeks to the first artist starting with what was typed (the server answers from the name index, so a 50k library never loads whole). With a query it shows the merged search, grouped by source with the library first. The filter button after the search field opens a sheet (`filter_sheet.dart`): All, Recently added (the last week), Rated, and exactly 1★, 2★ or 3★; whose stars the rating filters use, when other members have turned on *Show my ratings to others* in their profile; and a library tag, when there are any. Picks apply at once. Nothing sits under the search until a filter or tag is on; then each shows as a chip that removes it. Library rows show the stars of whoever's ratings are in use. Rows mark tracks that are playing or requested, tracks added in the last week ("New"), and banned tracks in red with their expiry. **Request** sends at once; the row menu adds a request with a dedication, optionally for someone (a member picker, connected people first, without displays or banned members), keeping it out of background play, and Lock, given `request_locked`; Request whole album for a single-source album, Rate (0–3★) for library tracks, albums and artists (an album or artist rates every track in it), and Ban (an hour, a day, a week or permanently) or Lift ban for library tracks, given `ban_track`. Results come back as toasts. The query, filter and open artist live in the room URL (`?tab=music&q=…&f=recent|rated|1|2|3&by=<user>&t=<tag>&artist=…`), so the browser's back and forward, and the panel's own arrows, step through them. The skin draws rows through `Skin.libraryRow` at a fixed `libraryRowExtent`.
- **Avatars:** rounded with a white frame and drop shadow. A user's avatar is an icon and colour (`icon:colour`) or a picture (`pic:<hash>[:<icon>:<colour>]`). `AvatarBadge` draws the picture from `/avatar/<hash>` over the icon or initial, which shows while it loads or if it fails. In the profile sheet, Picture | Icon tabs offer Take a photo / Choose a photo and, on a PC, drag-and-drop or paste, then a round framing view (drag, pinch, wheel or a 1–4× slider). The server re-encodes uploads to a 256 px square, stores them in the database (so backups include them) and lets moderators who outrank a member remove their picture. **Speech-balloon dedications** stay yellow by default and are theme-tintable. The playing tile and the hero draw the balloon with the recipient's avatar at its end ("Dedicated to …"); upcoming tiles keep their height and show a balloon mark with "for …" and the text in a tooltip.
- **Poll pie:** the signature element, following the legacy rules. When a poll starts, the pie grows into the requester avatar's place (OutBack, `MotionProfile.poll`) while the avatar slides out. Keep wedges (`color.keep` on neo-gel) come first from 12 o'clock, then skip wedges (`color.danger`), one per vote; each **springs in** (`voteSpring`). Each vote is a segment of an outer ring, separated by small gaps and glowing softly in its own colour (no glow at fx off). A flat **silver countdown** in a dim central well shrinks clockwise from 12 o'clock.
  - Kept or tied: the pie shrinks away, and a "kept" badge marks the entry, because it can't be polled again.
  - Cancelled: the pie shrinks away and no badge is left.
  - Voted off: the pie **bursts** (`Skin.pollBurst`, gated by `FxLevel`; the Flame layer can replace it), then the tile collapses, or retires to history if it was playing.
  - Only live changes animate. `QueueChoreographer` numbers each poll start, end and cancel per entry (`cueFor`), and `PollSlot` plays a cue once. Snapshots and replays jump straight to their end state.
  - The room page feeds `PlayQueue` every reduced state, so a `PollEnded` and its removal arriving in the same frame still read as a win.
- **Voting:** a running poll adds a status line (seconds left and the forecast) and Keep/Skip buttons under its tile. Polled tiles use `Skin.pollControlsExtent` through `ChoreographedQueue.extentOf`.
  - Swipe left to vote skip (or start a poll), right to vote keep. A drag past 35 % of the width commits; a shorter one springs back. `VoteDragRecognizer` gives way to scrolling once a drag leans vertical.
  - The menu, the buttons and the swipe all check `voteOptions`, which follows the server's rules: starting a poll needs `vote` and quota, joining is free, and votes close at `endsAt`. A vote shows as yours as soon as it is sent, until the tally includes you or the command fails.
- **Charts** (`features/room/charts/`, the Charts tab): the legacy row, modernised. The user picked it from [these mockups](design/charts/charts-variations.png).
  - Each row is glass, with a gradient rank plate and a white italic Figtree numeral outlined in slate. User charts show a framed avatar and track charts a music glyph. The caption uses the accent gradient. The skin draws rows through `Skin.chartRow` at `chartRowExtent`.
  - A dropdown in the header picks a top-level chart. With no chart in the URL, the first one opens.
  - Tapping a row drills into its chart: a user opens their requests, a track opens who requested it.
  - Track rows have a menu (long-press, right-click, the Menu key or Shift+F10) with Find in Library and Request.
  - Where you are lives in the room URL (`?tab=charts&chart=…&of=…`, plus `src=` for a track known only by its source ref), so the header's back and forward arrows, and the browser's, step through it.
  - "Requests chart" in the play-queue menu and the member sheet open the same charts. For a queue entry the server resolves the track from its ref (`GetChart.parent_track`).
  - Opening a chart slides its rows in, staggered (`MotionProfile.stagger`, `enter`): even rows from the left and odd rows from the right, as in legacy. The rows it replaces leave the opposite way. Rows below the fold appear at once.
  - Refreshing (the header button, coming back to the tab, or a reconnect) updates the rows in place. Reduced motion fades rows instead of sliding them.
  - **Narky Chart:** once its rows land, the top three numerals cry `Tears` one after another. With effects off, they carry a still tear instead.
- **Toolbar** built from permissions; an **accordion tab bar** (icon only when inactive; the active tab expands with a label, 150 ms).
- **Toasts** (`ui/toast_queue.dart`, `ui/toast_host.dart`): one at a time above the bottom bar, as a glass pill with the actor's avatar, a bold-name title and a sub-line (detail, "1 of 3"). They stay 2 s, or 6 s for errors and toasts with actions. Hovering pauses them and a tap or swipe dismisses. Vote toasts go ahead of the rest, and a toast with the same tag replaces the older one. `showToast` / `toastVia` feed the same queue. `features/room/notice_feed.dart` turns live room events into toasts through `domain/notices.dart`: requests (with the dedication and who it is for; the recipient instead gets "X dedicated … to you"), removed dedications, skips, polls (a running poll offers Keep / Skip unless you've voted, it's locked or you're banned; the result follows), failed tracks, bans, people connecting and disconnecting (`PresenceChanged`; your own and profile updates stay silent, and for a minute after the server's epoch changes, people who were present before come back without a toast), and new music in the library (`MusicAdded`: "New music: 12 tracks from **Album**"). Your own requests and replayed events stay silent. Names and avatars come from `GET /api/rooms/{room}/members`, then present users (`Snapshot.present`, `PresenceChanged`), then names seen on queue entries, then the name the event itself carries (`byName`, `startedByName`), so actors who have left are still named; the "Paused by" tile falls back to `TransportChanged.byName` the same way.
- **Status overlay:** a translucent circular glyph (play, pause, volume, buffering) plus the actor's avatar, fading after 1.5 s.
- **Status strip** (`features/room/status_strip.dart`, the `quotaStrip` slot), under the header, shows one line, in this priority:
  1. The connection: "Connection lost · retrying in 0:07" with **Retry now**, signed out, or a new version with **Reload**.
  2. Your own ban.
  3. Your request quota from `PolicyWindow`, counted down on server time: "2 of 5 requests left · another in 12:34", "You can request in 4:05" (or "at Mon 8:00 AM" beyond an hour), "Unlimited requests until 5:30 PM" (within 12 hours), "Requests are closed".

  A reset is only promised when it comes before the next rule change. Once a deadline passes, the strip shows "Checking…" until the server sends the next window. `/display` shows only the connection line.
- **Sound cues** (optional, off by default on phones): subtle UI clicks and a poll-won sting, played *only on* `/display`.

**Flair budget:** effects target 60 fps on a mid-range phone (Chromium wasm) and a `/display` screen (the dev Mac for now; a Pi-class device later). Every effect has a static fallback, and a `fx: off | lite | full` setting (auto-detected from frame times).

## 6. Shaders and Flame: what goes where

- **Fragment shaders** (`CustomPainter` + `FragmentShader`): backgrounds, gel, glow and bloom, the poll pie's countdown sweep, album-art colour washes, transition wipes between themes.
- **Flame** (`GameWidget` embedded as a layer, **not** the whole app): particle-heavy or simulation-heavy FX. Flutter widgets stay in charge of layout, text, input and accessibility. The code is in `lib/fx/`.
  - **Layers.** `FxHost`, mounted by `SkinScope`, owns two transparent games. Both sit inside `IgnorePointer`, `ExcludeFocus` and `ExcludeSemantics`, with `autofocus: false`.
    - The **under** game draws event weather between the background and the UI: snow, petals and fireworks.
      - These are the `FxSlot`s `snow`, `petals` and `fireworks`. Each is one packed-array component.
      - When effects are off, the skin's still fallback is drawn instead.
    - The **over** game plays one-shot cues above the UI. It is created on the first cue and unmounted 2 s after its last effect ends, so an idle room runs no Flame loop.
    - Both games read the motion clock's time scale, so `/motion`'s slow motion slows them too.
  - **Cues** (`fx_cue.dart`), all in global coordinates with an on-screen `scale`:
    - `WinBurst`: a voted-off poll. It replaces `Skin.pollBurst` when Flame FX are on.
    - `Confetti`: a kept poll.
    - `Comet`: a new live request. It flies from the request button (`FxAnchor('request')`) to the new tile's avatar (`QueueTileData.avatarAnchor`) and re-reads the target every frame, so it follows the tile as it opens. If the tile goes away, it fades.
    - `Hearts`: played where a comet carrying a dedication lands.
    - `Tears`: the Narky Chart gag. Call it with the numeral's rect; the Charts view does this.
  - **Who emits what.**
    - `PollSlot` reports each witnessed win or keep once, as it already did for wins.
    - The `QueueFx` mixin (`features/room/queue_fx.dart`, used by `PlayQueue` and `DisplayQueue`) launches comets. Only these get one:
      - live `InsertOp`s, or live `UpdateOp`s where a queued filler gained a requester (in a small library most requests claim a filler rather than insert);
      - for entries with a requester;
      - that were never shown with a requester before;
      - at most 3 per push, staggered.
    - Nothing plays on a catch-up push, or while the queue's tab is hidden (`PlayQueue.active`). `FxScope.busOf(context)` returns null when Flame FX are off or the skin doesn't use them (`Skin.flameFx`), and callers then use the widget fallbacks.
  - **Budget.** `FxCounts` sets per-effect counts for lite and full. One `FxBudget` caps live particles across both layers (400 at lite, 1200 at full).
    - Weather gets a reserved share, which includes room for two overlapping firework bursts per rocket. One-shots get what is left.
    - One-shots already in flight when weather starts can push the total past the cap for a couple of seconds. That is the price of never starving the weather.
  - **Demo.** `/fx` (debug, or `KOOKBOX_DEMOS=true`) fires every cue: tap to fire, plus weather, level, stress and slow-mo switches, and a frame HUD that logs `fx-perf …` every 5 s using the auto-detect criteria.
    - `?autoplay=1` cycles through the cues.
    - `?stress=1` starts the stress loop.
    - `?weather=snow|petals|fireworks` sets the weather.
  - **Measured** (Mac Chrome at 120 Hz, `/fx?fx=full&stress=1&weather=snow`, 1200 live particles): 120 fps, 0 % missed refreshes, raster p95 1.4–1.7 ms.
- **Spike** ([roadmap](roadmap.md)): a Flame layer over and under Flutter widgets on skwasm (Chromium) and CanvasKit (WebKit), plus one fragment shader background. Measure frame time on a mid-range Android phone, an iPhone and the Mac `/display` (a Pi later), and confirm that pointer events pass through the FX layers.

## 7. `/display`: kiosk, speaker and join QR

- This is the same Flutter app, on route `/display`. It runs full-screen on the box next to the speakers (a TV, a Pi touchscreen, an old tablet), signed in with a **display device** session.
- It shows now-playing at large scale, the upcoming queue, poll pies, toasts, event FX and the **rotating join QR** ([ADR-0006](adr/0006-auth-device-links-and-qr.md)).
- **Opening a display.** A browser that isn't signed in pairs with a code that a signed-in member approves. A signed-in member instead picks *Open display* in the room menu, which opens `/display?room=<id>` in a new tab with their own sign-in. The page stays read-only. Members who may invite (and grant at least listener) also get the room's join QR.
- It doubles as the **browser speaker**: it plays `/rooms/{id}/stream.mp3`, and starts by itself unless someone pressed "Stop speaker" on that device.
  - Chrome's autoplay policy usually refuses that start. The display then asks for a tap, and any click, touch or key press on the page starts it. Safari always needs the tap.
  - A kiosk avoids the tap with Chrome's autoplay flag: see the [display kiosk guide](guides/display-kiosk.md). On a Pi: `chromium --kiosk --autoplay-policy=no-user-gesture-required http://localhost:8080/display`.
  - Chrome's media engagement index can also allow autoplay on a profile that has played media on the site before, so test the kiosk setup with a clean profile.
  - It recovers on its own from stalls, dropped connections, drift of more than 4 s behind live and encoder restarts.
  - The room page has the same speaker behind the header's headphones button. It is off on every page load, keeps playing across the tabs, and stops on a pause from the lock screen or when *Open display* is picked. The page keeps showing the server's now-playing, a few seconds ahead of the sound.
  - Without ffmpeg on the server there is no stream (`Snapshot.no_audio_stream`), so the headphones button and the display's speaker controls are hidden.
  - A track played on a device whose sound isn't captured into the stream has no stream position. While someone listens on the room page, the status strip then says it is playing on the room's speakers only.
  - While it plays, the dock slider (marked with headphones) sets only this device's level, whatever the room volume, for anyone who has a dock bar. The level is remembered on the device. iPhones and iPads ignore a page's volume, so there the slider hides and the hardware buttons do it.
- It works out which position of the room stream it is playing out (see the stream anchor in [architecture.md](architecture.md)). Now playing and the progress bar follow what people hear, not what the server has just started. Add `?syncdebug=1` to log `display-now-playing <entryId> <performance.now()>` to the console on each change.
  - The queue follows the same position. While the speaker is still playing out the previous track, the server's new now-playing is shown first in Up next (`heardView`).
- **Layout** (`DisplayStage`, the "gel tile" design). The stage is drawn on a fixed 1920×1080 canvas, or 1080×1920 when the screen is taller than it is wide, and scaled to fit, so every TV size looks the same.
  - On the left are the header (wordmark, room, status strip, speaker state), then the hero, then Up next.
  - The hero and queue are the phone's skin tiles (`Skin.displayHero`, `Skin.queueTile`), drawn at 1/1.9 size and scaled up. The phone's queue choreography, poll pies and win bursts therefore run unchanged, including the track-change morph under a still now-playing frame (the hero draws `HeroData.part` layers like the phone's playing tile).
  - The right rail holds the featured poll (the playing track's first, then the first queued one) and the join QR.
  - The display claims the toast lane (`toastLaneClaimProvider`) and draws toasts itself at TV scale over the header. Its notice feed runs as a spectator: it announces votes but offers no buttons.
  - The display reads its own room's member list (`GET /api/rooms/{room}/members`) to name requesters. For a display principal the server returns names and avatars only, without roles, permissions or devices, and refuses other rooms.
- **Burn-in**:
  - The whole stage drifts up to 10 px along a slow figure of eight, a step every 10 s. With reduced motion or effects off it moves once a minute, in whole pixels.
  - The poll card and the QR swap places every 10 minutes.
- **Touch and keys**:
  - The pointer hides after 3 s.
  - A tap, Space or Enter shows a control bar for 8 s, with Stop/Start speaker, Sounds on/off (theme sound cues; stored per device as `kookbox.cues`, and `?cues=off` mutes them for that page load), Full screen, and Show join QR (a full-screen QR for a minute; tap or Escape closes it).
- **Frame budget**: add `?perf=1` to log `display-perf frames=… build p50/p95 raster p50/p95 total p95 max over=…` once a minute. The target is a total p95 under 16.7 ms at 1080p, held all evening.

## 8. How the web build is served

- `flutter build web --wasm --web-content-hash` → `client/build/web` → copied to `internal/web/dist` → `go:embed` in the binary. There is one artefact, and the client and server versions can never drift.
- The server serves the shell with COOP/COEP headers, `no-cache` on `index.html` and `flutter_bootstrap.js`, and `immutable` caching on hashed assets. Brotli and gzip are precompressed at build time.
- The protocol version is checked on WebSocket connect. A stale tab is told to reload.
- Dev mode: the server proxies non-API paths to `flutter run -d web-server --wasm` for hot reload.

## Sources

Retrieved 2026-12-16.

**Flutter**
- Flutter "What's new" (3.50 on 2026-11-11, `--web-content-hash`): <https://docs.flutter.dev/release/whats-new>
- Flutter Wasm support (browser matrix, COOP/COEP, `wasmAllowList`, `forceSingleThreadedSkwasm`): <https://docs.flutter.dev/platform-integration/web/wasm>
- Flutter fragment shaders: <https://docs.flutter.dev/ui/design/graphics/fragment-shaders>
- `FragmentProgram` API: <https://api.flutter.dev/flutter/dart-ui/FragmentProgram-class.html>
- web.dev, COOP/COEP: <https://web.dev/articles/coop-coep>

**Flame**
- Flame on pub.dev (1.38.2, WASM-ready, Web): <https://pub.dev/packages/flame>, <https://pub.dev/packages/flame/score>
- Flame platform notes: <https://docs.flame-engine.org/latest/flame/platforms.html>

**Riverpod and browser**
- Riverpod 3 (what's new): <https://riverpod.dev/docs/whats_new>
- flutter_riverpod changelog: <https://pub.dev/packages/flutter_riverpod/versions/3.4.1/changelog>
- Chrome autoplay policy: <https://developer.chrome.com/blog/autoplay>

### Users view

`features/room/users_view.dart` is the third room tab.
- **Groups:** Connected and Offline. The roster is the room's members plus everyone present (`domain/roster.dart`), sorted by name; displays are left out.
- **Rows:** drawn by the skin's `memberRow` slot. In neo-gel, a glowing green presence ring marks online users, and a grey desaturated ring marks offline ones. Each row shows a role chip, the description in italics, and a red badge with "Banned until …" for banned users.
- **Member sheet:** tapping a row (or long-press / right-click) opens `features/room/member_sheet.dart`. The sheet shows what the server's per-row `manage` block allows:
  - Ban… (minutes, the rest of the room's day, or indefinitely)
  - Lift ban
  - Role & permissions… (a role picker capped at what the caller may grant, plus allow / role / deny overrides)
  - on your own row, Edit profile (name, avatar, description and whether your ratings are public, via `PUT /api/me/profile`)
- **My devices:** a section at the bottom of the view opens the devices sheet.
- **Live refresh:** `MemberChanged` and every join refetch the members, and a change to yourself also refreshes `/api/me`.
- **Banned users:** they get 403 from `/members`, so they see only who is present.
- **Requests chart:** the per-user requests chart joins the sheet once the charts engine exists.
