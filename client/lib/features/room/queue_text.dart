import '../../domain/queue_timing.dart';
import '../../protocol/protocol.dart';
import '../../state/room_state.dart';

/// Who did something, as the listener should read it.
String who(String userId, {String? self, QueueEntry? entry}) {
  if (userId.isEmpty) return 'someone';
  if (userId == self) return 'you';
  if (entry != null &&
      entry.requestedByUserId == userId &&
      entry.hasRequestedByName() &&
      entry.requestedByName.trim().isNotEmpty) {
    return entry.requestedByName.trim();
  }
  final i = userId.indexOf(':');
  return i < 0 ? userId : userId.substring(i + 1);
}

/// The tile's short line and its tooltip for a played entry.
(String, String) playedText(PlayedEntry p, {String? self}) {
  final by = p.byUserId.isEmpty
      ? null
      : who(p.byUserId, self: self, entry: p.entry);
  final after = p.elapsedMs == null ? null : formatMinutes(p.elapsedMs!);
  return switch (p.ending) {
    Ending.played => ('played', 'Played'),
    Ending.skipped => (
      'skipped',
      [
        'Skipped',
        if (after != null) 'after $after',
        if (by != null) 'by $by',
      ].join(' '),
    ),
    Ending.votedOff => (
      'voted off',
      ['Voted off', if (after != null) 'after $after'].join(' '),
    ),
  };
}

bool pollRunning(QueueEntry e) =>
    e.hasPoll() && e.poll.outcome == PollOutcome.POLL_OUTCOME_UNSPECIFIED;

/// Tooltip lines for a live entry.
List<String> entryNotes(QueueEntry e, {String? dueAt}) => [
  if (dueAt != null) 'Due to play at $dueAt',
  if (e.locked) "Locked: it can't be voted off",
  if (e.hasPoll()) pollForecast(e.poll),
];
