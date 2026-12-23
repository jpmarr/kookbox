# ADR-0016: Capture audio on macOS through CoreAudio, called with purego

- Status: Accepted (user, 2026-12-23)
- Date: 2026-12-23

## Context
A room's capture input was read with ffmpeg on every platform. On macOS, ffmpeg's avfoundation input keeps one pending audio block and overwrites it when it isn't collected in time. Measured on BlackHole at 48 kHz, it delivered about 43,000-43,700 samples a second, so the room stream stuttered. Buffering can't restore audio that was never delivered.

The kookbox binaries are built without cgo and cross-compiled ([ADR-0007](0007-deployment-home-server.md)).

## Decision
On macOS, an `avfoundation` capture input is read with an AudioQueue, called from Go through `github.com/ebitengine/purego`. Linux and Windows keep using ffmpeg.

Alternatives: sox, which every Mac operator would have to install; cgo or a Swift helper, which would break cross-compiling or add a second binary to ship.

## Consequences
- Nothing extra to install, and the binary stays CGO-free.
- purego is a new dependency that calls itself beta. Only `internal/source/coreaudio` uses it.
- macOS inputs are chosen by name; ffmpeg's numeric device indexes don't work.
- kookbox itself, not ffmpeg, opens the input, so macOS microphone permission applies to kookbox.
