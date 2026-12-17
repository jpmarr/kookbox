# proto

The protobuf schema is the source of truth for the server and the client ([ADR-0003](../docs/adr/0003-realtime-protocol.md)). It is a buf v2 module rooted here, so files live under `kookbox/v1/` with `package kookbox.v1`.

- Each file sets `option go_package = "github.com/jpmarr/kookbox/gen/go/kookbox/v1;kookboxv1";`.
- `make gen` writes Go to `gen/go` and Dart to `client/lib/proto`. Both are committed, and CI fails if they drift.
- `protoc-gen-go` is pinned by the `tool` directive in `go.mod`. `protoc-gen-dart` is pinned in `tools/protoc_dart/pubspec.lock` (`protoc_plugin` 25.1.0). The client's `protobuf` (`^6.1.0`) and `fixnum` runtimes must match what that plugin generates.
- Run `make tools` once to fetch the generators.
- Within v1, changes are additive only. On pull requests, `buf breaking` runs against the base commit.

## Files

- `kookbox/v1/envelope.proto`: `Envelope` and the `ProtocolVersion` enum.
- `kookbox/v1/command.proto`: client commands and their `Result` (an `Error` or a typed ok payload).
- `kookbox/v1/event.proto`: room events (`seq`-numbered), the connection-scoped `Reload`, `PolicyWindow` (per connection, zero `seq`, sent only to clients that set `JoinRoom.policy_windows`) and `ProgressChanged` (likewise, for `JoinRoom.progress`).
- `kookbox/v1/model.proto`: shared value types.

## Schema rules

- Use `optional` wherever absence differs from zero or false. Presence can't be changed later.
- Oneof fields take tags from 10 up, above every regular field. protobuf-go writes oneofs last and Dart writes in tag order, so this keeps the two encoders byte-identical.
- These numbers never change, even across major versions, so a mismatched client can always decode a reload:
  - `Envelope.protocol = 1`
  - `Envelope.event = 12`
  - `Event.reload = 13`
  - `Reload.server_protocol = 1`
- Unknown variants:
  - The server answers a `Command` with no known `kind` with `ERROR_CODE_INVALID`.
  - A client that sees a room `Event` with no known `body`, or a `QueueOp` with no known `op`, rejoins with an empty cursor to get a fresh `Snapshot`.
- Resume cursor: `(epoch, last_seq)`. The server replies with a `Snapshot` when the epoch differs, the seq is zero or in the future, or the seq has fallen out of the replay ring. A `Snapshot`'s event `seq` is the boundary: the next event is `seq + 1`.
- WebSocket close codes: 4001 resync (reconnect and rejoin with an empty cursor), 4002 protocol mismatch (after `Reload`), 4003 device signed out (don't reconnect; sign in again), 4004 access changed (reconnect; a `JoinRoom` the user may no longer make fails with `ERROR_CODE_DENIED`).
- `QueueChanged.ops` apply in order. `QueueMove.to_index` is the position after the entry has been removed.

## Golden fixtures

`testdata/protocol/*.binpb` are encoded `Envelope`s.
- `internal/protocol/golden_test.go` and `client/test/protocol/golden_test.dart` each build the same messages, decode every fixture and check the bytes.
- After a schema change, add the builder on both sides and run `make golden` to rewrite the files.
- Dart builders must leave default-valued non-`optional` fields unset. Dart encodes an explicitly set `false`, `0` or `''`, but Go omits it, so the bytes would diverge.
