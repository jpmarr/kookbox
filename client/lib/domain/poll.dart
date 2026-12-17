import '../protocol/protocol.dart';

enum PollPhase { running, kept, tied, votedOff, cancelled }

/// Polls are told apart by who started them and when they end, so a filler
/// turned request can be polled again under the same entry id.
String pollIdentity(Poll p) => '${p.startedByUserId}@${p.endsAtUnixMs}';

PollPhase phaseOf(Poll p) => switch (p.outcome) {
  PollOutcome.POLL_OUTCOME_KEPT => PollPhase.kept,
  PollOutcome.POLL_OUTCOME_TIED => PollPhase.tied,
  PollOutcome.POLL_OUTCOME_VOTED_OFF => PollPhase.votedOff,
  _ => PollPhase.running,
};

bool pollRunning(QueueEntry e) =>
    e.hasPoll() && e.poll.outcome == PollOutcome.POLL_OUTCOME_UNSPECIFIED;

/// Votes close at the deadline, before the server announces the result.
bool pollOpen(Poll p, int serverNowMs) =>
    p.outcome == PollOutcome.POLL_OUTCOME_UNSPECIFIED &&
    serverNowMs < p.endsAtUnixMs.toInt();

bool pollFailed(QueueEntry e) =>
    e.hasPoll() &&
    (e.poll.outcome == PollOutcome.POLL_OUTCOME_KEPT ||
        e.poll.outcome == PollOutcome.POLL_OUTCOME_TIED);

/// Mirrors the server's resolution: a majority to skip (at least one) wins, a tie keeps.
PollPhase predict(int keep, int skip) {
  if (skip > keep && skip >= 1) return PollPhase.votedOff;
  if (skip == keep) return PollPhase.tied;
  return PollPhase.kept;
}

VoteChoice? votedBy(Poll p, String? self) {
  if (self == null) return null;
  if (p.keepUserIds.contains(self)) return VoteChoice.VOTE_CHOICE_KEEP;
  if (p.skipUserIds.contains(self)) return VoteChoice.VOTE_CHOICE_SKIP;
  return null;
}

class VoteOptions {
  const VoteOptions({this.start = false, this.keep = false, this.skip = false});

  static const none = VoteOptions();

  final bool start, keep, skip;

  bool get any => start || keep || skip;
}

bool quotaAllows(PermissionWindow? w) =>
    w == null || (w.allowed && (!w.limited || w.remaining > 0));

VoteOptions voteOptions(
  QueueEntry e, {
  required String? self,
  required bool canStart,
  required int? serverNowMs,
  bool played = false,
  bool skipping = false,
  bool spectator = false,
  PermissionWindow? quota,
  VoteChoice? pending,
}) {
  if (played ||
      self == null ||
      spectator ||
      e.locked ||
      skipping ||
      pending != null) {
    return VoteOptions.none;
  }
  if (!e.hasPoll()) {
    return VoteOptions(start: canStart && quotaAllows(quota));
  }
  final p = e.poll;
  final open = serverNowMs == null
      ? p.outcome == PollOutcome.POLL_OUTCOME_UNSPECIFIED
      : pollOpen(p, serverNowMs);
  if (!open || votedBy(p, self) != null) {
    return VoteOptions.none;
  }
  return const VoteOptions(keep: true, skip: true);
}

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
  if (predict(keep, skip) == PollPhase.votedOff) {
    final n = skip - keep;
    return 'Going: $skip skip, $keep keep. '
        '$n more keep ${n == 1 ? 'vote saves' : 'votes save'} it';
  }
  final n = keep - skip + 1;
  return 'Staying: $keep keep, $skip skip. '
      '$n more skip ${n == 1 ? 'vote' : 'votes'} would vote it off';
}

/// Seconds left, rounded up so the label never reads 0 while votes are open.
int secondsLeft(Poll p, int serverNowMs) {
  final ms = p.endsAtUnixMs.toInt() - serverNowMs;
  return ms <= 0 ? 0 : (ms + 999) ~/ 1000;
}

String pollTooltip(
  Poll p, {
  required String Function(String userId) name,
  int? serverNowMs,
}) {
  final by = name(p.startedByUserId);
  if (p.outcome == PollOutcome.POLL_OUTCOME_UNSPECIFIED) {
    return [
      'Skip vote started by $by',
      if (serverNowMs != null) '${secondsLeft(p, serverNowMs)}s left',
      pollForecast(p),
    ].join(' · ');
  }
  if (p.outcome == PollOutcome.POLL_OUTCOME_VOTED_OFF) return pollForecast(p);
  return "$by's skip vote failed: ${pollForecast(p).toLowerCase()}";
}
