import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/state/room_state.dart';

const room = 'main';

Event presence(int seq, String id, {required bool online, String name = ''}) =>
    Event(
      roomId: room,
      seq: Int64(seq),
      presenceChanged: PresenceChanged(
        user: PresentUser(userId: id, name: name),
        online: online,
      ),
    );

RoomState snapshotWith(List<String> present, {int seq = 5}) => applyEvent(
  RoomState(roomId: room),
  Event(
    roomId: room,
    seq: Int64(seq),
    snapshot: Snapshot(
      epoch: 'e1',
      present: [for (final id in present) PresentUser(userId: id, name: id)],
    ),
  ),
);

void main() {
  test('a snapshot replaces who is present', () {
    var s = snapshotWith(['a', 'b']);
    expect(s.present.keys, unorderedEquals(['a', 'b']));
    s = applyEvent(
      s,
      Event(
        roomId: room,
        seq: Int64(9),
        snapshot: Snapshot(epoch: 'e2'),
      ),
    );
    expect(s.present, isEmpty);
  });

  test('presence changes add, rename and remove users in order', () {
    var s = snapshotWith(['a']);
    s = applyEvent(s, presence(6, 'b', online: true, name: 'Bo'));
    s = applyEvent(s, presence(7, 'b', online: true, name: 'Bob'));
    s = applyEvent(s, presence(8, 'a', online: false));
    expect(s.present.keys, ['b']);
    expect(s.present['b']!.name, 'Bob');
    expect(s.seq, Int64(8));
  });

  test('a presence gap forces a resync', () {
    expect(
      () => applyEvent(snapshotWith(['a']), presence(7, 'b', online: true)),
      throwsA(isA<ResyncRequired>()),
    );
  });

  test('member changes leave the state untouched', () {
    final s = snapshotWith(['a']);
    final next = applyEvent(
      s,
      Event(
        roomId: room,
        memberChanged: MemberChanged(userId: 'a'),
      ),
    );
    expect(identical(next, s), isTrue);
  });
}
