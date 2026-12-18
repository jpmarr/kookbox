import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/domain/choreography.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/state/room_state.dart';

import '../support/fakes.dart';

const room = 'main';

QueueEntry song(String id, {int durationMs = 200000, String by = ''}) =>
    entry(id, by: by)..track.durationMs = durationMs;

class Room {
  Room(List<String> queue, {int at = 1000}) {
    state = applyEvent(
      RoomState(roomId: room),
      Event(
        roomId: room,
        seq: Int64(seq),
        atUnixMs: Int64(at),
        snapshot: Snapshot(
          epoch: 'e1',
          nowPlaying: song('np'),
          nowPlayingStartsAtStreamPosMs: Int64(0),
          nowPlayingProgress: Progress(
            atStreamPosMs: Int64(0),
            running: true,
            atUnixMs: Int64(at),
          ),
          queue: [for (final id in queue) song(id)],
        ),
      ),
    );
  }

  late RoomState state;
  int seq = 1;

  void apply(Event e) => state = applyEvent(state, e);

  void promote(
    String id, {
    required int at,
    QueueChangeReason reason =
        QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_PLAYING_CHANGED,
    String by = '',
    String byName = '',
    int? elapsed,
  }) {
    final next = state.queue.firstWhere((e) => e.id == id);
    apply(
      Event(
        roomId: room,
        seq: Int64(++seq),
        atUnixMs: Int64(at),
        trackChanged: TrackChanged(
          entry: next,
          startsAtStreamPosMs: Int64(at),
          previous: TrackEnding(
            entryId: state.nowPlaying!.id,
            reason: reason,
            byUserId: by,
            byName: byName,
            elapsedMs: elapsed,
          ),
        ),
      ),
    );
    progress(id, at: at, elapsed: 0);
    apply(queueEvent(room, ++seq, [removeOp(id)]));
  }

  void progress(
    String id, {
    required int at,
    int elapsed = 0,
    bool running = true,
  }) => apply(
    Event(
      roomId: room,
      atUnixMs: Int64(at),
      progressChanged: ProgressChanged(
        entryId: id,
        progress: Progress(
          atStreamPosMs: Int64(at),
          elapsedMs: elapsed,
          running: running,
          atUnixMs: Int64(at),
        ),
      ),
    ),
  );
}

void main() {
  test('elapsed time runs from the anchored progress point', () {
    final r = Room(['a']);
    expect(elapsedAt(r.state, 1000), 0);
    expect(elapsedAt(r.state, 61000), 60000);
    expect(elapsedAt(r.state, 999999), 200000, reason: 'clamped to duration');
    r.progress('np', at: 70000, elapsed: 65000, running: false);
    expect(elapsedAt(r.state, 90000), 65000);
    expect(progressRunning(r.state), isFalse);
  });

  test('a progress point without a server time leaves elapsed unknown', () {
    final s = applyEvent(
      RoomState(roomId: room),
      snapshotEvent(room, 1, now: song('np')),
    );
    expect(elapsedAt(s, 5000), isNull);
  });

  test('a track that plays out is recorded as played with its time', () {
    final r = Room(['a', 'b']);
    r.promote('a', at: 181000, elapsed: 180000);
    final p = r.state.played.single;
    expect(p.entry.id, 'np');
    expect(p.elapsedMs, 180000);
    expect(p.ending, Ending.played);
    expect(QueueView.of(r.state).history.map((e) => e.id), ['np']);
  });

  test('the server says who skipped, voted off, banned or failed a track', () {
    final r = Room(['a', 'b', 'c', 'd']);
    r.promote(
      'a',
      at: 121000,
      reason: QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_SKIPPED,
      by: 'u_7f3',
      byName: 'Sam',
      elapsed: 120000,
    );
    r.promote(
      'b',
      at: 151000,
      reason: QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_VOTED,
      by: 'u_kim',
    );
    var [first, second] = r.state.played;
    expect(first.ending, Ending.skipped);
    expect((first.byUserId, first.byName), ('u_7f3', 'Sam'));
    expect(first.elapsedMs, 120000);
    expect(second.entry.id, 'a');
    expect(second.ending, Ending.votedOff);
    expect(second.elapsedMs, isNull, reason: 'unknown, never estimated');

    r.promote(
      'c',
      at: 160000,
      reason: QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_BANNED,
    );
    r.promote(
      'd',
      at: 170000,
      reason: QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_ERRORED,
    );
    [first, second] = r.state.played;
    expect((first.ending, second.ending), (Ending.banned, Ending.failed));
  });

  test('only the last two played entries are kept', () {
    final r = Room(['a', 'b', 'c']);
    r.promote('a', at: 2000);
    r.promote('b', at: 3000);
    r.promote('c', at: 4000);
    expect(r.state.played.map((p) => p.entry.id), ['a', 'b']);
  });

  test('a change without an ending for the playing entry records nothing', () {
    final r = Room(['a', 'b']);
    r.apply(
      Event(
        roomId: room,
        seq: Int64(++r.seq),
        trackChanged: TrackChanged(entry: song('a')),
      ),
    );
    r.apply(
      Event(
        roomId: room,
        seq: Int64(++r.seq),
        trackChanged: TrackChanged(
          entry: song('b'),
          previous: TrackEnding(entryId: 'someone-else'),
        ),
      ),
    );
    expect(r.state.played, isEmpty);
  });

  test('going idle after a skip keeps how it ended', () {
    final r = Room([]);
    r.apply(
      Event(
        roomId: room,
        seq: Int64(++r.seq),
        trackChanged: TrackChanged(
          previous: TrackEnding(
            entryId: 'np',
            reason: QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_SKIPPED,
            byUserId: 'u:me',
          ),
        ),
      ),
    );
    expect(r.state.nowPlaying, isNull);
    expect(r.state.played.single.ending, Ending.skipped);
  });

  test('a same-epoch snapshot keeps history; a new epoch clears it', () {
    final r = Room(['a', 'b']);
    r.promote('a', at: 2000);
    r.apply(snapshotEvent(room, 20, now: song('a'), queue: [song('b')]));
    expect(r.state.played.map((p) => p.entry.id), ['np']);
    r.apply(snapshotEvent(room, 21, epoch: 'e2', now: song('a')));
    expect(r.state.played, isEmpty);
  });

  test('the listener rating follows the playing track', () {
    final r = Room(['a', 'b']);
    expect(r.state.myRating, isNull);
    r.apply(
      Event(
        roomId: room,
        seq: Int64(++r.seq),
        trackChanged: TrackChanged(entry: song('a'), myRating: 2),
      ),
    );
    expect(r.state.myRating, 2);
    r.apply(
      Event(
        roomId: room,
        seq: Int64(++r.seq),
        trackChanged: TrackChanged(entry: song('b')),
      ),
    );
    expect(r.state.myRating, isNull);
  });
}
