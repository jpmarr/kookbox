import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/features/motion_demo/kookbot_simulator.dart';
import 'package:kookbox_client/features/room/play_queue.dart';
import 'package:kookbox_client/net/room_connection.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/state/room_state.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fakes.dart';
import '../support/skinned.dart';

const room = 'main';
const frame = Duration(milliseconds: 16);
const self = 'u:me';

QueueEntry song(String id, {String by = '', bool locked = false, Poll? poll}) {
  final e = entry(id, by: by)
    ..track.durationMs = 180000
    ..locked = locked;
  if (poll != null) e.poll = poll;
  return e;
}

class Host extends StatefulWidget {
  const Host({
    super.key,
    required this.initial,
    this.canSkip = true,
    this.canVote = true,
  });

  final RoomState initial;
  final bool canSkip, canVote;

  @override
  State<Host> createState() => HostState();
}

class HostState extends State<Host> {
  late RoomView view = RoomView(
    LinkStatus.live,
    widget.initial,
    serverOffsetMs: 0,
  );
  final sent = <Command>[];
  final found = <String>[];
  Error? fail;
  int seq = 1;

  void show(RoomState state) => setState(
    () => view = RoomView(LinkStatus.live, state, serverOffsetMs: 0),
  );

  void apply(Event e) => setState(
    () => view = RoomView(
      LinkStatus.live,
      applyEvent(view.room, e),
      serverOffsetMs: 0,
    ),
  );

  Future<Result> send(Command c) async {
    sent.add(c);
    if (fail case final f?) throw CommandError(f);
    return Result();
  }

  @override
  Widget build(BuildContext context) => PlayQueue(
    view: view,
    send: send,
    onFind: found.add,
    self: self,
    canSkip: widget.canSkip,
    canVote: widget.canVote,
    clock: () => 100000,
  );
}

RoomState seeded(List<QueueEntry> queue, {QueueEntry? now}) => applyEvent(
  RoomState(roomId: room),
  Event(
    roomId: room,
    seq: Int64(1),
    snapshot: Snapshot(
      epoch: 'e1',
      nowPlaying: now ?? song('np'),
      nowPlayingStartsAtStreamPosMs: Int64(0),
      nowPlayingProgress: Progress(
        atStreamPosMs: Int64(0),
        elapsedMs: 0,
        running: true,
        atUnixMs: Int64(40000),
      ),
      queue: queue,
    ),
  ),
);

Future<HostState> pumpQueue(
  WidgetTester tester,
  RoomState state, {
  bool canSkip = true,
  bool canVote = true,
}) async {
  final key = GlobalKey<HostState>();
  await pumpSkinned(
    tester,
    Host(key: key, initial: state, canSkip: canSkip, canVote: canVote),
  );
  await tester.pump(frame);
  await tester.pump(frame);
  return key.currentState!;
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 60; i++) {
    await tester.pump(frame);
  }
}

Future<void> openMenu(WidgetTester tester, String title) async {
  await tester.longPress(find.text(title).first);
  await settle(tester);
}

List<String> menuItems(WidgetTester tester) => [
  for (final k in ['info', 'find', 'skip', 'voteKeep', 'voteSkip'])
    if (find.byKey(Key('menu-$k')).evaluate().isNotEmpty) k,
];

void main() {
  testWidgets('queued tiles show when they are due and the playing progress', (
    tester,
  ) async {
    await pumpQueue(tester, seeded([song('a'), song('b')]));
    expect(find.text('Song np'), findsOneWidget);
    expect(find.byKey(const Key('track-progress')), findsWidgets);
    expect(find.text('1:00'), findsOneWidget, reason: '60 s in');
    expect(find.text('−2:00'), findsOneWidget);
    expect(find.textContaining('~'), findsNWidgets(2));
    expect(find.text('UP NEXT'), findsOneWidget);
  });

  testWidgets('a played track says how it ended', (tester) async {
    final h = await pumpQueue(tester, seeded([song('a'), song('b')]));
    h.apply(
      Event(
        roomId: room,
        seq: Int64(2),
        atUnixMs: Int64(160000),
        trackChanged: TrackChanged(entry: song('a')),
      ),
    );
    h.apply(
      Event(
        roomId: room,
        seq: Int64(3),
        queueChanged: QueueChanged(
          reason: QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_SKIPPED,
          byUserId: 'u:sam',
          ops: [removeOp('a')],
        ),
      ),
    );
    await settle(tester);
    expect(find.textContaining('skipped'), findsOneWidget);
    await openMenu(tester, 'Song np');
    expect(find.text('Skipped after 2m by sam'), findsOneWidget);
    expect(menuItems(tester), ['info', 'find']);
  });

  testWidgets('the menu follows permissions and sends commands', (
    tester,
  ) async {
    final h = await pumpQueue(tester, seeded([song('a'), song('b')]));
    await openMenu(tester, 'Song a');
    expect(menuItems(tester), ['info', 'find', 'skip', 'voteSkip']);
    expect(find.text('Start a skip vote'), findsOneWidget);
    await tester.tap(find.byKey(const Key('menu-skip')));
    await tester.pump();
    expect(h.sent.single.skip.entryId, 'a');
    expect(find.byKey(const Key('tile-skipping')), findsOneWidget);

    h.apply(queueEvent(room, 2, [removeOp('a')]));
    await settle(tester);
    expect(find.byKey(const Key('tile-skipping')), findsNothing);
  });

  testWidgets('a failed skip clears its overlay and says why', (tester) async {
    final h = await pumpQueue(tester, seeded([song('a')]));
    h.fail = Error(code: ErrorCode.ERROR_CODE_DENIED, detail: 'not allowed');
    await openMenu(tester, 'Song a');
    await tester.tap(find.byKey(const Key('menu-skip')));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('tile-skipping')), findsNothing);
    expect(find.textContaining('not allowed'), findsOneWidget);
  });

  testWidgets('listeners without permissions can still join a vote', (
    tester,
  ) async {
    final running = Poll(
      skipUserIds: ['u:sam'],
      endsAtUnixMs: Int64(120000),
      durationMs: 30000,
    );
    final h = await pumpQueue(
      tester,
      seeded([song('a', poll: running), song('b', locked: true)]),
      canSkip: false,
      canVote: false,
    );
    await openMenu(tester, 'Song a');
    expect(menuItems(tester), ['info', 'find', 'voteKeep', 'voteSkip']);
    expect(
      find.textContaining('Going: 1 skip, 0 keep. 1 more keep vote saves it'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('menu-voteKeep')));
    await settle(tester);
    expect(h.sent.single.vote.choice, VoteChoice.VOTE_CHOICE_KEEP);

    await openMenu(tester, 'Song b');
    expect(menuItems(tester), ['info', 'find']);
    expect(find.text("Locked: it can't be voted off"), findsOneWidget);
  });

  testWidgets('a listener who voted is not offered another vote', (
    tester,
  ) async {
    final voted = Poll(skipUserIds: [self], endsAtUnixMs: Int64(120000));
    await pumpQueue(tester, seeded([song('a', poll: voted)]));
    await openMenu(tester, 'Song a');
    expect(menuItems(tester), ['info', 'find', 'skip']);
  });

  testWidgets('find in library and information', (tester) async {
    final h = await pumpQueue(tester, seeded([song('a', by: 'u:kim')]));
    await openMenu(tester, 'Song a');
    await tester.tap(find.byKey(const Key('menu-find')));
    await settle(tester);
    expect(h.found, ['Artist Song a']);

    await openMenu(tester, 'Song a');
    await tester.tap(find.byKey(const Key('menu-info')));
    await settle(tester);
    expect(find.byKey(const Key('track-info')), findsOneWidget);
    expect(find.text('kim'), findsOneWidget);
    expect(find.text('3:00'), findsOneWidget);
  });

  testWidgets('the playing tile pins once scrolled past', (tester) async {
    tester.view.physicalSize = const Size(400, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final h = await pumpQueue(
      tester,
      seeded([for (var i = 0; i < 20; i++) song('q$i')]),
    );
    final pinned = find.byKey(const Key('now-playing-pinned'));
    expect(pinned, findsNothing);
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await settle(tester);
    expect(pinned, findsOneWidget);
    expect(tester.getTopLeft(pinned).dy, lessThan(20));

    h.apply(
      Event(
        roomId: room,
        seq: Int64(2),
        trackChanged: TrackChanged(entry: song('q0')),
      ),
    );
    h.apply(queueEvent(room, 3, [removeOp('q0')]));
    await settle(tester);
    expect(
      find.descendant(of: pinned, matching: find.text('Song q0')),
      findsOneWidget,
    );

    await tester.drag(find.byType(ListView), const Offset(0, 800));
    await settle(tester);
    expect(pinned, findsNothing);
  });

  for (final skin in skinIds) {
    testWidgets('$skin: survives a kookbot burst without overlaps', (
      tester,
    ) async {
      final sim = KookbotSimulator(seed: 7, room: room);
      final key = GlobalKey<HostState>();
      await pumpSkinned(
        tester,
        Host(key: key, initial: sim.state),
        skin: skin,
      );
      for (var f = 0; f < 200; f++) {
        if (f.isEven && f < 160) {
          key.currentState!.show(sim.step());
        }
        await tester.pump(frame);
        expect(tester.takeException(), isNull);
      }
      for (var i = 0; i < 120; i++) {
        await tester.pump(frame);
      }
      final tops = <String, (double, double)>{
        for (final p in tester.widgetList<Positioned>(find.byType(Positioned)))
          if (p.key case ValueKey<String>(:final value)
              when value.startsWith('tile-'))
            value.substring(5): (
              tester.getTopLeft(find.byKey(p.key!)).dy,
              tester.getSize(find.byKey(p.key!)).height,
            ),
      };
      final s = sim.state;
      final live = [
        ...s.played.map((p) => p.entry.id),
        ?s.nowPlaying?.id,
        for (final e in s.queue)
          if (e.id != s.nowPlaying?.id) e.id,
      ];
      expect(tops.keys.toSet(), live.toSet());
      for (var i = 0; i + 1 < live.length; i++) {
        final (top, height) = tops[live[i]]!;
        expect(
          top + height,
          lessThanOrEqualTo(tops[live[i + 1]]!.$1 + .5),
          reason: '${live[i]} over ${live[i + 1]}',
        );
      }
    });
  }
}
