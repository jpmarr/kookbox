# proto

The protobuf schema is the source of truth for the server and the client ([ADR-0003](../docs/adr/0003-realtime-protocol.md)). It is a buf v2 module rooted here, so files live under `kookbox/v1/` with `package kookbox.v1`.

- Each file sets `option go_package = "github.com/jpmarr/kookbox/gen/go/kookbox/v1;kookboxv1";`.
- `make gen` writes Go to `gen/go` and Dart to `client/lib/proto`. Both are committed, and CI fails if they drift.
- `protoc-gen-go` is pinned by the `tool` directive in `go.mod`. `protoc-gen-dart` is pinned in `tools/protoc_dart/pubspec.lock` (`protoc_plugin` 25.1.0). The client's `protobuf` (`^6.1.0`) and `fixnum` runtimes must match what that plugin generates.
- Run `make tools` once to fetch the generators.
- Within v1, changes are additive only. On pull requests, `buf breaking` runs against the base commit.
