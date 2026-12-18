import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/domain/roster.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/state/api.dart';

RoomMember member(
  String id,
  String name, {
  String role = 'listener',
  bool display = false,
}) => RoomMember(userId: id, name: name, role: role, display: display);

PresentUser here(String id, String name, [String avatar = '']) =>
    PresentUser(userId: id, name: name, avatar: avatar);

void main() {
  test('splits by presence, sorts by name and leaves out displays', () {
    final r = buildRoster(
      members: {
        'u_bo': member('u_bo', 'bob'),
        'u_al': member('u_al', 'Alice', role: 'dj'),
        'u_tv': member('u_tv', 'Telly', display: true),
        'u_cy': member('u_cy', 'Cy'),
      },
      present: {
        'u_bo': here('u_bo', 'bob'),
        'u_al': here('u_al', 'Alice'),
        'u_tv': here('u_tv', 'Telly'),
        'dev:owner': here('dev:owner', 'Olive', 'star:amber'),
      },
      bans: const [],
      self: 'u_al',
    );
    expect([for (final p in r.connected) p.name], ['Alice', 'bob', 'Olive']);
    expect([for (final p in r.offline) p.name], ['Cy']);
    final olive = r.connected.last;
    expect(olive.member, isNull);
    expect(olive.avatar, 'star:amber');
    expect(r.connected.first.self, isTrue);
    expect(r.connected.first.role, 'dj');
  });

  test(
    'marks banned users and uses the session description for an implicit self',
    () {
      final r = buildRoster(
        members: {'u_bo': member('u_bo', 'Bob')},
        present: {'dev:me': here('dev:me', 'Me')},
        bans: [
          BanInfo(target: BanTarget(userId: 'u_bo')),
          BanInfo(
            target: BanTarget(
              track: TrackRef(source: 'local', id: '1'),
            ),
          ),
        ],
        self: 'dev:me',
        selfDescription: 'hi',
      );
      expect(r.offline.single.ban, isNotNull);
      expect(r.connected.single.description, 'hi');
    },
  );

  test('ban lines read like the legacy tooltip', () {
    final now = DateTime(2026, 12, 18, 10);
    BanInfo until(DateTime t) =>
        BanInfo(untilUnixMs: Int64(t.millisecondsSinceEpoch));
    expect(banLine(BanInfo(), now), 'Banned until further notice');
    expect(
      banLine(until(DateTime(2026, 12, 18, 15, 42)), now),
      'Banned until 15:42',
    );
    expect(
      banLine(until(DateTime(2026, 12, 19, 0, 0)), now),
      'Banned until Sat 00:00',
    );
    expect(
      banLine(until(DateTime(2027, 1, 30, 9, 5)), now),
      'Banned until 30/1 09:05',
    );
    expect(
      banLine(
        until(DateTime(2026, 12, 18, 11, 5)),
        now,
        serverOffsetMs: const Duration(hours: 1).inMilliseconds,
      ),
      'Banned until 10:05',
    );
  });
}
