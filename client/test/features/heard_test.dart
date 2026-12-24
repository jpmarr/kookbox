import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/features/display/heard.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/state/room_state.dart';

import '../support/fakes.dart';

const room = 'main';

QueueEntry song(String id, {int durationMs = 60000}) =>
    entry(id)..track.durationMs = durationMs;

class Script {
  Script(Event snapshot)
    : state = applyEvent(RoomState(roomId: room), snapshot);

  RoomState state;
  int seq = 1;

  void track(QueueEntry? e, int? at) => _apply(
    TrackChanged(entry: e, startsAtStreamPosMs: at == null ? null : Int64(at)),
  );

  void progress(String id, int at, int elapsed, {bool running = true}) =>
      _apply(
        ProgressChanged(
          entryId: id,
          progress: Progress(
            atStreamPosMs: Int64(at),
            elapsedMs: elapsed,
            running: running,
          ),
        ),
      );

  void _apply(Object body) {
    final ev = Event(
      roomId: room,
      seq: body is ProgressChanged ? null : Int64(++seq),
    );
    switch (body) {
      case TrackChanged t:
        ev.trackChanged = t;
      case ProgressChanged p:
        ev.progressChanged = p;
    }
    state = applyEvent(state, ev);
  }

  (String?, int?) at(int? heard) {
    final h = heardAt(state, heard);
    return (h.entry?.id, h.elapsedMs);
  }
}

Event snap({QueueEntry? now, int? startsAt, Progress? progress}) => Event(
  roomId: room,
  seq: Int64(1),
  snapshot: Snapshot(
    epoch: 'e1',
    nowPlaying: now,
    nowPlayingStartsAtStreamPosMs: startsAt == null ? null : Int64(startsAt),
    nowPlayingProgress: progress,
  ),
);

void main() {
  test('the flip waits until the new track is heard', () {
    final s = Script(snap(now: song('a'), startsAt: 1000));
    s.track(song('b'), 61000);
    expect(s.state.nowPlaying!.id, 'b');
    expect(s.at(60000), ('a', 59000));
    expect(s.at(61000), ('b', 0));
    expect(s.at(62500), ('b', 1500));
  });

  test('without a heard position it shows the room now playing', () {
    final s = Script(snap(now: song('a'), startsAt: 1000));
    s.track(song('b'), 61000);
    expect(s.at(null), ('b', null));
  });

  test('pauses and stalls stop the clock', () {
    final s = Script(snap(now: song('a'), startsAt: 0));
    s
      ..progress('a', 10000, 10000, running: false)
      ..progress('a', 40000, 10000)
      ..progress('a', 45000, 15000, running: false)
      ..progress('a', 47000, 15000)
      ..progress('zzz', 48000, 1);
    expect(s.at(25000), ('a', 10000));
    expect(s.at(42000), ('a', 12000));
    expect(s.at(46000), ('a', 15000));
    expect(s.at(50000), ('a', 18000));
  });

  test('a snapshot carries progress across earlier pauses', () {
    final s = Script(
      snap(
        now: song('a'),
        startsAt: 0,
        progress: Progress(
          atStreamPosMs: Int64(40000),
          elapsedMs: 10000,
          running: true,
        ),
      ),
    );
    expect(s.at(45000), ('a', 15000));
  });

  test('just after joining, an unheard track shows from its start', () {
    final s = Script(snap(now: song('b'), startsAt: 61000));
    expect(s.at(60000), ('b', 0));
  });

  test('rapid skips keep every unheard track in order', () {
    final s = Script(snap(now: song('a'), startsAt: 0));
    s
      ..track(song('b'), 1000)
      ..track(song('c'), 1500)
      ..track(song('d'), 2000);
    expect(s.at(900), ('a', 900));
    expect(s.at(1200), ('b', 200));
    expect(s.at(1700), ('c', 200));
    expect(s.at(2100), ('d', 100));
  });

  test('idle shows once the stream is heard going idle', () {
    final s = Script(snap(now: song('a', durationMs: 5000), startsAt: 0));
    s.track(null, 5000);
    expect(s.state.nowPlaying, isNull);
    expect(s.at(4000), ('a', 4000));
    expect(s.at(5000), (null, null));
  });

  test('a track skipped while paused goes idle where it ended', () {
    final s = Script(snap(now: song('a'), startsAt: 0));
    s
      ..progress('a', 10000, 10000, running: false)
      ..track(null, 12000);
    expect(s.at(11000), ('a', 10000));
    expect(s.at(30000), (null, null));
  });

  test('an idle room stays idle until its first track is heard', () {
    final s = Script(snap());
    s.track(song('a'), 10000);
    expect(s.at(9000), (null, null));
    expect(s.at(10500), ('a', 500));
  });

  test('heard before the oldest idle point is idle', () {
    final s = Script(snap(now: song('a'), startsAt: 0));
    s.track(null, 10000);
    for (var i = 1; i <= 8; i++) {
      s.track(null, 10000 + i * 20000);
    }
    s.track(song('b'), 200000);
    expect(s.state.timeline.first.entry, isNull);
    expect(s.at(1000), (null, null));
  });

  test('a resync snapshot keeps the start of a missed track', () {
    final s = Script(snap(now: song('a'), startsAt: 0));
    s.state = applyEvent(
      s.state,
      Event(
        roomId: room,
        seq: Int64(40),
        snapshot: Snapshot(
          epoch: 'e1',
          nowPlaying: song('b'),
          nowPlayingStartsAtStreamPosMs: Int64(20000),
          nowPlayingProgress: Progress(
            atStreamPosMs: Int64(30000),
            elapsedMs: 10000,
          ),
        ),
      ),
    );
    expect(s.at(19000), ('a', 19000));
    expect(s.at(29000), ('b', 9000));
    expect(s.at(40000), ('b', 10000));
  });

  test('progress clamps to the duration; zero duration is unbounded', () {
    final s = Script(snap(now: song('a', durationMs: 5000), startsAt: 0));
    expect(s.at(9000), ('a', 5000));
    final u = Script(snap(now: song('u', durationMs: 0), startsAt: 0));
    expect(u.at(9000), ('u', 9000));
  });

  test('a track off the stream falls back to now playing', () {
    final s = Script(snap(now: song('a'), startsAt: 0));
    s.track(song('b'), null);
    expect(s.state.timeline, isEmpty);
    expect(s.at(1000), ('b', null));
  });

  test('history is pruned by stream position', () {
    final s = Script(snap(now: song('a'), startsAt: 0));
    for (var i = 1; i <= 50; i++) {
      s.track(song('t$i'), i * 10000);
    }
    expect(s.state.timeline.first.atStreamPosMs, 500000 - timelineHistoryMs);
    expect(s.state.timeline, hasLength(7));
  });

  test('a new room epoch drops all history', () {
    final s = Script(snap(now: song('a'), startsAt: 1000));
    s.state = applyEvent(
      s.state,
      Event(
        roomId: room,
        seq: Int64(50),
        snapshot: Snapshot(
          epoch: 'e2',
          nowPlaying: song('z'),
          nowPlayingStartsAtStreamPosMs: Int64(1500),
        ),
      ),
    );
    expect([for (final p in s.state.timeline) p.entry!.id], ['z']);
    expect(s.at(1200), ('z', 0));
  });

  test('a resync snapshot keeps the pauses it already knew', () {
    final s = Script(snap(now: song('a'), startsAt: 0));
    s
      ..progress('a', 10000, 10000, running: false)
      ..progress('a', 40000, 10000);
    s.state = applyEvent(
      s.state,
      Event(
        roomId: room,
        seq: Int64(60),
        snapshot: Snapshot(
          epoch: 'e1',
          nowPlaying: song('a'),
          nowPlayingStartsAtStreamPosMs: Int64(0),
          nowPlayingProgress: Progress(
            atStreamPosMs: Int64(40000),
            elapsedMs: 10000,
            running: true,
          ),
        ),
      ),
    );
    expect(s.at(39000), ('a', 10000));
    expect(s.at(45000), ('a', 15000));
  });

  test('elapsed never runs past a later point for the same track', () {
    final s = Script(
      snap(
        now: song('b'),
        startsAt: 20000,
        progress: Progress(atStreamPosMs: Int64(30000), elapsedMs: 4000),
      ),
    );
    expect(s.at(29000), ('b', 4000));
  });

  test('progress before the first snapshot is ignored', () {
    final empty = RoomState(roomId: room);
    final s = applyEvent(
      empty,
      Event(
        roomId: room,
        progressChanged: ProgressChanged(
          entryId: 'a',
          progress: Progress(atStreamPosMs: Int64(1)),
        ),
      ),
    );
    expect(s.timeline, isEmpty);
  });

  test('only a running track or an unheard point keeps the clock moving', () {
    final s = Script(snap(now: song('a'), startsAt: 0));
    expect(heardAt(s.state, 1000).moving, isTrue);
    s.progress('a', 2000, 2000, running: false);
    expect(heardAt(s.state, 1000).moving, isTrue);
    expect(heardAt(s.state, 3000).moving, isFalse);
    s.track(null, 2500);
    expect(heardAt(s.state, 3000).moving, isFalse);
    s.track(song('b'), 9000);
    expect(heardAt(s.state, 3000).moving, isTrue);
  });

  test('the clock stops with no duration or once the duration is reached', () {
    final u = Script(snap(now: song('u', durationMs: 0), startsAt: 0));
    expect(heardAt(u.state, 1000).moving, isFalse);
    final s = Script(snap(now: song('a', durationMs: 5000), startsAt: 0));
    expect(heardAt(s.state, 4000).moving, isTrue);
    expect(heardAt(s.state, 6000).moving, isFalse);
    s.track(song('b'), 9000);
    expect(heardAt(s.state, 6000).moving, isTrue);
  });

  test('re-sent progress neither piles up nor rewinds', () {
    final s = Script(snap(now: song('a'), startsAt: 0));
    s.progress('a', 10000, 10000, running: false);
    for (var i = 0; i < 5; i++) {
      s.progress('a', 10000, 10000, running: false);
    }
    expect(s.state.timeline, hasLength(2));
    s
      ..track(song('b'), 20000)
      ..progress('a', 10000, 10000, running: false);
    expect(s.state.timeline.last.entry!.id, 'b');
  });

  test('a resync keeps history whose track start was pruned', () {
    final s = Script(snap(now: song('a', durationMs: 600000), startsAt: 0));
    s
      ..progress('a', 10000, 10000, running: false)
      ..progress('a', 20000, 10000)
      ..progress('a', 90000, 80000, running: false);
    expect(s.state.timeline.first.atStreamPosMs, 20000);
    expect(s.at(89000), ('a', 79000));
    s.state = applyEvent(
      s.state,
      Event(
        roomId: room,
        seq: Int64(70),
        snapshot: Snapshot(
          epoch: 'e1',
          nowPlaying: song('a', durationMs: 600000),
          nowPlayingStartsAtStreamPosMs: Int64(0),
          nowPlayingProgress: Progress(
            atStreamPosMs: Int64(90000),
            elapsedMs: 80000,
          ),
        ),
      ),
    );
    expect(s.at(89000), ('a', 79000));
  });

  test('elapsed is bounded below by a later point after a missed resume', () {
    final s = Script(snap(now: song('a'), startsAt: 0));
    s
      ..progress('a', 10000, 10000, running: false)
      ..progress('a', 60000, 30000, running: false);
    expect(s.at(30000), ('a', 10000));
    expect(s.at(59000), ('a', 29000));
  });

  test('an idle resync keeps a known idle boundary', () {
    final s = Script(snap(now: song('a'), startsAt: 0));
    s.track(null, 50000);
    s.state = applyEvent(
      s.state,
      Event(
        roomId: room,
        seq: Int64(80),
        snapshot: Snapshot(epoch: 'e1'),
      ),
    );
    expect(s.at(49000), ('a', 49000));
    expect(s.at(50000), (null, null));
  });

  Event idleSnap({
    int at = 0,
    String after = '',
    Progress? last,
    QueueEntry? entry,
    TrackEnding? ending,
  }) => Event(
    roomId: room,
    seq: Int64(80),
    snapshot: Snapshot(
      epoch: 'e1',
      idle: after.isEmpty && ending == null
          ? null
          : IdleBoundary(
              atStreamPosMs: Int64(at),
              ending: ending ?? TrackEnding(entryId: after),
              entry: entry,
              progress: last,
            ),
    ),
  );

  test('an idle resync that missed going idle keeps the heard track', () {
    final s = Script(snap(now: song('a'), startsAt: 0));
    s.state = applyEvent(s.state, idleSnap(at: 50000, after: 'a'));
    expect(s.at(49000), ('a', 49000));
    expect(s.at(50000), (null, null));
  });

  test('an idle resync that missed a whole track goes idle at once', () {
    final s = Script(snap(now: song('a'), startsAt: 0));
    s.state = applyEvent(s.state, idleSnap(at: 50000, after: 'b'));
    expect(s.at(49000), (null, null));
  });

  test('an idle resync without a position goes idle at once', () {
    final s = Script(snap(now: song('a'), startsAt: 0));
    s.state = applyEvent(s.state, idleSnap(at: 50000));
    expect(s.at(49000), (null, null));
  });

  test('progress replayed on a resume lands before the next track', () {
    final s = Script(snap(now: song('a'), startsAt: 0));
    s
      ..progress('a', 5000, 5000, running: false)
      ..progress('a', 8000, 5000)
      ..track(song('b'), 20000)
      ..progress('b', 20000, 0);
    expect(s.at(7000), ('a', 5000));
    expect(s.at(10000), ('a', 7000));
    expect(s.at(21000), ('b', 1000));
  });

  test('an idle resync keeps the last progress of the heard track', () {
    final s = Script(snap(now: song('a'), startsAt: 0));
    s.state = applyEvent(
      s.state,
      idleSnap(
        at: 20000,
        after: 'a',
        last: Progress(
          atStreamPosMs: Int64(20000),
          elapsedMs: 5000,
          running: false,
        ),
      ),
    );
    expect(s.at(19000), ('a', 5000));
  });

  test('an idle resync keeps earlier tracks behind the heard one', () {
    final s = Script(snap(now: song('x'), startsAt: 0));
    s._apply(
      TrackChanged(
        entry: song('a'),
        startsAtStreamPosMs: Int64(30000),
        previous: TrackEnding(entryId: 'x'),
      ),
    );
    s.state = applyEvent(s.state, idleSnap(at: 50000, after: 'a'));
    final view = heardView(s.state, heardAt(s.state, 40000).entry);
    expect(view.nowPlaying?.id, 'a');
    expect(view.history.map((e) => e.id), ['x']);
    expect(view.queue, isEmpty);
  });

  test('an idle resync retires the track as the server says it left', () {
    final s = Script(snap(now: song('a'), startsAt: 0));
    final cleared = song('a')..track.title = 'final';
    s.state = applyEvent(
      s.state,
      idleSnap(
        at: 50000,
        entry: cleared,
        ending: TrackEnding(
          entryId: 'a',
          reason: QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_SKIPPED,
          byName: 'Sam',
          elapsedMs: 12000,
        ),
      ),
    );
    final p = s.state.played.single;
    expect(p.entry.track.title, 'final');
    expect((p.ending, p.byName, p.elapsedMs), (Ending.skipped, 'Sam', 12000));
    expect(heardAt(s.state, 40000).entry?.track.title, 'final');
  });

  test('speakers that lag the stream are heard that far behind', () {
    RoomState lagging(int latencyMs) => applyEvent(
      RoomState(roomId: room),
      snap(
        now: song('a'),
        startsAt: 1000,
        progress: Progress(
          atStreamPosMs: Int64(11000),
          elapsedMs: 10000,
          running: true,
          atUnixMs: Int64(500000),
        ),
      )..snapshot.outputLatencyMs = latencyMs,
    );
    expect(speakersPosMs(lagging(4000), 502000), 9000);
    expect(speakersPosMs(lagging(4000), null), isNull);
    expect(speakersPosMs(lagging(0), 502000), isNull);

    final s = Script(snap())..state = lagging(4000);
    s.track(song('b'), 61000);
    expect(s.state.outputLatencyMs, 4000);
    expect(s.at(speakersPosMs(s.state, 551000)), ('a', 57000));
    expect(s.at(speakersPosMs(s.state, 555000)), ('b', 1000));
  });
}
