# ADR-0010: Flutter web (wasm) client with Riverpod, a custom motion system, shaders and Flame FX

- Status: Accepted (approved with the plan, 2026-12-16; visual direction chosen by the user)
- Date: 2026-12-16

## Context
The legacy client's owner-drawn, eased-animation UI was the product's best feature. The user wants "super visual flair and polish" (shaders, particles), and has had good results with Flame in *wordgame*. Flutter 3.50 (Nov 2026) uses wasm/skwasm by default on Chromium 137+. Safari 26.2+ and Firefox 147+ need an allow-list opt-in and otherwise use CanvasKit.

## Decision
- **Flutter 3.50+, web target first**, built with `--wasm`. Trial the Safari/Firefox allow-list behind a flag. The server sends COOP/COEP for multi-threaded skwasm.
- **State:** Riverpod 3. The room is a pure reducer over `Snapshot + events`, and a choreographer diffs states into animation operations.
- **Motion:** our own `Retarget<T>` primitive (retargets from the current value and velocity, with chained completions), a legacy easing set plus springs, and recipe-based choreography. See docs/client.md §3.
- **FX:** fragment shaders (GLSL, compiled at build time, parameterised by themes) for surfaces and gel. **Flame** `GameWidget` layers for particles and event weather; Flame is not used for the UI.
- **Routing:** go_router with `/`, `/room/:id`, `/display`, `/join/:token`, `/admin`.
- **Delivery:** embedded in the Go binary (ADR-0007), with `--web-content-hash` assets.

## Consequences
- Visual-regression goldens run on both renderers. Each effect has a static fallback and an `fx: off|lite|full` setting.
- A spike validates Flame + shader performance on Android and iPhone browsers and the `/display` host before the design system is built out.
- Native mobile and desktop builds stay possible later at low cost.

## Sources
- Flutter Wasm support: https://docs.flutter.dev/platform-integration/web/wasm
- Flutter "What's new": https://docs.flutter.dev/release/whats-new
- Flutter fragment shaders: https://docs.flutter.dev/ui/design/graphics/fragment-shaders
- Flame: https://pub.dev/packages/flame
- Riverpod 3: https://riverpod.dev/docs/whats_new
