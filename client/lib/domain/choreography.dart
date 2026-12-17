import 'package:flutter/foundation.dart';

import '../protocol/protocol.dart';
import '../state/room_state.dart';

/// What the queue looks like on screen: the playing entry is never also a
/// queue tile, even while the server's remove is still in flight.
class QueueView {
  QueueView(this.epoch, this.nowPlaying, List<QueueEntry> queue)
    : queue = List.unmodifiable(
        nowPlaying == null ? queue : queue.where((e) => e.id != nowPlaying.id),
      );

  factory QueueView.of(RoomState s) =>
      QueueView(s.epoch, s.nowPlaying, s.queue);

  final String epoch;
  final QueueEntry? nowPlaying;
  final List<QueueEntry> queue;
}

sealed class MotionOp {
  const MotionOp(this.id, {this.historical = false});

  final String id;

  /// Reconciles a change the user did not watch happen (snapshot, replay, new
  /// epoch): plain fades and moves, no celebratory effects.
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

/// [witnessedWins]: entries whose voted-off result was seen live; only those
/// leave with a win.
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

  void pollEnded(QueueEntry? old, QueueEntry e) {
    if (historical || old == null) return;
    final was = _outcome(old), now = _outcome(e);
    if (now != PollOutcome.POLL_OUTCOME_UNSPECIFIED && was != now) {
      polls.add(PollEndedOp(e.id, now));
    }
  }

  if (nowPlaying != null && nowPlaying.id == wasPlaying?.id) {
    pollEnded(wasPlaying, nowPlaying);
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
    pollEnded(old, e);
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

/// Diffs every state as it arrives, so ops survive several events landing in
/// one frame.
class QueueChoreographer extends ChangeNotifier {
  QueueChoreographer(QueueView initial)
    : _current = Choreography(initial, const []);

  Choreography _current;
  final _wins = <String, Poll>{};

  Choreography get current => _current;

  QueueView get view => _current.view;

  void push(QueueView next, {bool live = true}) {
    final c = choreograph(
      view,
      next,
      live: live,
      witnessedWins: _wins.keys.toSet(),
    );
    final entries = {
      for (final e in [?next.nowPlaying, ...next.queue]) e.id: e,
    };
    for (final op in c.ops) {
      if (op is PollEndedOp && op.votedOff) _wins[op.id] = entries[op.id]!.poll;
    }
    _wins.removeWhere((id, poll) {
      final e = entries[id];
      return e == null ||
          !e.hasPoll() ||
          e.poll.outcome != PollOutcome.POLL_OUTCOME_VOTED_OFF ||
          e.poll.startedByUserId != poll.startedByUserId ||
          e.poll.endsAtUnixMs != poll.endsAtUnixMs;
    });
    _current = c;
    notifyListeners();
  }
}
