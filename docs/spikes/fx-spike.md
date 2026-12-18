# Spike S2: Flame + fragment-shader layers on skwasm and CanvasKit

- Date: 2026-12-16
- Toolchain: Flutter 3.50.3 (Dart 3.14.3), Flame 1.38.2, `flutter build web --wasm --web-content-hash --no-web-resources-cdn`
- Harness: [`spikes/fx/`](../../spikes/fx/) (throwaway). Raw results: [`spikes/fx/results/`](../../spikes/fx/results/)
- Context: [client.md](../client.md) §1, §5, §6; [ADR-0010](../adr/0010-flutter-web-client.md)

## Verdict

**Go: use Flame for the FX layers**, as ADR-0010 already says. iPhone performance is still unmeasured; see [Open risks](#open-risks).

- Flame `GameWidget` layers composite correctly **under and over** ordinary Flutter widgets with a transparent background. This holds on both skwasm and CanvasKit, and the output looks the same on both.
- Taps and drag-scrolls **pass through** both FX layers.
- A mid-range-or-older Android phone (Android 10, Chrome 159, single-threaded skwasm) holds **60 fps at every fx level, including a 2000-particle stress level**. Raster time at `full` is under half the frame budget.
- Chrome on the Mac `/display` holds **120 fps at every level** on multi-threaded skwasm and on CanvasKit.

There is one important platform finding for the server and deployment (below): **single-threaded skwasm is capped at 60 fps on high-refresh displays.**

## What was built

The scene, as one `Stack` from bottom to top:

1. A **background shader** (`bg.frag`): domain-warped fbm noise gradient plus a subtle scanline and grain.
2. A **Flame layer under** the UI: ambient snow. It is a single component with packed arrays, drawn with three `drawRawPoints` calls.
3. **Flutter UI**: a scrollable queue (40 tiles with avatars, text and speech balloons). The now-playing tile and two buttons use the **gel shader** (`gel.frag`: rounded-rect SDF, specular band, moving sweep, inner glow).
4. A **Flame layer over** the UI: confetti bursts made with idiomatic Flame `ParticleSystemComponent` + `AcceleratedParticle` + `CircleParticle`.
5. A HUD showing the detected build, isolation, threading and live frame stats.

Both Flame layers sit inside `IgnorePointer`, with `autofocus: false` and a transparent `backgroundColor()`. Bursts are fired by a top-level translucent `Listener`, on tap-up with no drag only. At `off`, the GameWidgets are removed from the tree.

| Level | Background | Gel | Snow (under) | Burst size (over) |
|---|---|---|---|---|
| `off` | static gradient | flat colour | – | – |
| `shader` | shader, 5 octaves + grain | shader | – | – |
| `lite` | shader, 2 octaves, no grain | shader | 150 | 50 |
| `full` | shader, 5 octaves + grain | shader | 600 | 200 |
| `stress` | shader, 5 octaves + grain | shader | 2000 | 200 |

**Protocol**
- Measure the display's cadence on a trivial scene.
- For each level: 2 s warm-up, then 10 s measured.
- The queue auto-scrolls the whole time, and a seeded burst fires every 600 ms.
- The level sequence runs 3 times in alternating order (forward, reverse, forward), with a 5 s cooldown between runs.
- Windows where the tab was hidden are rejected (there were none).

**Primary metric:** `FrameTiming` (raster-finish intervals, build and raster durations, frame-number gaps). Ticker deltas are recorded as a secondary check. On the Mac, a DevTools timeline trace cross-checks the numbers.

## Results

Each cell is the median of the 3 repeats. "miss%" is the worst repeat's share of display refreshes with no new Flutter frame.

### Android phone: Chrome 159, Android 10, dart2wasm/skwasm **single-threaded** (LAN HTTP, so not cross-origin isolated); 60 Hz display, DPR 2.625

| Level | fps | miss% | raster p95 (ms) | build p95 (ms) |
|---|---|---|---|---|
| off | 60.0 | 0.00 | 2.1 | 1.3 |
| shader | 60.0 | 0.00 | 2.1 | 1.6 |
| lite | 60.0 | 0.00 | 3.5 | 2.3 |
| full | 60.0 | 0.33 | 7.6 | 3.0 |
| stress | 60.0 | 0.33 | 9.2 | 2.6 |

### Mac /display: Chrome 159, 1440×813 @2x, 120 Hz (ProMotion)

| Level | skwasm multi-threaded: fps / miss% / raster p95 | skwasm single-threaded: fps / miss% / raster p95 | CanvasKit: fps / miss% / raster p95 |
|---|---|---|---|
| off | 120 / 0 / 2.0 | **60 / 42–50 / 1.7** | 120 / 0 / 1.6 |
| shader | 120 / 0 / 1.5 | **60 / 50 / 1.5** | 120 / 0 / 1.6 |
| lite | 120 / 0.17 / 1.0 | **60 / 50 / 1.6** | 120 / 0 / 1.7 |
| full | 120 / 0 / 1.9 | **60 / 50 / 2.5** | 120 / 0 / 1.3 |
| stress | 120 / 0 / 2.3 | **60 / 50 / 3.3** | 120 / 0 / 1.8 |

On the Mac, frame-number gaps were 0 in every window. The **DevTools trace** agrees with the Dart metrics:
- Chrome's compositor produced 1200 BeginFrame/DrawFrame events in 10 s with 0 DroppedFrame, for both threading modes.
- In single-threaded mode, Flutter delivered a new frame on only every second vsync.

### Renderer parity and input

Screenshots below are frozen-time captures at `full`.

| skwasm (wasm) | CanvasKit (JS) | After drag-scroll (no burst) | After taps (counters went up; burst on empty space) |
|---|---|---|---|
| ![](fx-spike/mac-wasm-full.png) | ![](fx-spike/mac-ck-full.png) | ![](fx-spike/mac-wasm-input-1-after-drag.png) | ![](fx-spike/mac-wasm-input-2-burst.png) |

- The two shaders render identically on skwasm and CanvasKit. They compiled at build time with no runtime errors on either.
- Input was checked under the over-layer:
  - On the Mac it was driven through CDP: Vote ×2 and Request ×1 registered, and a drag scrolled the queue without firing a burst.
  - On Android the user checked it by hand and reported it fine.
- Under `COEP: require-corp`, nothing was blocked: no console errors, and fonts and the bundled CanvasKit both loaded.

## Findings

1. **Single-threaded skwasm is capped at 60 fps on >60 Hz displays**, whatever the load. Multi-threaded skwasm needs `crossOriginIsolated`, which needs a **secure context** (HTTPS or `localhost`) **and** COOP/COEP. A phone that opens the server over plain LAN HTTP always gets single-threaded skwasm.
   - At 60 Hz this costs nothing: the Android phone held 60 fps with large headroom.
   - On 90/120 Hz phones, ProMotion iPhones (if the wasm opt-in is used) and the Mac, the UI runs at half the display's rate.
   - Consequence for [ADR-0007](../adr/0007-deployment-home-server.md): HTTPS (Tailscale Serve or Caddy, both already documented there) becomes the recommended way for *listeners* to connect, not just for passkeys.
   - A kiosk on the same box as the server can use `http://localhost`, which is a secure context.
   - Plain HTTP on the LAN still works, with this cap.
2. **CanvasKit is a good fallback.** On Chrome at 120 Hz it matched multi-threaded skwasm, so the cost of Safari's default (CanvasKit) is probably start-up and download size, not frame rate. This is unverified on an iPhone.
3. **Flame's cost is small and scales with particle count.**
   - On Android, raster p95 goes from 2.1 ms (`shader`) to 3.5 (`lite`), 7.6 (`full`) and 9.2 (`stress`).
   - The background and gel shaders cost almost nothing on top of `off`.
   - The particle count drives the cost, not the presence of Flame: two idle GameWidgets aren't measurable.
4. **Use packed-array components for ambient fields**, as the snow field does: one component, `Float32List`s, `drawRawPoints`. Keep idiomatic `ParticleSystemComponent` for short-lived bursts of up to about 200 particles. A component-per-flake design was not tested and isn't needed.
5. **Each GameWidget runs its own game loop.** Both are driven by the same vsync, so they stay in step frame by frame. However, the shared music-synced clock in client.md §3 has to be passed into the games (for example a `beatTime` value the FX game reads) rather than taken from Flame's `dt`.
6. **Gotchas to carry into the real client:**
   - `GameWidget` defaults to `autofocus: true`; set it to `false` so it doesn't steal keyboard focus.
   - Flutter web doesn't drag-scroll with a mouse by default; `/display` with a mouse needs `dragDevices` to include the mouse.
   - Build with `--no-web-resources-cdn` (or make sure the CDN sends CORP) when COEP is `require-corp`.
   - `ScrollPosition.maxScrollExtent` throws before the first layout; check `hasContentDimensions`.
7. **A naive frame-time budget gives false alarms.** A "p95 raster-finish interval ≤ 18 ms" rule failed `full` on Android even though no frames were dropped. On web, the raster-finish timestamps jitter by 1–4 ms around vsync, so the interval p95 measures that jitter rather than smoothness. Use **missed refreshes** and **raster-time headroom** instead (below).

## fx auto-detect: provisional thresholds

These are based on one phone and one Mac. Revisit them once the iPhone has been measured and real devices report telemetry.

Definitions:
- **Achievable cadence C**: the median frame interval at `off`, measured at start-up. This is *not* the display refresh: it already includes the single-threaded skwasm 60 fps cap, so a capped device isn't wrongly pushed down to `off`.
- A level **holds** if, over a 3 s probe:
  - at most 2% of refreshes are missed relative to C, and at most 3 stalls (intervals of more than 2 refreshes) per window; and
  - raster p95 ≤ 0.5 × C (keeps half the frame free for real-app work: Riverpod, text and layout, network).

Start-up rule:
1. Probe `full`. If it holds → `full`.
2. Otherwise probe `lite`. If it holds → `lite`.
3. Otherwise → `off`.

Frames from the first 2 s after launch are ignored, so the start-up hitch isn't judged.

While running, downgrade after 2 consecutive bad 5 s windows, and upgrade only after 3 good windows and at most once a minute. A frozen background gives too few frames to judge at `off`, so `off` instead retries `lite` after 1 min, doubling the wait each time it falls back (cap 16 min; reset on reaching `full`). A user override and reduced-motion always win. Neo-gel keeps its background shader at `off`, frozen, so grain and scanlines stay.

Applied to the measured devices:

| Device | Result |
|---|---|
| Android (C = 16.7 ms) | `full` holds (raster 7.6 ≤ 8.35) → **full**. `stress` would not (9.2 > 8.35), so it is right that stress isn't a level. |
| Mac, skwasm multi-threaded or CanvasKit (C = 8.3 ms) | `full` holds (raster ≤ 2.3 ≤ 4.15) → **full** |
| Mac, skwasm single-threaded (C = 16.6 ms) | `full` holds → **full**, at 60 fps |

## Open risks

- **The iPhone was not measured.** The user deferred it. Neither Safari's default CanvasKit nor the `wasmAllowList: {webkit: true}` opt-in has been measured on a phone, and multi-threaded skwasm on iOS is untested. Mac Chrome's CanvasKit result is encouraging but says nothing about an iPhone's GPU.
  - Follow-up card: the board card "Spike follow-up: iPhone Safari FX benchmark".
  - Do this **before** committing neo-gel's flair budget for iPhone users. Re-running needs nothing new: start `spikes/fx/serve` and open the URLs in that card.
- **Multi-threaded skwasm on a phone is untested.** It needs HTTPS or Android USB port forwarding. It is only relevant for >60 Hz phones.
- Only a 10-second window per level was measured, so thermal throttling over a long party session was not covered. The `/display` kiosk in particular should get a soak test once a Pi-class device exists.

## Re-running

```sh
export PATH="$HOME/development/flutter/bin:$PATH"
cd spikes/fx/app && flutter build web --wasm --web-content-hash --no-web-resources-cdn
cd ../serve && go run . -dir ../app/build/web -results ../results   # :8642, COOP/COEP require-corp
# phone:  http://<mac-lan-ip>:8642/?label=<name>&autorun=1  (&wasmWebkit=1 for Safari wasm, &renderer=canvaskit, &st=1)
# mac:    node ../drive/cdp.mjs bench "http://localhost:8642/?label=<name>&autorun=1" ../results 1440 900
python3 ../drive/summarize.py ../results
```
