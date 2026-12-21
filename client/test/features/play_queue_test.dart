import 'package:flutter/gestures.dart';

import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/skin/skin.dart';
import 'package:kookbox_client/features/motion_demo/kookbot_simulator.dart';
import 'package:kookbox_client/domain/choreography.dart';
import 'package:kookbox_client/features/room/play_queue.dart';
import 'package:kookbox_client/features/room/queue_menu.dart';
import 'package:kookbox_client/features/room/room_dock.dart';
import 'package:kookbox_client/motion/queue_choreographer.dart';
import 'package:kookbox_client/net/room_connection.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/state/room_state.dart';
import 'package:flutter/services.dart';
import 'package:kookbox_client/skin/neo_gel/poll_pie.dart';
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
    this.canTransport = false,
    this.canVolume = false,
    this.canRate = false,
    this.dockSkip = false,
  });

  final RoomState initial;
  final bool canSkip, canVote, canTransport, canVolume, canRate, dockSkip;

  @override
  State<Host> createState() => HostState();
}

class HostState extends State<Host> {
  late RoomView view = RoomView(
    LinkStatus.live,
    widget.initial,
    serverOffsetMs: 0,
  );
  late final choreographer = QueueChoreographer(QueueView.of(widget.initial));
  late bool dockSkip = widget.dockSkip;
  final sent = <Command>[];
  final found = <String>[];
  final rated = <(String, int)>[];
  Completer<void>? rateGate;
  Completer<void>? skipGate;
  Error? fail;
  int seq = 1;
  int now = 100000;

  @override
  void dispose() {
    choreographer.dispose();
    super.dispose();
  }

  void show(RoomState state, {LinkStatus status = LinkStatus.live}) {
    final next = RoomView(status, state, serverOffsetMs: 0);
    choreographer.push(QueueView.of(state), live: liveStep(view, next));
    setState(() => view = next);
  }

  void apply(Event e) => show(applyEvent(view.room, e));

  Future<Result> send(Command c) async {
    sent.add(c);
    if (fail case final f?) throw CommandError(f);
    if (c.hasSkip()) {
      await skipGate?.future;
      if (fail case final f?) throw CommandError(f);
    }
    if (c.hasRate()) {
      await rateGate?.future;
      if (fail case final f?) throw CommandError(f);
      return Result(
        rate: RateResult(tracks: 1, nowPlayingRating: c.rate.stars),
      );
    }
    return Result();
  }

  void allowSkip(bool allowed) => setState(() => dockSkip = allowed);

  ActorData? actorOf(String id) =>
      id == 'u:amy' ? const ActorData(name: 'Amy', userId: 'u:amy') : null;

  @override
  Widget build(BuildContext context) {
    final queue = PlayQueue(
      view: view,
      choreographer: choreographer,
      send: send,
      onFind: found.add,
      self: self,
      canSkip: widget.canSkip,
      canVote: widget.canVote,
      onRated: widget.canRate ? (id, stars) => rated.add((id, stars)) : null,
      actorOf: actorOf,
      clock: () => now,
    );
    if (!widget.canTransport && !widget.canVolume && !widget.dockSkip) {
      return queue;
    }
    return Column(
      children: [
        Expanded(child: queue),
        RoomDock(
          view: view,
          send: send,
          self: self,
          actorOf: actorOf,
          canTransport: widget.canTransport,
          canVolume: widget.canVolume,
          canSkip: dockSkip,
          clock: () => now,
          onRequest: () {},
        ),
      ],
    );
  }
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
  bool canTransport = false,
  bool canVolume = false,
  bool canRate = false,
  bool dockSkip = false,
  String skin = 'neo-gel',
}) async {
  final key = GlobalKey<HostState>();
  await pumpSkinned(
    tester,
    Host(
      key: key,
      initial: state,
      canSkip: canSkip,
      canVote: canVote,
      canTransport: canTransport,
      canVolume: canVolume,
      canRate: canRate,
      dockSkip: dockSkip,
    ),
    skin: skin,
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
  testWidgets('queued tiles show their length and the playing progress', (
    tester,
  ) async {
    await pumpQueue(tester, seeded([song('a'), song('b')]));
    expect(find.text('Song np'), findsOneWidget);
    expect(find.byKey(const Key('track-progress')), findsWidgets);
    expect(find.text('1:00'), findsOneWidget, reason: '60 s in');
    expect(find.text('−2:00'), findsOneWidget);
    expect(
      find.textContaining('~'),
      findsNothing,
      reason: 'due time is in the menu',
    );
    expect(find.textContaining('3:00'), findsNWidgets(2));
    expect(find.text('UP NEXT'), findsOneWidget);
  });

  for (final skin in skinIds) {
    testWidgets('$skin: a queued request shows its comment in full', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const long =
          'Turn it up for the last ten minutes of the day, everyone has '
          'earned it after that release, and Sam owes us all a round';
      await pumpQueue(
        tester,
        seeded([song('a', by: 'u:amy')..dedication = long, song('b')]),
        skin: skin,
      );
      await settle(tester);
      final comment = find.byKey(const Key('tile-comment'));
      expect(comment, findsOneWidget);
      expect(find.textContaining('Sam owes us all a round'), findsOneWidget);
      expect(find.byKey(const Key('tile-dedication')), findsNothing);
      final text = tester.widget<Text>(
        find.textContaining('Sam owes us all a round'),
      );
      expect(text.maxLines, isNull, reason: 'wraps, never cut');
      expect(
        tester.getBottomLeft(comment).dy,
        lessThanOrEqualTo(tester.getTopLeft(find.text('Song b')).dy),
        reason: 'the tile grows to fit its comment',
      );
    });
  }

  testWidgets('a right-click outside the open menu closes it', (tester) async {
    await pumpQueue(tester, seeded([song('a'), song('b')]));
    final before = browserMenuSuppressors;
    await tester.tap(find.text('Song a'), buttons: kSecondaryButton);
    await settle(tester);
    expect(menuItems(tester), contains('info'));
    expect(browserMenuSuppressors, greaterThan(before));

    await tester.tapAt(const Offset(5, 5), buttons: kSecondaryButton);
    await settle(tester);
    expect(menuItems(tester), isEmpty);
    expect(browserMenuSuppressors, before);
  });

  testWidgets('a queued tile keeps its due time in the menu notes', (
    tester,
  ) async {
    await pumpQueue(tester, seeded([song('a'), song('b')]));
    await openMenu(tester, 'Song b');
    expect(find.textContaining('Due to play at'), findsOneWidget);
  });

  testWidgets('a track off the room stream shows its progress', (tester) async {
    final h = await pumpQueue(tester, seeded([song('sp'), song('b')]));
    h.apply(
      Event(
        roomId: room,
        seq: Int64(2),
        trackChanged: TrackChanged(entry: song('sp')),
      ),
    );
    h.apply(
      Event(
        roomId: room,
        progressChanged: ProgressChanged(
          entryId: 'sp',
          progress: Progress(
            elapsedMs: 5000,
            running: true,
            atUnixMs: Int64(h.now),
          ),
        ),
      ),
    );
    await tester.pump(frame);
    expect(find.text('Song sp'), findsOneWidget);
    expect(find.byKey(const Key('track-progress')), findsWidgets);
    expect(find.text('0:05'), findsOneWidget);
    expect(find.textContaining('3:00'), findsOneWidget);

    h.now += 10000;
    await tester.pump(frame);
    expect(find.text('0:15'), findsOneWidget);

    h.apply(
      Event(
        roomId: room,
        progressChanged: ProgressChanged(
          entryId: 'sp',
          progress: Progress(
            elapsedMs: 15000,
            running: false,
            atUnixMs: Int64(h.now),
          ),
        ),
      ),
    );
    h.now += 10000;
    await tester.pump(frame);
    expect(find.text('0:15'), findsOneWidget, reason: 'paused');
  });

  testWidgets('a played track says how it ended', (tester) async {
    final h = await pumpQueue(tester, seeded([song('a'), song('b')]));
    h.apply(
      Event(
        roomId: room,
        seq: Int64(2),
        atUnixMs: Int64(160000),
        trackChanged: TrackChanged(
          entry: song('a'),
          previous: TrackEnding(
            entryId: 'np',
            reason: QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_SKIPPED,
            byUserId: 'u_7f3',
            byName: 'Sam',
            elapsedMs: 120000,
          ),
        ),
      ),
    );
    h.apply(queueEvent(room, 3, [removeOp('a')]));
    await settle(tester);
    expect(find.textContaining('skipped'), findsOneWidget);
    await openMenu(tester, 'Song np');
    expect(find.text('Skipped after 2m by Sam'), findsOneWidget);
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

  testWidgets('hovering a tile shows no notes tooltip', (tester) async {
    final running = Poll(
      skipUserIds: ['u:sam'],
      endsAtUnixMs: Int64(120000),
      durationMs: 30000,
    );
    await pumpQueue(
      tester,
      seeded([song('a', poll: running), song('b', locked: true)]),
    );
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    addTearDown(
      () => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic,
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    final notes = find.byWidgetPredicate(
      (w) =>
          w is Tooltip &&
          RegExp('Due to play|Locked|vote').hasMatch(w.message ?? ''),
    );

    await mouse.moveTo(tester.getCenter(find.text('Song a')));
    await tester.pump(frame);
    expect(find.byTooltip('More'), findsNothing);
    expect(notes, findsNothing);

    await mouse.moveTo(tester.getCenter(find.text('Song b')));
    await tester.pump(frame);
    expect(find.byTooltip('More'), findsOneWidget);
    expect(notes, findsNothing);

    await openMenu(tester, 'Song a');
    expect(find.textContaining('Skip vote started'), findsOneWidget);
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

  bool opaqueBehind(WidgetTester tester, Finder tile) => [
    for (final b in tester.widgetList<DecoratedBox>(
      find.ancestor(of: tile, matching: find.byType(DecoratedBox)),
    ))
      if (b.decoration case BoxDecoration(:final color?)) color,
  ].any((c) => c.a == 1);

  double listClipTop(WidgetTester tester) => tester
      .widget<ClipRect>(
        find
            .ancestor(
              of: find.byType(ListView),
              matching: find.byType(ClipRect),
            )
            .first,
      )
      .clipper!
      .getClip(const Size(400, 600))
      .top;

  for (final skin in skinIds) {
    testWidgets(
      '$skin: the playing tile shrinks to a strip once scrolled past',
      (tester) async {
        tester.view.physicalSize = const Size(400, 600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final h = await pumpQueue(
          tester,
          seeded([for (var i = 0; i < 20; i++) song('q$i')]),
          skin: skin,
          canRate: true,
        );
        final tile = find.byKey(const Key('now-playing'));
        expect(tile, findsOneWidget);
        final rest = tester.getTopLeft(tile).dy;
        final full = tester.getSize(tile).height;
        final element = tile.evaluate().single;
        expect(opaqueBehind(tester, tile), isFalse);
        expect(listClipTop(tester), 0);

        await tester.drag(find.byType(ListView), const Offset(0, -500));
        await settle(tester);
        expect(tile, findsOneWidget, reason: 'the tile itself, not a copy');
        expect(
          listClipTop(tester),
          skin == 'neo-gel' ? 8 : 0,
          reason: 'nothing scrolls through the gap above the pinned surface',
        );
        expect(identical(tile.evaluate().single, element), isTrue);
        expect(tester.getTopLeft(tile).dy, closeTo(rest, 1));
        expect(tester.getSize(tile).height, lessThan(full * .8));
        expect(
          find.byKey(const Key('star-rater')).hitTestable(),
          findsNothing,
          reason: 'folded controls take no taps',
        );
        expect(
          find.descendant(
            of: tile,
            matching: find.byKey(const Key('track-progress')),
          ),
          findsOneWidget,
          reason: 'the strip keeps its progress',
        );
        expect(
          opaqueBehind(tester, tile),
          isTrue,
          reason: 'the list must not show through the pinned tile',
        );
        final hit = tester.getCenter(tile);
        expect(
          tester
              .hitTestOnBinding(hit)
              .path
              .any((e) => e.target == tester.renderObject(tile)),
          isTrue,
          reason: 'taps land on the pinned tile, not the list beneath',
        );
        final below = Offset(hit.dx, tester.getBottomLeft(tile).dy + 20);
        expect(
          tester
              .hitTestOnBinding(below)
              .path
              .any(
                (e) =>
                    e.target ==
                    tester.renderObject(
                      find.byKey(const Key('now-playing-strip')),
                    ),
              ),
          isFalse,
          reason: 'the queue shows, and takes taps, below the strip',
        );

        h.apply(
          Event(
            roomId: room,
            seq: Int64(2),
            trackChanged: TrackChanged(entry: song('q0')),
          ),
        );
        h.apply(queueEvent(room, 3, [removeOp('q0')]));
        await settle(tester);
        final now = find.byKey(const Key('now-playing'));
        expect(
          find.descendant(of: now, matching: find.textContaining('Song q0')),
          findsOneWidget,
        );
        expect(tester.getTopLeft(now).dy, lessThan(rest + 20));

        await tester.drag(find.byType(ListView), const Offset(0, 800));
        await settle(tester);
        expect(opaqueBehind(tester, now), isFalse);
        expect(listClipTop(tester), 0);
      },
    );

    testWidgets(
      '$skin: the tile shrinks with the scroll and a tap returns to the top',
      (tester) async {
        tester.view.physicalSize = const Size(400, 600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await pumpQueue(
          tester,
          seeded([for (var i = 0; i < 20; i++) song('q$i')]),
          skin: skin,
          canRate: true,
        );
        final tile = find.byKey(const Key('now-playing'));
        final list = tester.widget<ListView>(find.byType(ListView));
        final scroll = list.controller!;
        final top = scroll.position.pixels;
        double height() => tester.getSize(tile).height;
        final full = height();
        final slot = tester.getTopLeft(tile).dy;

        scroll.jumpTo(top + slot + 40);
        await tester.pump();
        final part = height();
        scroll.jumpTo(top + slot + 300);
        await tester.pump();
        final strip = height();
        expect(part, lessThan(full));
        expect(strip, lessThan(part));
        scroll.jumpTo(top + slot + 600);
        await tester.pump();
        expect(height(), closeTo(strip, .5), reason: 'the strip is the floor');

        await tester.tap(find.byKey(const Key('now-playing-strip')));
        await settle(tester);
        expect(scroll.position.pixels, 0);
        expect(height(), closeTo(full, .5));
        expect(find.byKey(const Key('star-rater')), findsOneWidget);
      },
    );

    testWidgets('$skin: a track change with polls runs under a still frame', (
      tester,
    ) async {
      Poll running() => Poll(
        skipUserIds: ['u:sam'],
        endsAtUnixMs: Int64(160000),
        durationMs: 30000,
      );
      final h = await pumpQueue(
        tester,
        seeded([
          song('w1'),
          song('w2', poll: running()),
          song('q0', poll: running()),
          song('q1'),
        ]),
        skin: skin,
        canRate: true,
      );
      var seq = 1;
      void change(String from, String to) {
        h.apply(
          Event(
            roomId: room,
            seq: Int64(++seq),
            trackChanged: TrackChanged(
              entry: h.view.room.queue.firstWhere((e) => e.id == to),
              previous: TrackEnding(entryId: from),
            ),
          ),
        );
        h.apply(queueEvent(room, ++seq, [removeOp(to)]));
      }

      change('np', 'w1');
      await settle(tester);
      change('w1', 'w2');
      await settle(tester);
      change('w2', 'q0');
      await tester.pump();
      final frame0 = find.byKey(const ValueKey('now-playing-frame'));
      expect(frame0, findsOneWidget);
      final top = tester.getTopLeft(frame0).dy;
      for (var i = 0; i < 8; i++) {
        await tester.pump(frame);
        if (frame0.evaluate().isEmpty) break;
        expect(tester.getTopLeft(frame0).dy, closeTo(top, .01));
      }
      expect(tester.takeException(), isNull);
      await settle(tester);
      expect(frame0, findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('now-playing')),
          matching: find.textContaining('Song q0'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('star-rater')), findsOneWidget);
    });

    testWidgets('$skin: scrolled, a track change swaps the strip in place', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final h = await pumpQueue(
        tester,
        seeded([for (var i = 0; i < 20; i++) song('q$i')]),
        skin: skin,
      );
      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await settle(tester);
      final rest = tester.getTopLeft(find.byKey(const Key('now-playing'))).dy;
      h.apply(
        Event(
          roomId: room,
          seq: Int64(2),
          trackChanged: TrackChanged(
            entry: song('q0'),
            previous: TrackEnding(entryId: 'np'),
          ),
        ),
      );
      h.apply(queueEvent(room, 3, [removeOp('q0')]));
      await tester.pump();
      await tester.pump(frame * 6);
      final pin = find.byKey(const ValueKey('now-playing-pin'));
      expect(pin, findsOneWidget);
      Finder inPin(String text) =>
          find.descendant(of: pin, matching: find.textContaining(text));
      expect(inPin('Song np'), findsNothing);
      expect(inPin('Song q0'), findsWidgets);
      expect(
        tester.getTopLeft(inPin('Song q0').first).dy,
        lessThan(rest + 60),
        reason: 'the new track shows in the strip at the top',
      );
      await settle(tester);
      expect(pin, findsNothing);
      final now = find.byKey(const Key('now-playing'));
      expect(
        find.descendant(of: now, matching: find.textContaining('Song q0')),
        findsOneWidget,
      );
      expect(tester.getTopLeft(now).dy, closeTo(rest, 20));
    });

    testWidgets('$skin: the pin holds when the queue shrinks beneath it', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final h = await pumpQueue(
        tester,
        seeded([for (var i = 0; i < 12; i++) song('q$i')]),
        skin: skin,
      );
      await tester.drag(find.byType(ListView), const Offset(0, -3000));
      await settle(tester);
      final tile = find.byKey(const Key('now-playing'));
      final pinned = tester.getTopLeft(tile).dy;
      expect(pinned, lessThan(20));
      h.apply(queueEvent(room, 2, [removeOp('q11'), removeOp('q10')]));
      await settle(tester);
      expect(tester.getTopLeft(tile).dy, closeTo(pinned, 1));
    });

    testWidgets('$skin: a tall playing tile shrinks to the same strip', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final tall = song('np')..dedication = 'so long ' * 35;
      await pumpQueue(
        tester,
        seeded([for (var i = 0; i < 20; i++) song('q$i')], now: tall),
        skin: skin,
      );
      final tile = find.byKey(const Key('now-playing'));
      expect(tester.getSize(tile).height, greaterThan(600 * .45));
      await tester.drag(find.byType(ListView), const Offset(0, -900));
      await settle(tester);
      expect(tester.getBottomLeft(tile).dy, lessThan(600 * .25));
    });
  }

  testWidgets('back-to-back live events keep their promotion', (tester) async {
    final h = await pumpQueue(tester, seeded([song('a'), song('b')]));
    final promotions = <bool>[];
    h.choreographer.addListener(() {
      for (final op in h.choreographer.current.ops) {
        if (op is PromoteOp) promotions.add(op.historical);
      }
    });
    h.apply(
      Event(
        roomId: room,
        seq: Int64(2),
        trackChanged: TrackChanged(
          entry: song('a'),
          previous: TrackEnding(entryId: 'np'),
        ),
      ),
    );
    h.apply(queueEvent(room, 3, [removeOp('a')]));
    await tester.pump(frame);
    expect(promotions, [false]);
  });

  testWidgets('a vote chosen after the poll changed is not sent', (
    tester,
  ) async {
    final h = await pumpQueue(tester, seeded([song('a')]));
    await openMenu(tester, 'Song a');
    expect(find.text('Start a skip vote'), findsOneWidget);
    h.apply(
      Event(
        roomId: room,
        seq: Int64(2),
        pollStarted: PollStarted(
          entryId: 'a',
          poll: Poll(skipUserIds: ['u:sam'], endsAtUnixMs: Int64(130000)),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('menu-voteSkip')));
    await settle(tester);
    expect(h.sent, isEmpty);
    expect(find.textContaining('changed'), findsOneWidget);
  });

  testWidgets('poll countdowns run while the room is paused', (tester) async {
    final running = Poll(
      skipUserIds: ['u:sam'],
      endsAtUnixMs: Int64(120000),
      durationMs: 30000,
    );
    final h = await pumpQueue(tester, seeded([song('a', poll: running)]));
    h.apply(
      Event(
        roomId: room,
        seq: Int64(2),
        transportChanged: TransportChanged(paused: true),
      ),
    );
    await tester.pump(frame);
    double remaining() => tester
        .widget<NeoGelPollPie>(find.byType(NeoGelPollPie))
        .d
        .remaining
        .value;
    final before = remaining();
    h.now += 6000;
    await settle(tester);
    expect(remaining(), lessThan(before - .15));

    h.now = 130000;
    await settle(tester);
    expect(
      tester.binding.hasScheduledFrame,
      isFalse,
      reason: 'a lapsed poll stops the ticker',
    );
  });

  test('replayed and batched steps are not live', () {
    final a = seeded([song('a')]);
    final b = applyEvent(a, queueEvent(room, 2, [removeOp('a')]));
    RoomView v(RoomState s, {bool replayed = false}) =>
        RoomView(LinkStatus.live, s, replayed: replayed);
    expect(liveStep(v(a), v(b)), isTrue);
    expect(liveStep(v(a), v(b, replayed: true)), isFalse);
    expect(liveStep(RoomView(LinkStatus.reconnecting, a), v(b)), isFalse);
  });

  testWidgets('live permission windows decide skip and vote', (tester) async {
    final h = await pumpQueue(tester, seeded([song('a')]));
    h.apply(
      Event(
        roomId: room,
        policyWindow: PolicyWindow(
          windows: [
            PermissionWindow(permission: 'skip'),
            PermissionWindow(
              permission: 'vote',
              allowed: true,
              limited: true,
              remaining: 0,
            ),
          ],
        ),
      ),
    );
    await tester.pump();
    await openMenu(tester, 'Song a');
    expect(menuItems(tester), ['info', 'find']);
  });

  testWidgets('the menu opens from the keyboard', (tester) async {
    await pumpQueue(tester, seeded([song('a')]));
    Focus.of(tester.element(find.text('Song a'))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester);
    expect(menuItems(tester), ['info', 'find', 'skip', 'voteSkip']);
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

  group('transport and volume', () {
    Event control(int seq, Event e) => e
      ..roomId = room
      ..seq = Int64(seq);

    RoomState withVolume(int volume) => applyEvent(
      seeded([song('a')]),
      control(2, Event(volumeChanged: VolumeChanged(volume: volume))),
    );

    for (final skin in ['neo-gel', 'minimal']) {
      testWidgets('$skin: listeners see the pause but no controls', (
        tester,
      ) async {
        final h = await pumpQueue(tester, withVolume(50), skin: skin);
        expect(find.byKey(const Key('transport-bar')), findsNothing);
        expect(find.byKey(const Key('paused-by')), findsNothing);
        final bar = tester.getRect(find.byKey(const Key('track-progress')));
        h.apply(
          control(
            3,
            Event(
              transportChanged: TransportChanged(
                paused: true,
                byUserId: 'u:amy',
              ),
            ),
          ),
        );
        await tester.pump();
        expect(
          find.bySemanticsLabel(RegExp('paused by amy', caseSensitive: false)),
          findsOneWidget,
        );
        expect(tester.getRect(find.byKey(const Key('track-progress'))), bar);
        expect(find.byKey(const Key('pauser')), findsOneWidget);
        expect(find.byKey(const Key('transport-bar')), findsNothing);
      });

      testWidgets('$skin: play/pause sends SetTransport and follows state', (
        tester,
      ) async {
        final h = await pumpQueue(
          tester,
          withVolume(50),
          skin: skin,
          canTransport: true,
        );
        await settle(tester);
        expect(find.byKey(const Key('volume-slider')), findsNothing);
        await tester.tap(find.byKey(const Key('transport-toggle')));
        await tester.pump();
        expect(h.sent.single.setTransport.paused, isTrue);
        h.apply(
          control(
            3,
            Event(
              transportChanged: TransportChanged(paused: true, byUserId: self),
            ),
          ),
        );
        await tester.pump();
        expect(
          find.bySemanticsLabel(RegExp('paused by you', caseSensitive: false)),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('transport-toggle')));
        await tester.pump();
        expect(h.sent.last.setTransport.paused, isFalse);
      });

      testWidgets('$skin: dragging the slider sends SetVolume', (tester) async {
        final h = await pumpQueue(
          tester,
          withVolume(50),
          skin: skin,
          canVolume: true,
        );
        await settle(tester);
        expect(find.byKey(const Key('transport-toggle')), findsNothing);
        expect(find.text('50'), findsOneWidget);
        final slider = find.byKey(const Key('volume-slider'));
        final box = tester.getRect(slider);
        await tester.dragFrom(box.center, Offset(box.width / 2 + 20, 0));
        await tester.pump();
        final volumes = [for (final c in h.sent) c.setVolume.volume];
        expect(volumes, isNotEmpty);
        expect(volumes.last, 100);
        expect(h.sent.every((c) => c.hasSetVolume()), isTrue);
        await tester.pump(const Duration(milliseconds: 200));
      });
    }

    testWidgets('play/pause is disabled while stalled', (tester) async {
      final h = await pumpQueue(
        tester,
        applyEvent(
          withVolume(50),
          control(
            3,
            Event(stallChanged: StallChanged(entryId: 'np', stalled: true)),
          ),
        ),
        canTransport: true,
      );
      await settle(tester);
      await tester.tap(find.byKey(const Key('transport-toggle')));
      await tester.pump();
      expect(h.sent, isEmpty);
    });

    testWidgets('a paused room that stalls can still be resumed', (
      tester,
    ) async {
      var state = withVolume(50);
      for (final (i, e) in [
        Event(stallChanged: StallChanged(entryId: 'np', stalled: true)),
        Event(transportChanged: TransportChanged(paused: true)),
      ].indexed) {
        state = applyEvent(state, control(3 + i, e));
      }
      final h = await pumpQueue(tester, state, canTransport: true);
      await settle(tester);
      await tester.tap(find.byKey(const Key('transport-toggle')));
      await tester.pump();
      expect(h.sent.single.setTransport.paused, isFalse);
    });

    for (final skin in ['neo-gel', 'minimal']) {
      testWidgets('$skin: a paused room with nothing playing offers Resume', (
        tester,
      ) async {
        final idle = applyEvent(
          RoomState(roomId: room),
          control(
            1,
            Event(snapshot: Snapshot(epoch: 'e1', paused: true, volume: 40)),
          ),
        );
        final h = await pumpQueue(
          tester,
          idle,
          skin: skin,
          canTransport: true,
          canVolume: true,
        );
        await settle(tester);
        expect(find.byKey(const Key('paused-by')), findsOneWidget);
        await tester.tap(find.byKey(const Key('transport-toggle')));
        await tester.pump();
        expect(h.sent.single.setTransport.paused, isFalse);
      });
    }

    testWidgets('controls are disabled while the link is down', (tester) async {
      final h = await pumpQueue(
        tester,
        withVolume(50),
        canTransport: true,
        canVolume: true,
      );
      await settle(tester);
      h.show(h.view.room, status: LinkStatus.reconnecting);
      await tester.pump();
      await tester.tap(find.byKey(const Key('transport-toggle')));
      await tester.drag(
        find.byKey(const Key('volume-slider')),
        const Offset(-300, 0),
        warnIfMissed: false,
      );
      await settle(tester);
      expect(h.sent, isEmpty, reason: 'no volume and no vote swipe');
      expect(find.byKey(const Key('transport-bar')), findsOneWidget);
    });

    for (final (volume, dx) in [(100, -1.0), (0, 1.0)]) {
      testWidgets(
        'a drag from the outer half of the thumb at $volume moves it',
        (tester) async {
          final h = await pumpQueue(
            tester,
            withVolume(volume),
            canVolume: true,
          );
          await settle(tester);
          final box = tester.getRect(find.byKey(const Key('volume-slider')));
          final edge = dx < 0
              ? Offset(box.right - 2, box.center.dy)
              : Offset(box.left + 2, box.center.dy);
          await tester.dragFrom(edge, Offset(dx * 120, 0));
          await settle(tester);
          expect(h.sent, isNotEmpty);
          expect(h.sent.every((c) => c.hasSetVolume()), isTrue);
          expect(h.sent.last.setVolume.volume, isNot(volume));
        },
      );
    }

    testWidgets('a drag interrupted by a reconnect sends nothing stale', (
      tester,
    ) async {
      final h = await pumpQueue(tester, withVolume(50), canVolume: true);
      await settle(tester);
      final box = tester.getRect(find.byKey(const Key('volume-slider')));
      final g = await tester.startGesture(box.center);
      await g.moveBy(const Offset(30, 0));
      await tester.pump();
      final before = h.sent.length;
      expect(before, greaterThan(0));
      h.show(h.view.room, status: LinkStatus.reconnecting);
      await tester.pump();
      expect(find.text('50'), findsOneWidget, reason: 'the room value shows');
      h.show(h.view.room);
      await tester.pump();
      await g.moveBy(const Offset(30, 0));
      await g.up();
      await settle(tester);
      expect(h.sent.length, before);
    });

    testWidgets('the slider waits for the room volume', (tester) async {
      final h = await pumpQueue(tester, seeded([song('a')]), canVolume: true);
      await settle(tester);
      expect(find.text('–'), findsOneWidget);
      await tester.drag(
        find.byKey(const Key('volume-slider')),
        const Offset(40, 0),
      );
      await tester.pump();
      expect(h.sent, isEmpty);
    });

    testWidgets('a banned user gets no controls', (tester) async {
      await pumpQueue(
        tester,
        applyEvent(
          withVolume(50),
          control(
            3,
            Event(
              banned: Banned(
                ban: BanInfo(target: BanTarget(userId: self)),
              ),
            ),
          ),
        ),
        canTransport: true,
        canVolume: true,
      );
      expect(find.byKey(const Key('transport-bar')), findsNothing);
    });
  });

  group('dock skip', () {
    final skipButton = find.byKey(const Key('transport-skip'));

    Event control(int seq, Event e) => e
      ..roomId = room
      ..seq = Int64(seq);

    RoomState withVolume(int volume) => applyEvent(
      seeded([song('a')]),
      control(2, Event(volumeChanged: VolumeChanged(volume: volume))),
    );

    Event skipWindow({bool allowed = true, int? remaining}) => Event(
      roomId: room,
      policyWindow: PolicyWindow(
        windows: [
          PermissionWindow(
            permission: 'skip',
            allowed: allowed,
            limited: remaining != null,
            remaining: remaining ?? 0,
          ),
        ],
      ),
    );

    Future<void> tapSkip(WidgetTester tester) async {
      await tester.tap(skipButton);
      await tester.pump();
    }

    for (final skin in ['neo-gel', 'minimal']) {
      testWidgets('$skin: no skip permission keeps the dock as it was', (
        tester,
      ) async {
        await pumpQueue(
          tester,
          withVolume(50),
          skin: skin,
          canTransport: true,
          canVolume: true,
        );
        await settle(tester);
        expect(skipButton, findsNothing);
        expect(find.byKey(const Key('transport-toggle')), findsOneWidget);
      });

      testWidgets('$skin: skip sits right of play/pause and skips the playing '
          'entry', (tester) async {
        final h = await pumpQueue(
          tester,
          withVolume(50),
          skin: skin,
          canTransport: true,
          canVolume: true,
          dockSkip: true,
        );
        await settle(tester);
        final toggle = tester.getRect(
          find.byKey(const Key('transport-toggle')),
        );
        final skip = tester.getRect(skipButton);
        expect(skip.left, greaterThan(toggle.right));
        expect(skip.left - toggle.right, lessThan(16));
        expect(skip.center.dy, closeTo(toggle.center.dy, 1));
        expect(
          skip.right,
          lessThan(tester.getRect(find.byKey(const Key('volume-slider'))).left),
        );
        await tapSkip(tester);
        expect(h.sent.single.skip.entryId, 'np');
      });

      testWidgets('$skin: a skip-only listener gets just the skip button', (
        tester,
      ) async {
        final h = await pumpQueue(
          tester,
          seeded([song('a')]),
          skin: skin,
          dockSkip: true,
        );
        await settle(tester);
        expect(find.byKey(const Key('transport-toggle')), findsNothing);
        expect(find.byKey(const Key('volume-slider')), findsNothing);
        await tapSkip(tester);
        expect(h.sent.single.skip.entryId, 'np');
      });
    }

    testWidgets('granting and revoking skip shows and hides it live', (
      tester,
    ) async {
      final h = await pumpQueue(tester, withVolume(50), canTransport: true);
      await settle(tester);
      expect(skipButton, findsNothing);
      h.allowSkip(true);
      await tester.pump();
      expect(skipButton, findsOneWidget);
      h.allowSkip(false);
      await tester.pump();
      expect(skipButton, findsNothing);
    });

    testWidgets('a spent skip quota disables it until the window resets', (
      tester,
    ) async {
      final h = await pumpQueue(tester, withVolume(50), dockSkip: true);
      await settle(tester);
      h.apply(skipWindow(remaining: 0));
      await tester.pump();
      expect(skipButton, findsOneWidget);
      await tapSkip(tester);
      expect(h.sent, isEmpty);
      h.apply(skipWindow(remaining: 1));
      await tester.pump();
      await tapSkip(tester);
      expect(h.sent.single.hasSkip(), isTrue);
    });

    testWidgets('nothing playing or a dropped link disables it', (
      tester,
    ) async {
      final idle = applyEvent(
        RoomState(roomId: room),
        control(1, Event(snapshot: Snapshot(epoch: 'e1', volume: 40))),
      );
      final h = await pumpQueue(tester, idle, dockSkip: true);
      await settle(tester);
      await tapSkip(tester);
      expect(h.sent, isEmpty);
      h.show(withVolume(50), status: LinkStatus.reconnecting);
      await tester.pump();
      await tapSkip(tester);
      expect(h.sent, isEmpty);
      h.show(h.view.room);
      await tester.pump();
      await tapSkip(tester);
      expect(h.sent.single.hasSkip(), isTrue);
    });

    testWidgets('paused and stalled rooms can still skip', (tester) async {
      var state = withVolume(50);
      for (final (i, e) in [
        Event(stallChanged: StallChanged(entryId: 'np', stalled: true)),
        Event(transportChanged: TransportChanged(paused: true)),
      ].indexed) {
        state = applyEvent(state, control(3 + i, e));
      }
      final h = await pumpQueue(tester, state, dockSkip: true);
      await settle(tester);
      await tapSkip(tester);
      expect(h.sent.single.skip.entryId, 'np');
    });

    testWidgets('a double tap sends one skip', (tester) async {
      final h = await pumpQueue(tester, withVolume(50), dockSkip: true);
      h.skipGate = Completer();
      await settle(tester);
      await tapSkip(tester);
      await tapSkip(tester);
      h.skipGate!.complete();
      await settle(tester);
      expect(h.sent.where((c) => c.hasSkip()), hasLength(1));
    });

    testWidgets('a failed skip says why and can be retried', (tester) async {
      final h = await pumpQueue(tester, withVolume(50), dockSkip: true);
      await settle(tester);
      h.fail = Error(code: ErrorCode.ERROR_CODE_DENIED, detail: 'not allowed');
      await tapSkip(tester);
      await tester.pump();
      expect(find.textContaining('Could not skip'), findsOneWidget);
      expect(find.textContaining('not allowed'), findsOneWidget);
      h.fail = null;
      await tapSkip(tester);
      expect(h.sent, hasLength(2));
    });

    testWidgets('the keyboard skips and the button is labelled', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final h = await pumpQueue(tester, withVolume(50), dockSkip: true);
      await settle(tester);
      expect(find.bySemanticsLabel('Skip this track'), findsOneWidget);
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(
        () => FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.automatic,
      );
      expect(find.byKey(const Key('transport-focus')), findsNothing);
      Focus.of(tester.element(skipButton)).requestFocus();
      await tester.pump();
      expect(find.byKey(const Key('transport-focus')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(h.sent.single.hasSkip(), isTrue);
      handle.dispose();
    });

    testWidgets('a timed ban hides it until the ban lifts', (tester) async {
      final h = await pumpQueue(
        tester,
        applyEvent(
          withVolume(50),
          control(
            3,
            Event(
              banned: Banned(
                ban: BanInfo(
                  target: BanTarget(userId: self),
                  untilUnixMs: Int64(101000),
                ),
              ),
            ),
          ),
        ),
        dockSkip: true,
      );
      await settle(tester);
      expect(skipButton, findsNothing);
      h.now = 102000;
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(skipButton, findsOneWidget);
    });

    for (final (skin, dockSkip) in [
      for (final skin in ['neo-gel', 'minimal'])
        for (final dockSkip in [true, false]) (skin, dockSkip),
    ]) {
      testWidgets('$skin: a 320 px dock fits every control '
          '(skip: $dockSkip)', (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await pumpQueue(
          tester,
          withVolume(50),
          canTransport: true,
          canVolume: true,
          dockSkip: dockSkip,
          skin: skin,
        );
        await settle(tester);
        expect(tester.takeException(), isNull);
        expect(
          tester.getSize(find.byKey(const Key('volume-slider'))).width,
          greaterThanOrEqualTo(60),
        );
        expect(
          find.byKey(const Key('volume-value')),
          dockSkip ? findsNothing : findsOneWidget,
        );
      });
    }
  });

  group('rating', () {
    Finder filled() => find.descendant(
      of: find.byKey(const Key('star-rater')),
      matching: find.byIcon(Icons.star_rounded),
    );

    for (final skin in ['neo-gel', 'minimal']) {
      testWidgets('$skin: a drag across the stars rates without voting', (
        tester,
      ) async {
        final h = await pumpQueue(
          tester,
          seeded([song('q1')]),
          skin: skin,
          canRate: true,
        );
        await settle(tester);
        final box = tester.getRect(find.byKey(const Key('star-rater')));
        await tester.dragFrom(
          box.centerLeft + const Offset(4, 0),
          Offset(box.width + 30, 0),
        );
        await settle(tester);
        expect(h.sent.where((c) => c.hasVote()), isEmpty);
        final rate = h.sent.singleWhere((c) => c.hasRate()).rate;
        expect(rate.stars, 3);
        expect(rate.track, h.view.room.nowPlaying!.track.ref);
        expect(rate.nowPlaying, rate.track);
        expect(h.rated, [('np', 3)]);
      });
    }

    testWidgets('a tap sets that star; a drag off the left clears', (
      tester,
    ) async {
      final h = await pumpQueue(tester, seeded([]), canRate: true);
      await settle(tester);
      expect(filled(), findsNothing);
      await tester.tap(find.byKey(const Key('star-1')));
      await settle(tester);
      expect(h.sent.last.rate.stars, 1);
      h.show(h.view.room.withMyRating(1));
      await settle(tester);
      expect(filled(), findsOneWidget);
      final star = tester.getCenter(find.byKey(const Key('star-1')));
      await tester.dragFrom(star, const Offset(-500, 0));
      await settle(tester);
      expect(h.sent.last.rate.stars, 0);
      expect(h.sent.where((c) => c.hasVote()), isEmpty);
    });

    testWidgets('a right-click on the stars opens the tile menu', (
      tester,
    ) async {
      final h = await pumpQueue(tester, seeded([]), canRate: true);
      await settle(tester);
      await tester.tap(
        find.byKey(const Key('star-3')),
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await settle(tester);
      expect(h.sent.where((c) => c.hasRate()), isEmpty);
      expect(menuItems(tester), contains('info'));
    });

    testWidgets('a reply after the queue is gone still records the rating', (
      tester,
    ) async {
      final h = await pumpQueue(tester, seeded([]), canRate: true);
      await settle(tester);
      h.rateGate = Completer();
      await tester.tap(find.byKey(const Key('star-2')));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      h.rateGate!.complete();
      await tester.pump();
      expect(h.rated, [('np', 2)]);
    });

    testWidgets('a failure after the queue is gone is dropped quietly', (
      tester,
    ) async {
      final h = await pumpQueue(tester, seeded([]), canRate: true);
      await settle(tester);
      h.rateGate = Completer();
      await tester.tap(find.byKey(const Key('star-2')));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      h.fail = Error(code: ErrorCode.ERROR_CODE_DENIED, detail: 'no');
      h.rateGate!.complete();
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('without rating the stars are hidden', (tester) async {
      await pumpQueue(tester, seeded([]));
      await settle(tester);
      expect(find.byKey(const Key('star-rater')), findsNothing);
    });

    testWidgets('a late reply never shows on the next track', (tester) async {
      final h = await pumpQueue(tester, seeded([song('q1')]), canRate: true);
      await settle(tester);
      h.rateGate = Completer();
      await tester.tap(find.byKey(const Key('star-3')));
      await tester.pump();
      expect(filled(), findsNWidgets(3), reason: 'shown while it is sent');
      h.apply(
        Event(
          roomId: room,
          seq: Int64(2),
          trackChanged: TrackChanged(entry: song('q1')),
        ),
      );
      await settle(tester);
      expect(filled(), findsNothing);
      h.rateGate!.complete();
      await settle(tester);
      expect(h.rated, [('np', 3)]);
      expect(filled(), findsNothing);
    });

    testWidgets('a failed rating falls back and says why', (tester) async {
      final h = await pumpQueue(tester, seeded([]), canRate: true);
      await settle(tester);
      h.fail = Error(
        code: ErrorCode.ERROR_CODE_INVALID,
        detail: 'unknown track',
      );
      await tester.tap(find.byKey(const Key('star-2')));
      await settle(tester);
      expect(filled(), findsNothing);
      expect(find.textContaining('unknown track'), findsOneWidget);
      expect(h.rated, isEmpty);
    });
  });
}
