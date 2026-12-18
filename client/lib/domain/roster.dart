import '../protocol/protocol.dart';
import '../state/api.dart';

class Person {
  const Person({
    required this.userId,
    required this.name,
    required this.online,
    this.avatar,
    this.description = '',
    this.role = '',
    this.self = false,
    this.ban,
    this.member,
  });

  final String userId;
  final String name;
  final String? avatar;
  final String description;
  final String role;
  final bool online;
  final bool self;
  final BanInfo? ban;

  /// Null for someone present without a membership row, such as the server owner.
  final RoomMember? member;

  MemberManage? get manage => member?.manage;
}

class Roster {
  const Roster(this.connected, this.offline);

  final List<Person> connected;
  final List<Person> offline;
}

/// Members plus everyone present, split by presence and sorted by name; displays are left out.
Roster buildRoster({
  required Map<String, RoomMember> members,
  required Map<String, PresentUser> present,
  required List<BanInfo> bans,
  required String? self,
  String selfDescription = '',
}) {
  final banOf = {
    for (final b in bans)
      if (b.target.hasUserId()) b.target.userId: b,
  };
  final people = <String, Person>{};
  for (final m in members.values) {
    if (m.display) continue;
    final p = present[m.userId];
    people[m.userId] = Person(
      userId: m.userId,
      name: m.name.isNotEmpty ? m.name : (p?.name ?? ''),
      avatar: m.avatar ?? _nonEmpty(p?.avatar),
      description: m.description,
      role: m.role,
      online: p != null,
      self: m.userId == self,
      ban: banOf[m.userId],
      member: m,
    );
  }
  for (final p in present.values) {
    if (people.containsKey(p.userId) || members[p.userId]?.display == true) {
      continue;
    }
    people[p.userId] = Person(
      userId: p.userId,
      name: p.name,
      avatar: _nonEmpty(p.avatar),
      description: p.userId == self ? selfDescription : '',
      online: true,
      self: p.userId == self,
      ban: banOf[p.userId],
    );
  }
  int byName(Person a, Person b) {
    final c = _sortName(a).compareTo(_sortName(b));
    return c != 0 ? c : a.userId.compareTo(b.userId);
  }

  final all = people.values.toList()..sort(byName);
  return Roster(
    [
      for (final p in all)
        if (p.online) p,
    ],
    [
      for (final p in all)
        if (!p.online) p,
    ],
  );
}

String _sortName(Person p) =>
    (p.name.isEmpty ? p.userId : p.name).toLowerCase();

String? _nonEmpty(String? s) => s == null || s.isEmpty ? null : s;

String displayName(Person p) {
  if (p.name.trim().isNotEmpty) return p.name.trim();
  final id = p.userId;
  return id.substring(id.indexOf(':') + 1);
}

/// "Banned until 15:42", "Banned until Tue 09:00" or "Banned until further notice".
String banLine(BanInfo ban, DateTime now) {
  if (!ban.hasUntilUnixMs()) return 'Banned until further notice';
  final until = DateTime.fromMillisecondsSinceEpoch(ban.untilUnixMs.toInt());
  final hm =
      '${until.hour.toString().padLeft(2, '0')}:${until.minute.toString().padLeft(2, '0')}';
  final sameDay =
      until.year == now.year &&
      until.month == now.month &&
      until.day == now.day;
  if (sameDay) return 'Banned until $hm';
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  if (until.difference(now) < const Duration(days: 6)) {
    return 'Banned until ${days[until.weekday - 1]} $hm';
  }
  return 'Banned until ${until.day}/${until.month} $hm';
}

const permissionLabels = {
  'request_track': 'Request tracks',
  'request_album': 'Request albums',
  'request_locked': 'Request while locked',
  'request_consecutive_artist_tracks': 'Request same artist back to back',
  'skip': 'Skip tracks',
  'vote': 'Start votes',
  'transport': 'Pause & play',
  'volume': 'Change volume',
  'ban_user': 'Ban users',
  'ban_track': 'Ban tracks',
  'join': 'Join the room',
  'invite': 'Invite people',
  'manage_members': 'Manage members',
  'manage_room': 'Manage the room',
};
