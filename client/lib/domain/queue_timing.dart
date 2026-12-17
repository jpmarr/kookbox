import '../protocol/protocol.dart';
import '../state/room_state.dart';
import 'choreography.dart';

/// Server times at which each upcoming entry should start; empty when unknowable.
Map<String, int> dueTimes(RoomState state, int serverNowMs) {
  final now = state.nowPlaying;
  if (now == null || !progressRunning(state)) return const {};
  final elapsed = elapsedAt(state, serverNowMs);
  final duration = now.track.durationMs;
  if (elapsed == null || duration <= 0) return const {};
  var at = serverNowMs + duration - elapsed;
  final due = <String, int>{};
  for (final e in QueueView.of(state).queue) {
    due[e.id] = at;
    final d = e.track.durationMs;
    if (d <= 0) break;
    at += d;
  }
  return due;
}

/// How a poll stands, or how it ended.
String pollForecast(Poll poll) {
  final keep = poll.keepUserIds.length, skip = poll.skipUserIds.length;
  switch (poll.outcome) {
    case PollOutcome.POLL_OUTCOME_VOTED_OFF:
      return 'Voted off, $skip to $keep';
    case PollOutcome.POLL_OUTCOME_TIED:
      return 'Tied $keep all: it stays';
    case PollOutcome.POLL_OUTCOME_KEPT:
      return 'Kept, $keep to $skip';
    default:
  }
  if (skip > keep) {
    final n = skip - keep;
    return 'Going: $skip skip, $keep keep. '
        '$n more keep ${n == 1 ? 'vote saves' : 'votes save'} it';
  }
  final n = keep - skip + 1;
  return 'Staying: $keep keep, $skip skip. '
      '$n more skip ${n == 1 ? 'vote' : 'votes'} would vote it off';
}

String formatMinutes(int ms) {
  final s = (ms / 1000).round();
  if (s < 60) return '${s}s';
  final m = s ~/ 60;
  return '${m}m';
}

String formatClock(int ms) {
  final s = (ms ~/ 1000).clamp(0, 359999);
  final m = s ~/ 60, r = s % 60;
  return '$m:${r.toString().padLeft(2, '0')}';
}
