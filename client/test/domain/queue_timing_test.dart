import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/domain/queue_timing.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/state/room_state.dart';

import '../support/fakes.dart';

const room = 'main';

QueueEntry song(String id, int durationMs) =>
    entry(id)..track.durationMs = durationMs;

RoomState playing({
  bool running = true,
  bool paused = false,
  List<QueueEntry>? queue,
  bool anchored = true,
}) => applyEvent(
  RoomState(roomId: room),
  Event(
    roomId: room,
    seq: Int64(1),
    snapshot: Snapshot(
      epoch: 'e1',
      nowPlaying: song('np', 180000),
      nowPlayingStartsAtStreamPosMs: Int64(0),
      nowPlayingProgress: Progress(
        atStreamPosMs: Int64(0),
        elapsedMs: 30000,
        running: running,
        atUnixMs: Int64(anchored ? 100000 : 0),
      ),
      paused: paused,
      queue:
          queue ??
          [
            song('np', 180000),
            song('a', 60000),
            song('b', 120000),
            song('c', 1),
          ],
    ),
  ),
);

Poll poll({int keep = 0, int skip = 1, PollOutcome? outcome}) => Poll(
  keepUserIds: [for (var i = 0; i < keep; i++) 'k$i'],
  skipUserIds: [for (var i = 0; i < skip; i++) 's$i'],
  outcome: outcome,
);

void main() {
  group('due times', () {
    test('sum the remaining time and the durations ahead', () {
      final due = dueTimes(playing(), 110000);
      expect(due.keys, ['a', 'b', 'c'], reason: 'never the playing duplicate');
      expect(due['a'], 110000 + 140000);
      expect(due['b'], 110000 + 140000 + 60000);
      expect(due['c'], 110000 + 140000 + 180000);
    });

    test('stop after an unknown duration', () {
      final due = dueTimes(
        playing(queue: [song('a', 0), song('b', 1000)]),
        110000,
      );
      expect(due.keys, ['a']);
    });

    test('are unknown while paused, stopped or unanchored', () {
      expect(dueTimes(playing(paused: true), 110000), isEmpty);
      expect(dueTimes(playing(running: false), 110000), isEmpty);
      expect(dueTimes(playing(anchored: false), 110000), isEmpty);
    });
  });

  group('poll forecast', () {
    for (final (name, p, want) in [
      (
        'starter alone',
        poll(),
        'Going: 1 skip, 0 keep. 1 more keep vote saves it',
      ),
      (
        'requester keep ties',
        poll(keep: 1),
        'Staying: 1 keep, 1 skip. 1 more skip vote would vote it off',
      ),
      (
        'well kept',
        poll(keep: 3, skip: 1),
        'Staying: 3 keep, 1 skip. 3 more skip votes would vote it off',
      ),
      (
        'well going',
        poll(keep: 1, skip: 4),
        'Going: 4 skip, 1 keep. 3 more keep votes save it',
      ),
      (
        'voted off',
        poll(keep: 1, skip: 2, outcome: PollOutcome.POLL_OUTCOME_VOTED_OFF),
        'Voted off, 2 to 1',
      ),
      (
        'tied',
        poll(keep: 2, skip: 2, outcome: PollOutcome.POLL_OUTCOME_TIED),
        'Tied 2 all: it stays',
      ),
      (
        'kept',
        poll(keep: 3, skip: 1, outcome: PollOutcome.POLL_OUTCOME_KEPT),
        'Kept, 3 to 1',
      ),
    ]) {
      test(name, () => expect(pollForecast(p), want));
    }
  });

  test('minutes', () {
    expect(formatMinutes(42000), '42s');
    expect(formatMinutes(150000), '2m');
  });
}
