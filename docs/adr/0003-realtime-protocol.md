# ADR-0003: Realtime protocol is WebSocket + protobuf, with a versioned schema and codegen

- Status: Accepted (approved with the plan, 2026-12-16)
- Date: 2026-12-16

## Context
The legacy protocol was a custom binary TCP framing with reflection-registered messages, duplicated on both sides. Its useful parts were Command, Response and Notification messages with correlation ids and an explicit status. The new client is Flutter web, so the transport must work in browsers. Room state changes must reach every client in order, quickly, and recover after phones sleep.

## Options
- **WebSocket + JSON** (hand-written or JSON Schema): easy to debug; weak typing across Go and Dart; larger payloads.
- **WebSocket + protobuf** (`buf` → `protoc-gen-go` + Dart `protoc_plugin`): typed on both sides, compact, with breaking-change detection via `buf breaking`. Needs a debug view.
- **ConnectRPC / gRPC-web streaming**: good for unary calls. Server streaming works from browsers, but bidirectional streaming doesn't. Two transports to run.

## Decision
- One **WebSocket** per client tab at `/ws`, using binary frames of `kookbox.v1.Envelope`:
  ```proto
  message Envelope {
    uint32 protocol = 1;           // major version; mismatch → server sends Reload
    oneof body {
      Command command = 10;        // client → server, carries client correlation id
      Result  result  = 11;        // exactly one per Command: ok | Error{code, retry_at, detail}
      Event   event   = 12;        // server → client, room-scoped, seq-numbered
    }
  }
  ```
- **Ordering and recovery:** every room event has a monotonically increasing `seq`. On (re)connect the client sends `JoinRoom{room, last_seq}`. The server replies with the missed events from a short in-memory ring, or a fresh `Snapshot` when the gap is too large.
- **Schema rules:** `proto/kookbox/v1` is the source of truth. CI runs `buf lint`, `buf breaking` against `master` and codegen drift checks. Additive changes only within v1.
- **Plain HTTP** for things that aren't realtime: auth flows, art (`/art/...`), the audio stream (`/rooms/{id}/stream.mp3`), health, and a JSON debug endpoint (`/debug/rooms/{id}` → protojson) for development.
- **Backpressure:** each session has a bounded send buffer. On overflow the session is closed with a "resync" code, and the client reconnects and resumes from the snapshot.

## Consequences
- The gateway translates Envelopes to and from room-actor messages. Per-connection projections (for example `myRating` in `TrackChanged`, or quota windows) are added in the gateway, not the actor.
- Generated Dart lives in `client/lib/proto` and is committed, so the client builds without `buf` installed.

## Sources
- buf breaking-change detection: https://buf.build/docs/breaking/
- Dart protobuf: https://pub.dev/packages/protobuf
- Connect bidirectional-streaming browser limits: https://connectrpc.com/docs/web/getting-started
