import '../proto/kookbox/v1/envelope.pb.dart';
import '../proto/kookbox/v1/event.pb.dart';

export '../proto/kookbox/v1/command.pb.dart';
export '../proto/kookbox/v1/envelope.pb.dart';
export '../proto/kookbox/v1/event.pb.dart';
export '../proto/kookbox/v1/model.pb.dart';

final int protocolVersion = ProtocolVersion.PROTOCOL_VERSION_V1.value;

/// Stamped by `make client`; empty in development builds.
const clientBuildId = String.fromEnvironment('KOOKBOX_BUILD_ID');

bool needsReload(Envelope env) =>
    env.protocol != protocolVersion ||
    (env.hasEvent() && env.event.whichBody() == Event_Body.reload);

/// True when a room event has a variant this client can't apply; rejoin for a Snapshot.
bool requiresResync(Event event) {
  if (event.roomId.isEmpty) return false;
  return switch (event.whichBody()) {
    Event_Body.notSet => true,
    Event_Body.queueChanged => event.queueChanged.ops.any(
      (op) => op.whichOp() == QueueOp_Op.notSet,
    ),
    _ => false,
  };
}
