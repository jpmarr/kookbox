import 'package:flutter/foundation.dart';

import '../domain/choreography.dart';
import '../protocol/protocol.dart';

/// A live poll change, numbered so a tile can tell one it has not played yet.
class PollCue {
  const PollCue(this.serial, this.op);

  final int serial;
  final MotionOp op;
}

/// Diffs each state as it arrives, so events batched into a frame keep ops.
class QueueChoreographer extends ChangeNotifier {
  QueueChoreographer(QueueView initial)
    : _current = Choreography(initial, const []);

  Choreography _current;
  final _wins = <String, Poll>{};
  final _cues = <String, PollCue>{};
  var _serial = 0;
  var _live = true;

  Choreography get current => _current;

  PollCue? cueFor(String id) => _cues[id];

  /// Whether the latest push was a live change rather than a catch-up.
  bool get live => _live;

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
      if (op is PollStartedOp || op is PollEndedOp || op is PollCancelledOp) {
        _cues.remove(op.id);
        _cues[op.id] = PollCue(++_serial, op);
      }
    }
    while (_cues.length > 64) {
      _cues.remove(_cues.keys.first);
    }
    _wins.removeWhere((id, poll) {
      final e = entries[id];
      return e == null ||
          !e.hasPoll() ||
          e.poll.outcome != PollOutcome.POLL_OUTCOME_VOTED_OFF ||
          e.poll.startedByUserId != poll.startedByUserId ||
          e.poll.endsAtUnixMs != poll.endsAtUnixMs;
    });
    _live = live;
    _current = c;
    notifyListeners();
  }
}
