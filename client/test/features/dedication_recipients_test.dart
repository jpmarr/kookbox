import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/domain/roster.dart';
import 'package:kookbox_client/features/room/library/library_actions.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/state/api.dart';

void main() {
  test(
    'recipients: connected first, without me, displays, bans or former members',
    () {
      final roster = buildRoster(
        members: {
          for (final m in const [
            RoomMember(userId: 'me', name: 'Me'),
            RoomMember(userId: 'amy', name: 'Amy'),
            RoomMember(userId: 'bob', name: 'Bob'),
            RoomMember(userId: 'tv', name: 'TV', display: true),
            RoomMember(userId: 'ben', name: 'Ben'),
            RoomMember(userId: 'old', name: 'Old', former: true),
          ])
            m.userId: m,
        },
        present: {
          for (final id in ['me', 'bob', 'owner'])
            id: PresentUser(userId: id, name: id == 'owner' ? 'Owner' : id),
        },
        bans: [BanInfo(target: BanTarget(userId: 'ben'))],
        self: 'me',
      );
      expect(
        [for (final p in dedicationRecipients(roster)) p.userId],
        ['bob', 'owner', 'amy'],
      );
    },
  );
}
