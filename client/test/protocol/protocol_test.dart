import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/protocol/protocol.dart';

void main() {
  test('protocol version is v1', () {
    expect(protocolVersion, 1);
  });

  group('needsReload', () {
    test('matching version', () {
      expect(needsReload(Envelope(protocol: protocolVersion)), isFalse);
    });

    test('mismatched version', () {
      expect(needsReload(Envelope(protocol: protocolVersion + 1)), isTrue);
    });

    test('missing version', () {
      expect(needsReload(Envelope()), isTrue);
    });

    test('reload event at the current version', () {
      final env = Envelope(
        protocol: protocolVersion,
        event: Event(reload: Reload(serverProtocol: protocolVersion)),
      );
      expect(needsReload(env), isTrue);
    });
  });

  group('requiresResync', () {
    test('known room event', () {
      final ev = Event(
        roomId: 'room-1',
        queueChanged: QueueChanged(
          ops: [QueueOp(remove: QueueRemove(entryId: 'e1'))],
        ),
      );
      expect(requiresResync(ev), isFalse);
    });

    test('room event without a known body', () {
      expect(requiresResync(Event(roomId: 'room-1')), isTrue);
    });

    test('queue op without a known op', () {
      final ev = Event(
        roomId: 'room-1',
        queueChanged: QueueChanged(ops: [QueueOp()]),
      );
      expect(requiresResync(ev), isTrue);
    });

    test('connection-scoped event', () {
      expect(requiresResync(Event()), isFalse);
    });
  });
}
