import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/features/room/play_queue.dart';
import 'package:kookbox_client/fx/fx_cue.dart';
import 'package:kookbox_client/fx/fx_host.dart';
import 'package:kookbox_client/motion/fx_level.dart';
import 'package:kookbox_client/motion/queue_choreographer.dart';
import 'package:kookbox_client/net/room_connection.dart';
import 'package:kookbox_client/domain/choreography.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/skin/neo_gel/poll_pie.dart';
import 'package:kookbox_client/skin/skin.dart';
import 'package:kookbox_client/state/room_state.dart';
import 'package:material_ui/material_ui.dart';

import '../support/skinned.dart';
import 'play_queue_test.dart' show frame, room, seeded, self, settle, song;

/// Feeds every reduced state, like the room page, and rebuilds once per call.
class FeedHost extends StatefulWidget {
  const FeedHost({
    super.key,
    required this.initial,
    this.canVote = true,
    this.active = true,
  });

  final RoomState initial;
  final bool canVote, active;

  @override
  State<FeedHost> createState() => FeedHostState();
}

class FeedHostState extends State<FeedHost> {
  late var view = RoomView(LinkStatus.live, widget.initial, serverOffsetMs: 0);
  late final choreographer = QueueChoreographer(QueueView.of(widget.initial));
  final sent = <Command>[];
  Error? fail;
  int now = 100000;

  RoomState get state => view.room;

  void apply(List<Event> events, {bool replayed = false}) {
    for (final e in events) {
      final next = RoomView(
        LinkStatus.live,
        applyEvent(view.room, e),
        serverOffsetMs: 0,
        replayed: replayed,
      );
      choreographer.push(QueueView.of(next.room), live: liveStep(view, next));
      view = next;
    }
    setState(() {});
  }

  Future<Result> send(Command c) async {
    sent.add(c);
    if (fail case final f?) throw CommandError(f);
    return Result();
  }

  @override
  void dispose() {
    choreographer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PlayQueue(
    view: view,
    choreographer: choreographer,
    send: send,
    onFind: (_) {},
    self: self,
    canSkip: true,
    canVote: widget.canVote,
    clock: () => now,
    active: widget.active,
  );
}

Future<FeedHostState> pumpFeed(
  WidgetTester tester,
  RoomState state, {
  FxLevel fx = FxLevel.full,
  bool reduced = false,
  bool active = true,
}) async {
  final key = GlobalKey<FeedHostState>();
  await pumpSkinned(
    tester,
    FeedHost(key: key, initial: state, active: active),
    fx: fx,
    reduced: reduced,
  );
  await tester.pump(frame);
  return key.currentState!;
}

Poll running({
  List<String> keep = const [],
  List<String> skip = const ['u:sam'],
  int endsAt = 120000,
}) => Poll(
  startedByUserId: skip.first,
  keepUserIds: keep,
  skipUserIds: skip,
  endsAtUnixMs: Int64(endsAt),
  durationMs: 30000,
);

Event at(int seq, {PollStarted? started, PollEnded? ended, QueueChanged? q}) =>
    Event(
      roomId: room,
      seq: Int64(seq),
      pollStarted: started,
      pollEnded: ended,
      queueChanged: q,
    );

Event cancelledAt(int seq, String id) => Event(
  roomId: room,
  seq: Int64(seq),
  pollCancelled: PollCancelled(entryId: id),
);

Event voteAt(int seq, String id, String user, VoteChoice c) => Event(
  roomId: room,
  seq: Int64(seq),
  pollVote: PollVote(entryId: id, userId: user, choice: c),
);

Poll ended(Poll p, PollOutcome o) => p.deepCopy()..outcome = o;

final bursts = find.byWidgetPredicate(
  (w) =>
      w.key is ValueKey<String> &&
      (w.key! as ValueKey<String>).value.startsWith('burst-'),
);

final pie = find.byKey(const Key('poll-pie'));

List<FxCue> cues(WidgetTester tester) =>
    tester.state<FxHostState>(find.byType(FxHost)).emitted;

int winBursts(WidgetTester tester) => cues(tester).whereType<WinBurst>().length;

void main() {
  testWidgets('a live poll grows in with buttons that vote', (tester) async {
    final h = await pumpFeed(tester, seeded([song('a'), song('b')]));
    expect(pie, findsNothing);
    h.apply([
      at(
        2,
        started: PollStarted(entryId: 'a', poll: running()),
      ),
    ]);
    for (var i = 0; i < 3; i++) {
      await tester.pump(frame);
    }
    expect(pie, findsOneWidget, reason: 'growing in');
    await settle(tester);
    expect(find.byKey(const Key('poll-status')), findsOneWidget);
    expect(find.textContaining('20s · Going: 1 skip, 0 keep'), findsOneWidget);
    await tester.tap(find.byKey(const Key('vote-keep')));
    await tester.pump();
    expect(h.sent.single.vote.choice, VoteChoice.VOTE_CHOICE_KEEP);
    expect(find.text('You voted keep'), findsOneWidget);
    expect(find.byKey(const Key('vote-keep')), findsNothing);

    h.apply([voteAt(3, 'a', self, VoteChoice.VOTE_CHOICE_KEEP)]);
    await settle(tester);
    expect(find.text('You voted keep'), findsOneWidget);
  });

  testWidgets('a refused vote clears the pending state and says why', (
    tester,
  ) async {
    final h = await pumpFeed(tester, seeded([song('a', poll: running())]));
    h.fail = Error(code: ErrorCode.ERROR_CODE_CONFLICT, detail: 'finished');
    await tester.tap(find.byKey(const Key('vote-skip')));
    await tester.pump();
    await tester.pump();
    expect(find.text('You voted skip'), findsNothing);
    expect(find.byKey(const Key('vote-skip')), findsOneWidget);
    expect(find.textContaining('finished'), findsOneWidget);
  });

  testWidgets('a kept poll shrinks away and leaves the vote-failed badge', (
    tester,
  ) async {
    final p = running(keep: ['u:ana', 'u:ben']);
    final h = await pumpFeed(tester, seeded([song('a', poll: p)]));
    expect(pie, findsOneWidget);
    h.apply([
      at(
        2,
        ended: PollEnded(
          entryId: 'a',
          poll: ended(p, PollOutcome.POLL_OUTCOME_KEPT),
        ),
      ),
    ]);
    await tester.pump(frame);
    expect(pie, findsOneWidget, reason: 'still shrinking');
    await settle(tester);
    expect(pie, findsNothing);
    expect(find.byKey(const Key('tile-vote-failed')), findsOneWidget);
    expect(winBursts(tester), 0);
    expect(cues(tester).whereType<Confetti>(), hasLength(1));
  });

  testWidgets('a cancelled poll shrinks away without a badge', (tester) async {
    final h = await pumpFeed(tester, seeded([song('a', poll: running())]));
    h.apply([cancelledAt(2, 'a')]);
    await tester.pump(frame);
    expect(pie, findsOneWidget);
    await settle(tester);
    expect(pie, findsNothing);
    expect(find.byKey(const Key('tile-vote-failed')), findsNothing);
  });

  testWidgets('a snapshot of a finished poll shows the badge at once', (
    tester,
  ) async {
    final p = ended(running(), PollOutcome.POLL_OUTCOME_TIED);
    await pumpFeed(tester, seeded([song('a', poll: p)]));
    expect(pie, findsNothing);
    expect(find.byKey(const Key('tile-vote-failed')), findsOneWidget);
  });

  testWidgets(
    'a win and its removal in one frame still burst, once, and collapse',
    (tester) async {
      final p = running(skip: ['u:sam', 'u:ben']);
      final h = await pumpFeed(tester, seeded([song('a', poll: p), song('b')]));
      h.apply([
        at(
          2,
          ended: PollEnded(
            entryId: 'a',
            poll: ended(p, PollOutcome.POLL_OUTCOME_VOTED_OFF),
          ),
        ),
        at(
          3,
          q: QueueChanged(
            reason: QueueChangeReason.QUEUE_CHANGE_REASON_UPCOMING_TRACK_VOTED,
            ops: [QueueOp(remove: QueueRemove(entryId: 'a'))],
          ),
        ),
      ]);
      await tester.pump(frame);
      await tester.pump(frame);
      expect(winBursts(tester), 1);
      await settle(tester);
      expect(winBursts(tester), 1);
      expect(find.text('Song a'), findsNothing);
    },
  );

  testWidgets('the playing entry voted off bursts at its pie', (tester) async {
    final p = running(skip: ['u:sam']);
    final np = song('np', by: 'u:ana')..poll = p;
    final h = await pumpFeed(tester, seeded([song('a')], now: np));
    expect(pie, findsWidgets);
    h.apply([
      at(
        2,
        ended: PollEnded(
          entryId: 'np',
          poll: ended(p, PollOutcome.POLL_OUTCOME_VOTED_OFF),
        ),
      ),
    ]);
    await tester.pump(frame);
    await tester.pump(frame);
    expect(winBursts(tester), 1);
  });

  testWidgets('reduced motion and fx off never burst', (tester) async {
    final p = running(skip: ['u:sam', 'u:ben']);
    final h = await pumpFeed(
      tester,
      seeded([song('a', poll: p)]),
      fx: FxLevel.off,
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
    await tester.pump(frame);
    await tester.pump(frame);
    expect(
      find.descendant(of: bursts, matching: find.byType(CustomPaint)),
      findsNothing,
    );
    await settle(tester);
    expect(bursts, findsNothing);
  });

  testWidgets('swiping left starts a skip vote; a vertical drag does not', (
    tester,
  ) async {
    final h = await pumpFeed(tester, seeded([song('a'), song('b')]));
    await tester.drag(find.text('Song b'), const Offset(0, -200));
    await settle(tester);
    expect(h.sent, isEmpty);
    await tester.drag(find.text('Song b'), const Offset(30, -120));
    await settle(tester);
    expect(h.sent, isEmpty, reason: 'leans vertical');
    await tester.drag(find.text('Song a'), const Offset(-400, 0));
    await settle(tester);
    expect(h.sent.single.vote.entryId, 'a');
    expect(h.sent.single.vote.choice, VoteChoice.VOTE_CHOICE_SKIP);
  });

  testWidgets('a short swipe springs back without voting', (tester) async {
    final h = await pumpFeed(tester, seeded([song('a', poll: running())]));
    await tester.drag(find.text('Song a'), const Offset(60, 0));
    await settle(tester);
    expect(h.sent, isEmpty);
    await tester.drag(find.text('Song a'), const Offset(400, 0));
    await settle(tester);
    expect(h.sent.single.vote.choice, VoteChoice.VOTE_CHOICE_KEEP);
  });

  testWidgets('a long press still opens the menu', (tester) async {
    await pumpFeed(tester, seeded([song('a')]));
    await tester.longPress(find.text('Song a'));
    await settle(tester);
    expect(find.byKey(const Key('menu-voteSkip')), findsOneWidget);
  });

  testWidgets('two polled tiles grow without overlapping', (tester) async {
    final h = await pumpFeed(tester, seeded([song('a'), song('b'), song('c')]));
    h.apply([
      at(
        2,
        started: PollStarted(entryId: 'a', poll: running()),
      ),
      at(
        3,
        started: PollStarted(
          entryId: 'b',
          poll: running(skip: ['u:ben']),
        ),
      ),
    ]);
    await settle(tester);
    final rects = [
      for (final id in ['a', 'b', 'c'])
        tester.getRect(find.byKey(ValueKey('tile-$id'))),
    ];
    for (var i = 0; i + 1 < rects.length; i++) {
      expect(rects[i].bottom, lessThanOrEqualTo(rects[i + 1].top + .5));
    }
    expect(find.byKey(const Key('poll-status')), findsNWidgets(2));
    expect(rects[0].height, greaterThan(rects[2].height));
  });

  testWidgets('a new vote joins the same pie', (tester) async {
    final h = await pumpFeed(tester, seeded([song('a', poll: running())]));
    await settle(tester);
    final before = tester.state(pie);
    h.apply([voteAt(2, 'a', 'u:ana', VoteChoice.VOTE_CHOICE_KEEP)]);
    await settle(tester);
    expect(tester.state(pie), same(before));
    expect(pie, findsOneWidget);
    expect(tester.getSemantics(pie).label, contains('1 to skip, 1 to keep'));
  });

  test('pollSemantics reads the forecast', () {
    expect(
      pollSemantics(
        const PollData(
          keep: ['a'],
          skip: ['b', 'c'],
          remaining: AlwaysStoppedAnimation(.5),
        ),
      ),
      'Skip vote: 2 to skip, 1 to keep, will be voted off',
    );
  });

  testWidgets('a playing win and its track change in one frame still burst', (
    tester,
  ) async {
    final p = running(skip: ['u:sam']);
    final np = song('np', by: 'u:ana')..poll = p;
    final h = await pumpFeed(tester, seeded([song('a')], now: np));
    h.apply([
      at(
        2,
        ended: PollEnded(
          entryId: 'np',
          poll: ended(p, PollOutcome.POLL_OUTCOME_VOTED_OFF),
        ),
      ),
      Event(
        roomId: room,
        seq: Int64(3),
        trackChanged: TrackChanged(entry: h.state.queue.first),
      ),
    ]);
    await tester.pump(frame);
    await tester.pump(frame);
    expect(winBursts(tester), 1);
  });

  testWidgets('replayed poll endings never burst', (tester) async {
    final p = running(skip: ['u:sam', 'u:ben']);
    final h = await pumpFeed(tester, seeded([song('a', poll: p)]));
    h.apply([
      at(
        2,
        ended: PollEnded(
          entryId: 'a',
          poll: ended(p, PollOutcome.POLL_OUTCOME_VOTED_OFF),
        ),
      ),
    ], replayed: true);
    await tester.pump(frame);
    await tester.pump(frame);
    expect(winBursts(tester), 0);
    expect(bursts, findsNothing);
  });

  testWidgets('a cancellation keeps shrinking across rebuilds', (tester) async {
    final h = await pumpFeed(tester, seeded([song('a', poll: running())]));
    h.apply([cancelledAt(2, 'a')]);
    for (var i = 0; i < 6; i++) {
      await tester.pump(frame);
    }
    expect(pie, findsOneWidget, reason: 'mid-shrink');
    await settle(tester);
    expect(pie, findsNothing);
  });

  testWidgets('dragging out and back does not vote', (tester) async {
    final h = await pumpFeed(tester, seeded([song('a')]));
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Song a')),
    );
    await gesture.moveBy(const Offset(40, 0));
    await gesture.moveBy(const Offset(300, 0));
    await gesture.moveBy(const Offset(-300, 0));
    await gesture.up();
    await settle(tester);
    expect(h.sent, isEmpty);
  });

  testWidgets('a cancelled pointer never votes', (tester) async {
    final h = await pumpFeed(tester, seeded([song('a')]));
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Song a')),
    );
    await gesture.moveBy(const Offset(-40, 0));
    await gesture.moveBy(const Offset(-400, 0));
    await gesture.cancel();
    await settle(tester);
    expect(h.sent, isEmpty);
  });

  testWidgets('a pending start blocks a second start', (tester) async {
    final h = await pumpFeed(tester, seeded([song('a')]));
    await tester.drag(find.text('Song a'), const Offset(-400, 0));
    await settle(tester);
    expect(h.sent, hasLength(1));
    await tester.drag(find.text('Song a'), const Offset(-400, 0));
    await settle(tester);
    expect(h.sent, hasLength(1));
  });

  testWidgets('buttons close at the deadline without a room update', (
    tester,
  ) async {
    final h = await pumpFeed(tester, seeded([song('a', poll: running())]));
    expect(find.byKey(const Key('vote-keep')), findsOneWidget);
    h.now = 120001;
    await tester.pump(const Duration(seconds: 21));
    await tester.pump(frame);
    expect(find.byKey(const Key('vote-keep')), findsNothing);
    expect(find.textContaining('Closing'), findsOneWidget);
  });

  testWidgets('vote buttons are reachable by assistive tech', (tester) async {
    final handle = tester.ensureSemantics();
    final h = await pumpFeed(tester, seeded([song('a', poll: running())]));
    tester.semantics.tap(find.semantics.byLabel('Vote to skip'));
    await tester.pump();
    expect(h.sent.single.vote.choice, VoteChoice.VOTE_CHOICE_SKIP);
    handle.dispose();
  });
}
