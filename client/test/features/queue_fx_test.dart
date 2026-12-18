import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/domain/choreography.dart';
import 'package:kookbox_client/features/room/queue_fx.dart';
import 'package:kookbox_client/fx/fx_cue.dart';
import 'package:kookbox_client/fx/fx_host.dart';
import 'package:kookbox_client/motion/fx_level.dart';
import 'package:kookbox_client/protocol/protocol.dart';

import '../support/fakes.dart';
import 'play_queue_test.dart' show frame, room, seeded, song;
import 'poll_vote_test.dart' show at, ended, pumpFeed, running;

List<FxCue> cues(WidgetTester tester) =>
    tester.state<FxHostState>(find.byType(FxHost)).emitted;

Event requested(int seq, List<QueueEntry> entries, {int at = 1}) => Event(
  roomId: room,
  seq: Int64(seq),
  queueChanged: QueueChanged(
    reason: QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_REQUESTED,
    ops: [for (final (i, e) in entries.indexed) insertOp(at + i, e)],
  ),
);

Event filled(int seq, QueueEntry e) => Event(
  roomId: room,
  seq: Int64(seq),
  queueChanged: QueueChanged(
    reason: QueueChangeReason.QUEUE_CHANGE_REASON_FILLER,
    ops: [insertOp(1, e)],
  ),
);

Future<void> fly(WidgetTester tester) async {
  for (var i = 0; i < 90; i++) {
    await tester.pump(frame);
  }
}

void main() {
  group('freshRequests', () {
    final a = song('a', by: 'u:ana'), b = song('b'), c = song('c', by: 'u:ben');
    QueueView view(List<QueueEntry> q) => QueueView('e1', null, q);

    test('picks live requests that were never shown', () {
      final c1 = choreograph(view([a]), view([a, b, c]));
      expect(freshRequests(c1, {'a'}).map((e) => e.id), ['c']);
      expect(freshRequests(c1, {'a', 'c'}), isEmpty);
    });

    test('an avatar change on a shown request is not fresh', () {
      final restyled = a.deepCopy()..requestedByAvatar = 'mic:pink';
      final c1 = choreograph(view([a, c]), view([restyled, c]));
      expect(freshRequests(c1, {'a', 'c'}), isEmpty);
    });

    test('a queued filler someone requests is fresh, once', () {
      final claimed = song('b', by: 'u:ana');
      final c1 = choreograph(view([a, b]), view([a, claimed]));
      expect(freshRequests(c1, {'a'}).map((e) => e.id), ['b']);
      final voted = claimed.deepCopy()..dedication = 'hi';
      final c2 = choreograph(view([a, claimed]), view([a, voted]));
      expect(freshRequests(c2, {'a', 'b'}), isEmpty);
    });

    test('ignores catch-ups and caps a whole album', () {
      final catchUp = choreograph(view([]), view([a, c]), live: false);
      expect(freshRequests(catchUp, {}), isEmpty);
      final album = [for (var i = 0; i < 8; i++) song('al$i', by: 'u:ana')];
      final c1 = choreograph(view([]), view(album));
      expect(freshRequests(c1, {}), hasLength(3));
    });
  });

  testWidgets('a live request flies a comet to its tile', (tester) async {
    final h = await pumpFeed(tester, seeded([song('a'), song('b')]));
    h.apply([
      requested(2, [song('r1', by: 'u:ana')]),
    ]);
    await fly(tester);
    expect(cues(tester).whereType<Comet>(), hasLength(1));
    expect(cues(tester).whereType<Hearts>(), isEmpty);
  });

  testWidgets('a dedication lands with hearts', (tester) async {
    final h = await pumpFeed(tester, seeded([song('a')]));
    h.apply([
      requested(2, [song('r1', by: 'u:ana')..dedication = 'for Ben']),
    ]);
    await fly(tester);
    expect(cues(tester).whereType<Comet>(), hasLength(1));
    expect(cues(tester).whereType<Hearts>(), hasLength(1));
  });

  testWidgets('fillers, replays and hidden queues fly nothing', (tester) async {
    var h = await pumpFeed(tester, seeded([song('a')]));
    h.apply([filled(2, song('f1'))]);
    h.apply([
      requested(3, [song('r1', by: 'u:ana')]),
    ], replayed: true);
    await fly(tester);
    expect(cues(tester).whereType<Comet>(), isEmpty);

    h = await pumpFeed(tester, seeded([song('a')]), active: false);
    h.apply([
      requested(2, [song('r2', by: 'u:ana')]),
    ]);
    await fly(tester);
    expect(cues(tester).whereType<Comet>(), isEmpty);
  });

  testWidgets('a hidden queue does not celebrate its polls', (tester) async {
    final p = running(skip: ['u:sam', 'u:ben']);
    final h = await pumpFeed(
      tester,
      seeded([song('a', poll: p), song('b')]),
      active: false,
    );
    h.apply([
      at(
        2,
        ended: PollEnded(
          entryId: 'a',
          poll: ended(p, PollOutcome.POLL_OUTCOME_VOTED_OFF),
        ),
      ),
    ]);
    await fly(tester);
    expect(cues(tester), isEmpty);
  });

  testWidgets('fx off keeps comets away', (tester) async {
    final h = await pumpFeed(tester, seeded([song('a')]), fx: FxLevel.off);
    h.apply([
      requested(2, [song('r1', by: 'u:ana')]),
    ]);
    await fly(tester);
    expect(cues(tester), isEmpty);
  });
}
