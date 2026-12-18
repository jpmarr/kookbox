import 'dart:math';

import 'package:fixnum/fixnum.dart';

import '../../protocol/protocol.dart';
import '../../state/room_state.dart';

const _titles = [
  'Blue Monday',
  'Heroes',
  'Teardrop',
  'Windowlicker',
  'Born Slippy',
  'Halcyon',
  'Unfinished Sympathy',
  'Song 2',
  'Common People',
  'Debaser',
  'Hyperballad',
  'Archangel',
];
const _artists = [
  'New Order',
  'Bowie',
  'Massive Attack',
  'Aphex Twin',
  'Underworld',
  'Orbital',
  'Blur',
  'Pulp',
  'Pixies',
  'Björk',
  'Burial',
];
const _bots = ['whiplash', 'narky', 'dj-tom', 'kookbot', 'soak'];

class KookbotSimulator {
  KookbotSimulator({int seed = 1, this.room = 'demo'})
    : _rng = Random(seed),
      state = RoomState(roomId: room) {
    _seq = 1;
    state = applyEvent(
      state,
      Event(
        roomId: room,
        seq: Int64(_seq),
        snapshot: Snapshot(
          epoch: 'e$_epoch',
          nowPlaying: _newEntry(),
          queue: [for (var i = 0; i < 5; i++) _newEntry()],
        ),
      ),
    );
  }

  final String room;
  final Random _rng;
  RoomState state;
  int _seq = 0, _next = 0, _epoch = 1, _voter = 0;
  final List<Event Function()> _followUps = [];

  bool lastWasLive = true;

  QueueEntry _newEntry({bool filler = false}) {
    final n = _next++;
    final bot = _bots[_rng.nextInt(_bots.length)];
    return QueueEntry(
      id: 'q$n',
      track: Track(
        ref: TrackRef(source: 'local', id: 't$n'),
        title: _titles[_rng.nextInt(_titles.length)],
        artist: _artists[_rng.nextInt(_artists.length)],
      ),
      requestedByUserId: filler ? null : 'bot:$bot',
      requestedByName: filler ? null : bot,
    );
  }

  Event _event(void Function(Event e) fill) {
    final e = Event(roomId: room, seq: Int64(++_seq));
    fill(e);
    return e;
  }

  static bool _active(QueueEntry e) =>
      e.hasPoll() && e.poll.outcome == PollOutcome.POLL_OUTCOME_UNSPECIFIED;

  Event _queue(List<QueueOp> ops) =>
      _event((e) => e.queueChanged = QueueChanged(ops: ops));

  RoomState step() {
    lastWasLive = true;
    final event = _followUps.isNotEmpty ? _followUps.removeAt(0)() : _choose();
    state = applyEvent(state, event);
    return state;
  }

  Event _choose() {
    final q = state.queue;
    final roll = _rng.nextDouble();
    if (q.length < 3 || (roll < .28 && q.length < 10)) {
      return _queue([
        QueueOp(
          insert: QueueInsert(
            index: _rng.nextInt(q.length + 1),
            entry: _newEntry(filler: _rng.nextDouble() < .3),
          ),
        ),
      ]);
    }
    if (roll < .40) {
      final e = q[_rng.nextInt(q.length)];
      Event remove() => _queue([QueueOp(remove: QueueRemove(entryId: e.id))]);
      if (!_active(e)) return remove();
      _followUps.add(remove);
      return _event((ev) => ev.pollCancelled = PollCancelled(entryId: e.id));
    }
    if (roll < .56) {
      return _queue([
        QueueOp(
          move: QueueMove(
            entryId: q[_rng.nextInt(q.length)].id,
            toIndex: _rng.nextInt(q.length),
          ),
        ),
      ]);
    }
    final candidates = [?state.nowPlaying, ...q];
    final polled = candidates.where(_active).toList();
    final unpolled = candidates.where((e) => !e.hasPoll()).toList();
    if (roll < .68 && polled.length < 2 && unpolled.isNotEmpty) {
      return _startPoll(unpolled);
    }
    if (roll < .78 && polled.isNotEmpty) {
      final e = polled[_rng.nextInt(polled.length)];
      return _event(
        (ev) => ev.pollVote = PollVote(
          entryId: e.id,
          userId: 'bot:v${_voter++}',
          choice: _rng.nextBool()
              ? VoteChoice.VOTE_CHOICE_KEEP
              : VoteChoice.VOTE_CHOICE_SKIP,
        ),
      );
    }
    final voted = polled
        .where((e) => e.poll.keepUserIds.length + e.poll.skipUserIds.length > 1)
        .toList();
    if (roll < .88 && voted.isNotEmpty) return _endPoll(voted.first);
    if (roll < .98) return _trackChange();
    return _resync();
  }

  Event _startPoll(List<QueueEntry> q) {
    final e = q[_rng.nextInt(q.length)];
    const starter = 'bot:narky';
    final requester = e.requestedByUserId;
    return _event(
      (ev) => ev.pollStarted = PollStarted(
        entryId: e.id,
        poll: Poll(
          startedByUserId: starter,
          durationMs: 20000,
          skipUserIds: [starter],
          keepUserIds: [
            if (requester.isNotEmpty && requester != starter) requester,
          ],
        ),
      ),
    );
  }

  Event _endPoll(QueueEntry e) {
    final keep = e.poll.keepUserIds.length, skip = e.poll.skipUserIds.length;
    final outcome = skip > keep
        ? PollOutcome.POLL_OUTCOME_VOTED_OFF
        : skip == keep
        ? PollOutcome.POLL_OUTCOME_TIED
        : PollOutcome.POLL_OUTCOME_KEPT;
    final poll = e.poll.rebuild((b) => b.outcome = outcome);
    if (outcome == PollOutcome.POLL_OUTCOME_VOTED_OFF) {
      if (e.id == state.nowPlaying?.id) {
        _followUps.addAll(_advance());
      } else {
        _followUps.add(
          () => _queue([QueueOp(remove: QueueRemove(entryId: e.id))]),
        );
      }
    }
    return _event((ev) => ev.pollEnded = PollEnded(entryId: e.id, poll: poll));
  }

  List<Event Function()> _advance() {
    final next = state.queue.first;
    return [
      () => _event(
        (e) => e.trackChanged = TrackChanged(
          entry: next,
          previous: switch (state.nowPlaying) {
            final now? => TrackEnding(entryId: now.id),
            null => null,
          },
        ),
      ),
      () => _queue([QueueOp(remove: QueueRemove(entryId: next.id))]),
    ];
  }

  Event _trackChange() {
    final steps = _advance();
    final now = state.nowPlaying;
    if (now != null &&
        now.hasPoll() &&
        now.poll.outcome == PollOutcome.POLL_OUTCOME_UNSPECIFIED) {
      _followUps.addAll(steps);
      return _event((e) => e.pollCancelled = PollCancelled(entryId: now.id));
    }
    _followUps.add(steps.last);
    return steps.first();
  }

  Event _resync() {
    lastWasLive = false;
    final queue = List.of(state.queue)..shuffle(_rng);
    if (_rng.nextBool()) queue.removeLast();
    queue.insert(_rng.nextInt(queue.length + 1), _newEntry());
    if (_rng.nextDouble() < .3) _epoch++;
    return _event(
      (e) => e.snapshot = Snapshot(
        epoch: 'e$_epoch',
        nowPlaying: state.nowPlaying,
        queue: queue,
      ),
    );
  }
}
