import '../../domain/poll.dart';
import '../../domain/queue_timing.dart';
import '../../protocol/protocol.dart';
import '../../state/room_state.dart';

String who(String userId, {String name = '', String? self, QueueEntry? entry}) {
  if (userId.isEmpty) return 'someone';
  if (userId == self) return 'you';
  if (name.trim().isNotEmpty) return name.trim();
  if (entry != null &&
      entry.requestedByUserId == userId &&
      entry.hasRequestedByName() &&
      entry.requestedByName.trim().isNotEmpty) {
    return entry.requestedByName.trim();
  }
  final i = userId.indexOf(':');
  return i < 0 ? 'someone' : userId.substring(i + 1);
}

/// The tile's short line and its tooltip for a played entry.
(String, String) playedText(PlayedEntry p, {String? self}) {
  final by = p.byUserId.isEmpty
      ? null
      : who(p.byUserId, name: p.byName, self: self, entry: p.entry);
  final after = p.elapsedMs == null ? null : formatMinutes(p.elapsedMs!);
  String line(String verb, {bool named = true}) => [
    verb,
    if (after != null) 'after $after',
    if (by != null && named) 'by $by',
  ].join(' ');
  return switch (p.ending) {
    Ending.played => ('played', 'Played'),
    Ending.skipped => ('skipped', line('Skipped')),
    Ending.votedOff => (
      'voted off',
      [
        line('Voted off', named: false),
        if (p.entry.hasPoll()) pollForecast(p.entry.poll),
      ].join(' · '),
    ),
    Ending.banned => ('banned', line('Banned')),
    Ending.failed => ('failed', line('Failed')),
  };
}

bool samePoll(QueueEntry a, QueueEntry b) {
  if (a.hasPoll() != b.hasPoll()) return false;
  if (!a.hasPoll()) return true;
  return a.poll.startedByUserId == b.poll.startedByUserId &&
      a.poll.endsAtUnixMs == b.poll.endsAtUnixMs &&
      a.poll.outcome == b.poll.outcome;
}

List<String> entryNotes(
  QueueEntry e, {
  String? dueAt,
  String? self,
  int? serverNowMs,
}) => [
  if (dueAt != null) 'Due to play at $dueAt',
  if (e.locked) "Locked: it can't be voted off",
  if (e.hasPoll())
    pollTooltip(
      e.poll,
      name: (id) => who(id, self: self, entry: e),
      serverNowMs: serverNowMs,
    ),
];
