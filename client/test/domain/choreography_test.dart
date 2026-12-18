import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/domain/choreography.dart';
import 'package:kookbox_client/motion/queue_choreographer.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/state/room_state.dart';

import '../support/fakes.dart';

const room = 'main';

RoomState seeded(String? now, List<String> queue, {String epoch = 'e1'}) =>
    applyEvent(
      RoomState(roomId: room),
      snapshotEvent(
        room,
        5,
        epoch: epoch,
        now: now == null ? null : entry(now),
        queue: [for (final id in queue) entry(id)],
      ),
    );

List<String> describe(Choreography c) => [
  for (final op in c.ops)
    switch (op) {
          InsertOp() => 'insert ${op.id}',
          CollapseOp() => 'collapse ${op.id}${op.votedOff ? ' voted' : ''}',
          PromoteOp() => 'promote ${op.id}',
          RetireOp() => 'retire ${op.id}${op.votedOff ? ' voted' : ''}',
          PollEndedOp() => 'poll ${op.id} ${op.outcome.name}',
          PollStartedOp() => 'poll ${op.id} started',
          PollCancelledOp() => 'poll ${op.id} cancelled',
          UpdateOp() => 'update ${op.id}',
        } +
        (op.historical ? ' (historical)' : ''),
];

Choreography diff(
  RoomState a,
  RoomState b, {
  bool live = true,
  Set<String> wins = const {},
}) => choreograph(
  QueueView.of(a),
  QueueView.of(b),
  live: live,
  witnessedWins: wins,
);

List<String> pushAll(List<(RoomState, bool)> states) {
  final c = QueueChoreographer(QueueView.of(states.first.$1));
  final out = <String>[];
  for (final (s, live) in states.skip(1)) {
    c.push(QueueView.of(s), live: live);
    out.addAll(describe(c.current));
  }
  return out;
}

Event pollEnded(int seq, String id, PollOutcome outcome) => Event(
  roomId: room,
  seq: Int64(seq),
  pollEnded: PollEnded(
    entryId: id,
    poll: Poll(outcome: outcome),
  ),
);

Event pollStarted(int seq, String id) => Event(
  roomId: room,
  seq: Int64(seq),
  pollStarted: PollStarted(entryId: id, poll: Poll()),
);

Event trackChanged(int seq, QueueEntry e) => Event(
  roomId: room,
  seq: Int64(seq),
  trackChanged: TrackChanged(entry: e),
);

void main() {
  test('an identical state gives no ops', () {
    final s = seeded('np', ['a', 'b']);
    expect(describe(diff(s, s)), isEmpty);
  });

  test('an avatar-only update keeps the running poll quiet', () {
    final running = entry('a')
      ..poll = Poll(startedByUserId: 'u:sam', skipUserIds: ['u:sam']);
    final a = applyEvent(
      RoomState(roomId: room),
      snapshotEvent(room, 5, now: entry('np'), queue: [running]),
    );
    final b = applyEvent(
      a,
      queueEvent(room, 6, [
        updateOp(running.deepCopy()..requestedByAvatar = 'mic:pink'),
      ]),
    );
    expect(describe(diff(a, b)), ['update a']);
  });

  test('insert, remove and reorder', () {
    final a = seeded('np', ['a', 'b', 'c']);
    final b = applyEvent(
      a,
      queueEvent(room, 6, [
        removeOp('b'),
        insertOp(0, entry('d')),
        moveOp('c', 1),
      ]),
    );
    final c = diff(a, b);
    expect(describe(c), ['collapse b', 'insert d']);
    expect([for (final e in c.view.queue) e.id], ['d', 'c', 'a']);
  });

  test('track change: promote and retire, with no duplicate tile mid-way', () {
    final a = seeded('np', ['a', 'b']);
    final mid = applyEvent(a, trackChanged(6, entry('a')));
    final end = applyEvent(mid, queueEvent(room, 7, [removeOp('a')]));

    final first = diff(a, mid);
    expect(describe(first), ['retire np', 'promote a']);
    expect([for (final e in first.view.queue) e.id], ['b']);
    expect(describe(diff(mid, end)), isEmpty);
    expect(describe(diff(a, end)), ['retire np', 'promote a']);
  });

  test('a voted-off queue entry collapses with the win', () {
    var s = seeded('np', ['a', 'b']);
    s = applyEvent(s, pollStarted(6, 'b'));
    final ended = applyEvent(
      s,
      pollEnded(7, 'b', PollOutcome.POLL_OUTCOME_VOTED_OFF),
    );
    final gone = applyEvent(ended, queueEvent(room, 8, [removeOp('b')]));

    expect(describe(diff(s, ended)), [
      'poll b POLL_OUTCOME_VOTED_OFF',
      'update b',
    ]);
    expect(describe(diff(ended, gone)), ['collapse b']);
    expect(describe(diff(ended, gone, wins: {'b'})), ['collapse b voted']);
    expect(pushAll([(s, true), (ended, true), (gone, true)]), [
      'poll b POLL_OUTCOME_VOTED_OFF',
      'update b',
      'collapse b voted',
    ]);
  });

  test('kept and tied polls end without a collapse', () {
    for (final outcome in [
      PollOutcome.POLL_OUTCOME_KEPT,
      PollOutcome.POLL_OUTCOME_TIED,
    ]) {
      final s = applyEvent(seeded('np', ['a']), pollStarted(6, 'a'));
      final ended = applyEvent(s, pollEnded(7, 'a', outcome));
      final c = diff(s, ended);
      expect(c.ops.whereType<PollEndedOp>().single.votedOff, isFalse);
      expect(c.ops.whereType<CollapseOp>(), isEmpty);
    }
  });

  test('a voted-off playing entry retires as voted', () {
    final s = applyEvent(seeded('np', ['a']), pollStarted(6, 'np'));
    final ended = applyEvent(
      s,
      pollEnded(7, 'np', PollOutcome.POLL_OUTCOME_VOTED_OFF),
    );
    final next = applyEvent(ended, trackChanged(8, entry('a')));
    expect(describe(diff(s, ended)), [
      'poll np POLL_OUTCOME_VOTED_OFF',
      'update np',
    ]);
    expect(pushAll([(s, true), (ended, true), (next, true)]).sublist(2), [
      'retire np voted',
      'promote a',
    ]);
  });

  test('replays and new epochs reconcile without win effects', () {
    final s = applyEvent(seeded('np', ['a', 'b']), pollStarted(6, 'b'));
    final ended = applyEvent(
      s,
      pollEnded(7, 'b', PollOutcome.POLL_OUTCOME_VOTED_OFF),
    );
    final gone = applyEvent(ended, queueEvent(room, 8, [removeOp('b')]));
    expect(describe(diff(s, gone, live: false)), ['collapse b (historical)']);

    final resync = seeded('x', ['a', 'c'], epoch: 'e2');
    expect(describe(diff(s, resync)), [
      'retire np (historical)',
      'promote x (historical)',
      'collapse b (historical)',
      'insert c (historical)',
    ]);
  });

  test('a win learned from a snapshot is not celebrated later', () {
    final s = applyEvent(seeded('np', ['a']), pollStarted(6, 'np'));
    final ended = applyEvent(
      s,
      pollEnded(7, 'np', PollOutcome.POLL_OUTCOME_VOTED_OFF),
    );
    final snap = applyEvent(
      RoomState(roomId: room),
      snapshotEvent(room, 7, now: ended.nowPlaying, queue: ended.queue),
    );
    final next = applyEvent(snap, trackChanged(8, entry('a')));
    expect(pushAll([(seeded(null, []), true), (snap, false), (next, true)]), [
      'promote np (historical)',
      'insert a (historical)',
      'retire np',
      'promote a',
    ]);
  });

  test('a resync that drops the poll forgets the witnessed win', () {
    final s = applyEvent(seeded('np', ['a']), pollStarted(6, 'np'));
    final ended = applyEvent(
      s,
      pollEnded(7, 'np', PollOutcome.POLL_OUTCOME_VOTED_OFF),
    );
    final restarted = seeded('np', ['a'], epoch: 'e2');
    final next = applyEvent(restarted, trackChanged(6, entry('a')));
    expect(
      pushAll([(s, true), (ended, true), (restarted, false), (next, true)])
          .sublist(2),
      ['update np (historical)', 'retire np', 'promote a'],
    );
  });

  test(
    'a different voted-off poll after a resync is not the witnessed one',
    () {
      final s = applyEvent(seeded('np', ['a']), pollStarted(6, 'np'));
      final ended = applyEvent(
        s,
        pollEnded(7, 'np', PollOutcome.POLL_OUTCOME_VOTED_OFF),
      );
      final restarted = applyEvent(
        RoomState(roomId: room),
        snapshotEvent(
          room,
          3,
          epoch: 'e2',
          now: entry('np')
            ..poll = Poll(
              startedByUserId: 'someone-else',
              outcome: PollOutcome.POLL_OUTCOME_VOTED_OFF,
            ),
          queue: [entry('a')],
        ),
      );
      final next = applyEvent(restarted, trackChanged(4, entry('a')));
      expect(
        pushAll([(s, true), (ended, true), (restarted, false), (next, true)])
            .sublist(2),
        ['update np (historical)', 'retire np', 'promote a'],
      );
    },
  );

  group('poll ops', () {
    Event started(int seq, String id, {int endsAt = 1000}) => Event(
      roomId: room,
      seq: Int64(seq),
      pollStarted: PollStarted(
        entryId: id,
        poll: Poll(startedByUserId: 'u:sam', endsAtUnixMs: Int64(endsAt)),
      ),
    );

    Event cancelled(int seq, String id) => Event(
      roomId: room,
      seq: Int64(seq),
      pollCancelled: PollCancelled(entryId: id),
    );

    test('a live poll starts and is cancelled', () {
      final a = seeded('np', ['a']);
      final b = applyEvent(a, started(6, 'a'));
      final c = applyEvent(b, cancelled(7, 'a'));
      expect(describe(diff(a, b)), ['poll a started', 'update a']);
      expect(describe(diff(b, c)), ['poll a cancelled', 'update a']);
    });

    test('a historical change has no poll ops', () {
      final a = seeded('np', ['a']);
      final b = applyEvent(a, started(6, 'a'));
      expect(diff(a, b, live: false).ops.whereType<PollStartedOp>(), isEmpty);
    });

    test('a running poll survives promotion without new poll ops', () {
      final a = applyEvent(seeded('np', ['a', 'b']), started(6, 'a'));
      final b = applyEvent(a, trackChanged(7, a.queue.first));
      expect(describe(diff(a, b)), ['retire np', 'promote a']);
    });

    test('a second poll on the same entry id starts again', () {
      var a = applyEvent(seeded('np', ['a']), started(6, 'a'));
      a = applyEvent(
        a,
        Event(
          roomId: room,
          seq: Int64(7),
          pollEnded: PollEnded(
            entryId: 'a',
            poll: a.queue.first.poll.rebuild(
              (p) => p.outcome = PollOutcome.POLL_OUTCOME_KEPT,
            ),
          ),
        ),
      );
      final b = applyEvent(a, started(8, 'a', endsAt: 9000));
      expect(describe(diff(a, b)), ['poll a started', 'update a']);
    });

    test('cues are numbered per entry and survive batching', () {
      final a = seeded('np', ['a', 'b']);
      final c = QueueChoreographer(QueueView.of(a));
      final b = applyEvent(a, started(6, 'a'));
      c.push(QueueView.of(b));
      final first = c.cueFor('a')!;
      expect(first.op, isA<PollStartedOp>());
      final d = applyEvent(applyEvent(b, started(7, 'b')), cancelled(8, 'a'));
      c.push(QueueView.of(d));
      expect(c.cueFor('a')!.op, isA<PollCancelledOp>());
      expect(c.cueFor('a')!.serial, greaterThan(first.serial));
      expect(c.cueFor('b')!.op, isA<PollStartedOp>());
    });
  });
}
