import '../protocol/protocol.dart';
import '../state/room_state.dart';
import 'poll.dart';

/// The playing entry is never also a queue tile, even before its remove lands.
class QueueView {
  QueueView(
    this.epoch,
    this.nowPlaying,
    List<QueueEntry> queue, {
    List<QueueEntry> history = const [],
  }) : queue = List.unmodifiable(
         nowPlaying == null ? queue : queue.where((e) => e.id != nowPlaying.id),
       ),
       history = List.unmodifiable(
         history.where(
           (h) => h.id != nowPlaying?.id && !queue.any((e) => e.id == h.id),
         ),
       );

  factory QueueView.of(RoomState s) => QueueView(
    s.epoch,
    s.nowPlaying,
    s.queue,
    history: [for (final p in s.played) p.entry],
  );

  final String epoch;
  final QueueEntry? nowPlaying;
  final List<QueueEntry> queue;

  /// Played entries, oldest first.
  final List<QueueEntry> history;
}

sealed class MotionOp {
  const MotionOp(this.id, {this.historical = false});

  final String id;

  /// A change the user didn't watch (snapshot, replay, new epoch): no effects.
  final bool historical;
}

class InsertOp extends MotionOp {
  const InsertOp(super.id, {super.historical});
}

class CollapseOp extends MotionOp {
  const CollapseOp(super.id, {this.votedOff = false, super.historical});

  final bool votedOff;
}

class PromoteOp extends MotionOp {
  const PromoteOp(super.id, {super.historical});
}

class RetireOp extends MotionOp {
  const RetireOp(super.id, {this.votedOff = false, super.historical});

  final bool votedOff;
}

class PollEndedOp extends MotionOp {
  const PollEndedOp(super.id, this.outcome);

  final PollOutcome outcome;

  bool get votedOff => outcome == PollOutcome.POLL_OUTCOME_VOTED_OFF;
}

class PollStartedOp extends MotionOp {
  const PollStartedOp(super.id);
}

class PollCancelledOp extends MotionOp {
  const PollCancelledOp(super.id);
}

class UpdateOp extends MotionOp {
  const UpdateOp(super.id, {super.historical});
}

class Choreography {
  const Choreography(this.view, this.ops);

  final QueueView view;
  final List<MotionOp> ops;

  T? opFor<T extends MotionOp>(String id) {
    for (final op in ops) {
      if (op is T && op.id == id) return op;
    }
    return null;
  }
}

PollOutcome _outcome(QueueEntry? e) => e != null && e.hasPoll()
    ? e.poll.outcome
    : PollOutcome.POLL_OUTCOME_UNSPECIFIED;

/// Only [witnessedWins] (voted off while watched live) leave with a win.
Choreography choreograph(
  QueueView prev,
  QueueView next, {
  bool live = true,
  Set<String> witnessedWins = const {},
}) {
  final historical = !live || prev.epoch != next.epoch;
  final retire = <MotionOp>[];
  final promote = <MotionOp>[];
  final polls = <MotionOp>[];
  final collapse = <MotionOp>[];
  final insert = <MotionOp>[];
  final update = <MotionOp>[];

  final before = {for (final e in prev.queue) e.id: e};
  final after = {for (final e in next.queue) e.id: e};
  final wasPlaying = prev.nowPlaying, nowPlaying = next.nowPlaying;

  if (wasPlaying != null && wasPlaying.id != nowPlaying?.id) {
    retire.add(
      RetireOp(
        wasPlaying.id,
        votedOff: !historical && witnessedWins.contains(wasPlaying.id),
        historical: historical,
      ),
    );
  }
  if (nowPlaying != null && nowPlaying.id != wasPlaying?.id) {
    promote.add(PromoteOp(nowPlaying.id, historical: historical));
  }

  final earlier = {?wasPlaying?.id: ?wasPlaying, ...before};
  void pollChanged(QueueEntry e) {
    final old = earlier[e.id];
    if (historical || old == null) return;
    final was = old.hasPoll() ? pollIdentity(old.poll) : null;
    final now = e.hasPoll() ? pollIdentity(e.poll) : null;
    if (now != null && now != was) {
      polls.add(PollStartedOp(e.id));
    } else if (now == null && was != null && pollRunning(old)) {
      polls.add(PollCancelledOp(e.id));
    }
    final outcome = _outcome(e);
    if (outcome != PollOutcome.POLL_OUTCOME_UNSPECIFIED &&
        (now != was || _outcome(old) != outcome)) {
      polls.add(PollEndedOp(e.id, outcome));
    }
  }

  if (nowPlaying != null) pollChanged(nowPlaying);
  if (nowPlaying != null && nowPlaying.id == wasPlaying?.id) {
    if (nowPlaying != wasPlaying) {
      update.add(UpdateOp(nowPlaying.id, historical: historical));
    }
  }

  for (final e in prev.queue) {
    if (after.containsKey(e.id) || e.id == nowPlaying?.id) continue;
    collapse.add(
      CollapseOp(
        e.id,
        votedOff: !historical && witnessedWins.contains(e.id),
        historical: historical,
      ),
    );
  }
  for (final e in next.queue) {
    final old = before[e.id];
    if (old == null) {
      insert.add(InsertOp(e.id, historical: historical));
      continue;
    }
    pollChanged(e);
    if (old != e) update.add(UpdateOp(e.id, historical: historical));
  }

  return Choreography(next, [
    ...retire,
    ...promote,
    ...polls,
    ...collapse,
    ...insert,
    ...update,
  ]);
}
