import 'package:flutter/foundation.dart';

import '../domain/choreography.dart';
import '../protocol/protocol.dart';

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
