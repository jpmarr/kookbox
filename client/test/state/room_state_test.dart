import 'dart:math';

import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/state/room_state.dart';

import '../support/fakes.dart';

const room = 'main';

List<String> ids(RoomState s) => [for (final e in s.queue) e.id];

RoomState seeded(List<String> queue, {int seq = 5}) => applyEvent(
  RoomState(roomId: room),
  snapshotEvent(
    room,
    seq,
    now: entry('np'),
    queue: [for (final id in queue) entry(id)],
  ),
);

void main() {
  test('snapshot replaces everything', () {
    final s = applyEvent(
      seeded(['a']),
      Event(
        roomId: room,
        seq: Int64(9),
        snapshot: Snapshot(
          epoch: 'e2',
          nowPlaying: entry('x'),
          nowPlayingStartsAtStreamPosMs: Int64(1234),
          queue: [entry('b'), entry('c')],
        ),
      ),
    );
    expect(s.epoch, 'e2');
    expect(s.seq, Int64(9));
    expect(s.nowPlaying!.id, 'x');
    expect(s.nowPlayingStartsAtStreamPosMs, Int64(1234));
    expect(ids(s), ['b', 'c']);
  });

  test('a snapshot with a new epoch at the same seq still applies', () {
    final s = applyEvent(seeded(['a']), snapshotEvent(room, 5, epoch: 'e2'));
    expect(s.epoch, 'e2');
    expect(s.nowPlaying, isNull);
    expect(s.queue, isEmpty);
  });

  test('an out-of-order report for a streamed entry is ignored', () {
    Event progress(int pos, int elapsed, bool running, int at) => Event(
      roomId: room,
      progressChanged: ProgressChanged(
        entryId: 'np',
        progress: Progress(
          atStreamPosMs: Int64(pos),
          elapsedMs: elapsed,
          running: running,
          atUnixMs: Int64(at),
        ),
      ),
    );
    var s = applyEvent(
      RoomState(roomId: room),
      Event(
        roomId: room,
        seq: Int64(1),
        snapshot: Snapshot(
          epoch: 'e1',
          nowPlaying: entry('np'),
          nowPlayingStartsAtStreamPosMs: Int64(1000),
        ),
      ),
    );
    s = applyEvent(s, progress(5000, 4000, false, 14000));
    s = applyEvent(s, progress(3000, 2000, true, 12000));
    expect(elapsedAt(s, 20000), 4000);
    expect(progressRunning(s), isFalse);
  });

  test('track changed, including silence', () {
    var s = applyEvent(
      seeded([]),
      Event(
        roomId: room,
        seq: Int64(6),
        trackChanged: TrackChanged(
          entry: entry('t'),
          startsAtStreamPosMs: Int64(500),
        ),
      ),
    );
    expect(s.nowPlaying!.id, 't');
    expect(s.nowPlayingStartsAtStreamPosMs, Int64(500));
    s = applyEvent(
      s,
      Event(roomId: room, seq: Int64(7), trackChanged: TrackChanged()),
    );
    expect(s.nowPlaying, isNull);
    expect(s.nowPlayingStartsAtStreamPosMs, isNull);
    expect(s.seq, Int64(7));
  });

  test('queue ops apply in order', () {
    final s = applyEvent(
      seeded(['a', 'b', 'c']),
      queueEvent(room, 6, [
        insertOp(1, entry('r', by: 'dev:jo')),
        removeOp('c'),
        moveOp('a', 2),
        updateOp(entry('b', title: 'New B')),
      ]),
    );
    expect(ids(s), ['r', 'b', 'a']);
    expect(s.queue[1].track.title, 'New B');
    expect(s.seq, Int64(6));
  });

  test('an update to the playing entry applies to it and its timeline', () {
    final before = applyEvent(
      RoomState(roomId: room),
      Event(
        roomId: room,
        seq: Int64(5),
        snapshot: Snapshot(
          epoch: 'e1',
          nowPlaying: entry('np'),
          nowPlayingStartsAtStreamPosMs: Int64(1000),
          queue: [entry('a')],
        ),
      ),
    );
    expect(before.timeline.single.entry!.id, 'np');
    final s = applyEvent(
      before,
      queueEvent(room, 6, [updateOp(entry('np', title: 'Cleared'))]),
    );
    expect(s.nowPlaying!.track.title, 'Cleared');
    expect(ids(s), ['a']);
    expect(s.timeline.single.entry!.track.title, 'Cleared');
    expect(s.timeline.single.atStreamPosMs, 1000);
  });

  test('a profile refresh updates playing and upcoming entries in place', () {
    final before = applyEvent(
      RoomState(roomId: room),
      Event(
        roomId: room,
        seq: Int64(5),
        snapshot: Snapshot(
          epoch: 'e1',
          nowPlaying: entry('np'),
          nowPlayingStartsAtStreamPosMs: Int64(1000),
          nowPlayingMyRating: 3,
          queue: [entry('a'), entry('b')],
        ),
      ),
    );
    QueueEntry restyled(String id) => entry(id)..requestedByAvatar = 'mic:pink';
    final s = applyEvent(
      before,
      queueEvent(room, 6, [updateOp(restyled('np')), updateOp(restyled('b'))]),
    );
    expect(s.nowPlaying!.requestedByAvatar, 'mic:pink');
    expect(s.queue[1].requestedByAvatar, 'mic:pink');
    expect(s.queue[0].hasRequestedByAvatar(), isFalse);
    expect(ids(s), ['a', 'b']);
    expect(s.myRating, 3);
    expect(s.timeline.single.atStreamPosMs, 1000);
  });

  test('stale events are ignored', () {
    final s = seeded(['a']);
    expect(
      identical(applyEvent(s, queueEvent(room, 5, [removeOp('a')])), s),
      isTrue,
    );
  });

  test('inconsistent events require a resync', () {
    final s = seeded(['a', 'b']);
    final bad = <String, Event>{
      'gap': queueEvent(room, 7, []),
      'other room': queueEvent('other', 6, []),
      'unknown id': queueEvent(room, 6, [removeOp('zz')]),
      'insert past end': queueEvent(room, 6, [insertOp(3, entry('x'))]),
      'duplicate insert': queueEvent(room, 6, [insertOp(0, entry('a'))]),
      'move past end': queueEvent(room, 6, [moveOp('a', 2)]),
      'unknown op': queueEvent(room, 6, [QueueOp()]),
      'unknown body': Event(roomId: room, seq: Int64(6)),
    };
    for (final MapEntry(:key, :value) in bad.entries) {
      expect(
        () => applyEvent(s, value),
        throwsA(isA<ResyncRequired>()),
        reason: key,
      );
    }
    expect(
      () => applyEvent(RoomState(roomId: room), queueEvent(room, 1, [])),
      throwsA(isA<ResyncRequired>()),
      reason: 'event before snapshot',
    );
  });

  test('randomised ops match a reference list model', () {
    final rnd = Random(42);
    var s = seeded([]);
    final model = <String>[];
    var next = 0;
    for (var seq = 6; seq < 2000; seq++) {
      final ops = <QueueOp>[];
      final work = List.of(model);
      for (var n = rnd.nextInt(4); n > 0; n--) {
        final kind = work.isEmpty ? 0 : rnd.nextInt(4);
        switch (kind) {
          case 0:
            final id = 'e${next++}';
            final at = rnd.nextInt(work.length + 1);
            work.insert(at, id);
            ops.add(insertOp(at, entry(id)));
          case 1:
            final id = work.removeAt(rnd.nextInt(work.length));
            ops.add(removeOp(id));
          case 2:
            final id = work.removeAt(rnd.nextInt(work.length));
            final to = rnd.nextInt(work.length + 1);
            work.insert(to, id);
            ops.add(moveOp(id, to));
          default:
            ops.add(updateOp(entry(work[rnd.nextInt(work.length)])));
        }
      }
      model
        ..clear()
        ..addAll(work);
      s = applyEvent(s, queueEvent(room, seq, ops));
      expect(ids(s), model);
    }
  });

  group('polls', () {
    Event pollEvent(int seq, Event e) => e
      ..roomId = room
      ..seq = Int64(seq);

    Poll pollOf(RoomState s, String id) =>
        (s.nowPlaying!.id == id
                ? s.nowPlaying!
                : s.queue.firstWhere((e) => e.id == id))
            .poll;

    test('start, vote, end and cancel on queue entries and now playing', () {
      var s = seeded(['a', 'b']);
      s = applyEvent(
        s,
        pollEvent(
          6,
          Event(
            pollStarted: PollStarted(
              entryId: 'a',
              poll: Poll(
                startedByUserId: 'amy',
                skipUserIds: ['amy'],
                keepUserIds: ['bob'],
              ),
            ),
          ),
        ),
      );
      s = applyEvent(
        s,
        pollEvent(
          7,
          Event(
            pollVote: PollVote(
              entryId: 'a',
              userId: 'cat',
              choice: VoteChoice.VOTE_CHOICE_SKIP,
            ),
          ),
        ),
      );
      expect(pollOf(s, 'a').skipUserIds, ['amy', 'cat']);
      expect(pollOf(s, 'a').keepUserIds, ['bob']);

      s = applyEvent(
        s,
        pollEvent(
          8,
          Event(
            pollStarted: PollStarted(
              entryId: 'np',
              poll: Poll(startedByUserId: 'cat', skipUserIds: ['cat']),
            ),
          ),
        ),
      );
      s = applyEvent(
        s,
        pollEvent(
          9,
          Event(
            pollVote: PollVote(
              entryId: 'np',
              userId: 'amy',
              choice: VoteChoice.VOTE_CHOICE_KEEP,
            ),
          ),
        ),
      );
      expect(pollOf(s, 'np').keepUserIds, ['amy']);

      s = applyEvent(
        s,
        pollEvent(
          10,
          Event(
            pollEnded: PollEnded(
              entryId: 'a',
              poll: Poll(outcome: PollOutcome.POLL_OUTCOME_VOTED_OFF),
            ),
          ),
        ),
      );
      expect(pollOf(s, 'a').outcome, PollOutcome.POLL_OUTCOME_VOTED_OFF);

      s = applyEvent(
        s,
        pollEvent(11, Event(pollCancelled: PollCancelled(entryId: 'np'))),
      );
      expect(s.nowPlaying!.hasPoll(), isFalse);
      expect(s.seq, Int64(11));
      expect(ids(s), ['a', 'b']);
    });

    test('poll events for an entry that has left only advance seq', () {
      final s = applyEvent(
        seeded(['a']),
        pollEvent(6, Event(pollCancelled: PollCancelled(entryId: 'gone'))),
      );
      expect(s.seq, Int64(6));
      expect(s.queue.single.hasPoll(), isFalse);
    });

    test('a vote on an entry without a poll needs a resync', () {
      expect(
        () => applyEvent(
          seeded(['a']),
          pollEvent(
            6,
            Event(
              pollVote: PollVote(
                entryId: 'a',
                userId: 'amy',
                choice: VoteChoice.VOTE_CHOICE_SKIP,
              ),
            ),
          ),
        ),
        throwsA(isA<ResyncRequired>()),
      );
    });
  });

  group('room controls', () {
    BanTarget user(String id) => BanTarget(userId: id);
    BanTarget track(String id) => BanTarget(
      track: TrackRef(source: 'local', id: id),
    );

    test('snapshot carries transport, volume, stall and bans', () {
      final s = applyEvent(
        RoomState(roomId: room),
        Event(
          roomId: room,
          seq: Int64(3),
          snapshot: Snapshot(
            epoch: 'e',
            paused: true,
            volume: 0,
            stalled: true,
            held: 'device offline',
            bans: [BanInfo(target: user('bob'))],
          ),
        ),
      );
      expect(s.paused, isTrue);
      expect(s.volume, 0);
      expect(s.stalled, isTrue);
      expect(s.held, 'device offline');
      expect(s.bans.single.target.userId, 'bob');
      final legacy = applyEvent(
        RoomState(roomId: room),
        snapshotEvent(room, 1),
      );
      expect(legacy.volume, isNull);
    });

    test('control events update state in order', () {
      var s = seeded([]);
      final events = [
        Event(
          transportChanged: TransportChanged(paused: true, byUserId: 'amy'),
        ),
        Event(volumeChanged: VolumeChanged(volume: 30, byUserId: 'amy')),
        Event(stallChanged: StallChanged(entryId: 'np', stalled: true)),
        Event(
          banned: Banned(ban: BanInfo(target: user('bob'))),
        ),
        Event(
          banned: Banned(ban: BanInfo(target: track('t1'))),
        ),
        Event(
          banned: Banned(
            ban: BanInfo(target: user('bob'), untilUnixMs: Int64(99)),
          ),
        ),
        Event(unbanned: Unbanned(target: track('t1'))),
      ];
      for (final (i, ev) in events.indexed) {
        s = applyEvent(
          s,
          ev
            ..roomId = room
            ..seq = Int64(6 + i),
        );
      }
      expect(s.paused, isTrue);
      expect(s.volume, 30);
      expect(s.stalled, isTrue);
      expect(s.bans, hasLength(1));
      expect(s.bans.single.target.userId, 'bob');
      expect(s.bans.single.untilUnixMs, Int64(99));
      expect(s.seq, Int64(12));
      expect(s.pausedBy, 'amy');
    });

    test('a hold is shown until it ends', () {
      Event held(int seq, String reason) => Event(
        roomId: room,
        seq: Int64(seq),
        heldChanged: HeldChanged(reason: reason),
      );
      var s = applyEvent(seeded([]), held(6, 'device offline'));
      expect(s.held, 'device offline');
      s = applyEvent(s, held(7, ''));
      expect(s.held, isEmpty);
    });

    test('pausedBy follows the live pause and a snapshot clears it', () {
      Event ev(int seq, Event e) => e
        ..roomId = room
        ..seq = Int64(seq);
      Event snap(int seq, String epoch, {bool paused = true}) => ev(
        seq,
        Event(
          snapshot: Snapshot(epoch: epoch, paused: paused),
        ),
      );
      var s = applyEvent(
        seeded([]),
        ev(
          6,
          Event(
            transportChanged: TransportChanged(
              paused: true,
              byUserId: 'amy',
              byName: 'Amy',
            ),
          ),
        ),
      );
      expect(s.pausedBy, 'amy');
      expect(s.pausedByName, 'Amy');
      final resynced = applyEvent(s, snap(7, 'e1'));
      expect(resynced.paused, isTrue);
      expect(resynced.pausedBy, isNull);
      expect(resynced.pausedByName, isNull);
      s = applyEvent(
        s,
        ev(
          7,
          Event(
            transportChanged: TransportChanged(paused: false, byUserId: 'bob'),
          ),
        ),
      );
      expect(s.paused, isFalse);
      expect(s.pausedBy, isNull);
      expect(s.pausedByName, isNull);
    });
  });

  group('policy windows', () {
    Event window(int remaining) => Event(
      roomId: room,
      policyWindow: PolicyWindow(
        windows: [
          PermissionWindow(
            permission: 'request_track',
            allowed: remaining > 0,
            limited: true,
            remaining: remaining,
            limit: 2,
          ),
          PermissionWindow(permission: 'skip', allowed: true),
        ],
      ),
    );

    test('replace the whole map without touching seq', () {
      var s = applyEvent(seeded(['a']), window(2));
      expect(s.seq, Int64(5));
      expect(s.policy.keys, ['request_track', 'skip']);
      s = applyEvent(
        s,
        Event(
          roomId: room,
          policyWindow: PolicyWindow(
            windows: [PermissionWindow(permission: 'request_track')],
          ),
        ),
      );
      expect(s.policy.keys, ['request_track']);
      expect(s.policy['request_track']!.allowed, isFalse);
    });

    test('are ignored before a snapshot and kept across one', () {
      expect(applyEvent(RoomState(roomId: room), window(1)).policy, isEmpty);
      final s = applyEvent(seeded(['a']), window(1));
      final after = applyEvent(s, snapshotEvent(room, 9));
      expect(after.policy['request_track']!.remaining, 1);
    });
  });

  test('the theme comes with the snapshot and follows ThemeChanged', () {
    final theme = ResolvedTheme(skinId: 'minimal');
    var s = applyEvent(
      RoomState(roomId: room),
      Event(
        roomId: room,
        seq: Int64(5),
        snapshot: Snapshot(epoch: 'e1', theme: theme),
      ),
    );
    expect(s.theme, theme);
    final next = ResolvedTheme(skinId: 'neo-gel', fx: ['snow']);
    s = applyEvent(
      s,
      Event(
        roomId: room,
        seq: Int64(6),
        themeChanged: ThemeChanged(theme: next),
      ),
    );
    expect(s.theme, next);
    expect(s.seq, Int64(6));
    s = applyEvent(s, queueEvent(room, 7, []));
    expect(s.theme, next);
  });

  test('allows reads the live quota window, else the fallback', () {
    final room = RoomState(
      roomId: 'r',
      policy: {
        'request_track': PermissionWindow(
          permission: 'request_track',
          allowed: true,
          limited: true,
          remaining: 0,
        ),
        'ban_track': PermissionWindow(permission: 'ban_track', allowed: true),
      },
    );
    expect(room.allows('request_track', fallback: true), isFalse);
    expect(room.allows('ban_track', fallback: false), isTrue);
    expect(room.allows('request_album', fallback: true), isTrue);
  });
}
