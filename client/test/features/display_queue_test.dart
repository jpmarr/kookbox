import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/domain/choreography.dart';
import 'package:kookbox_client/features/display/display_queue.dart';
import 'package:kookbox_client/features/room/play_queue.dart' show liveStep;
import 'package:kookbox_client/motion/content_morph.dart';
import 'package:kookbox_client/motion/queue_choreographer.dart';
import 'package:kookbox_client/net/room_connection.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/state/room_state.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fakes.dart';
import '../support/skinned.dart';

const room = 'main';
const frame = Duration(milliseconds: 16);

QueueEntry song(String id, {String title = ''}) =>
    entry(id, title: title)..track.durationMs = 180000;

class Host extends StatefulWidget {
  const Host({super.key, required this.initial});

  final RoomState initial;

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
  final progress = ValueNotifier(.3);
  var seq = 1;

  @override
  void dispose() {
    choreographer.dispose();
    progress.dispose();
    super.dispose();
  }

  void change(String from, String to) {
    for (final e in [
      Event(
        roomId: room,
        seq: Int64(++seq),
        trackChanged: TrackChanged(
          entry: view.room.queue.firstWhere((e) => e.id == to),
          previous: TrackEnding(entryId: from),
        ),
      ),
      queueEvent(room, ++seq, [removeOp(to)]),
    ]) {
      final next = RoomView(
        LinkStatus.live,
        applyEvent(view.room, e),
        serverOffsetMs: 0,
      );
      choreographer.push(QueueView.of(next.room), live: liveStep(view, next));
      view = next;
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: DisplayQueue(
      view: view,
      choreographer: choreographer,
      elapsedMs: 54000,
      progress: progress,
      serverNow: () => 100000,
    ),
  );
}

RoomState seeded(List<QueueEntry> queue) => applyEvent(
  RoomState(roomId: room),
  Event(
    roomId: room,
    seq: Int64(1),
    snapshot: Snapshot(
      epoch: 'e1',
      nowPlaying: song('np'),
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

Future<HostState> pumpDisplayQueue(
  WidgetTester tester,
  List<QueueEntry> queue, {
  required String skin,
  bool reduced = false,
}) async {
  tester.view
    ..physicalSize = const Size(1010, 1200)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final key = GlobalKey<HostState>();
  await pumpSkinned(
    tester,
    Host(key: key, initial: seeded(queue)),
    skin: skin,
    reduced: reduced,
  );
  await settle(tester);
  return key.currentState!;
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 60; i++) {
    await tester.pump(frame);
  }
}

final nowPlayingFrame = find.byKey(const ValueKey('now-playing-frame'));

void main() {
  for (final skin in skinIds) {
    testWidgets('$skin: the frame stays still while the content morphs', (
      tester,
    ) async {
      final h = await pumpDisplayQueue(tester, [
        song('a'),
        song('b'),
        song('c'),
      ], skin: skin);
      h.change('np', 'a');
      await settle(tester);
      h.change('a', 'b');
      await tester.pump();
      expect(nowPlayingFrame, findsOneWidget);
      final top = tester.getTopLeft(nowPlayingFrame).dy;
      var morphed = false;
      for (var i = 0; i < 40 && nowPlayingFrame.evaluate().isNotEmpty; i++) {
        expect(tester.getTopLeft(nowPlayingFrame).dy, closeTo(top, .01));
        morphed |= find.byType(MorphLayer).evaluate().isNotEmpty;
        await tester.pump(frame);
      }
      expect(morphed, isTrue);
      expect(tester.takeException(), isNull);
      await settle(tester);
      expect(nowPlayingFrame, findsNothing);
      expect(find.text('Song b'), findsOneWidget);
    });

    testWidgets('$skin: reduced motion crossfades without morphing', (
      tester,
    ) async {
      final h = await pumpDisplayQueue(
        tester,
        [song('a'), song('b')],
        skin: skin,
        reduced: true,
      );
      h.change('np', 'a');
      await tester.pump();
      var framed = false;
      for (var i = 0; i < 40; i++) {
        framed |= nowPlayingFrame.evaluate().isNotEmpty;
        expect(find.byType(MorphLayer), findsNothing);
        await tester.pump(frame);
      }
      expect(framed, isTrue);
      expect(tester.takeException(), isNull);
      expect(find.text('Song a'), findsOneWidget);
    });

    testWidgets('$skin: the frame lands on a taller hero without a jump', (
      tester,
    ) async {
      final h = await pumpDisplayQueue(tester, [
        song('a', title: 'A Remarkably Long Song Title That Keeps Going')
          ..dedication =
              'For everyone on the third floor who stayed late to ship the '
              'release and then stayed later still to fix what it broke.',
        song('b'),
      ], skin: skin);
      final before = tester.getSize(find.byKey(const ValueKey('tile-np')));
      h.change('np', 'a');
      await tester.pump();
      var last = 0.0;
      while (nowPlayingFrame.evaluate().isNotEmpty) {
        last = tester.getSize(nowPlayingFrame).height;
        await tester.pump(frame);
      }
      await settle(tester);
      final after = tester.getSize(find.byKey(const ValueKey('tile-a')));
      expect(after.height, greaterThan(before.height + 10));
      expect(last, closeTo(after.height, 1));
    });

    testWidgets('$skin: reduced motion lands on the new hero from the start', (
      tester,
    ) async {
      final h = await pumpDisplayQueue(
        tester,
        [
          song('a')
            ..dedication =
                'For everyone on the third floor who stayed late to ship the '
                'release and then stayed later still to fix what it broke.',
        ],
        skin: skin,
        reduced: true,
      );
      h.change('np', 'a');
      await tester.pump();
      final first = tester.getSize(nowPlayingFrame).height;
      await settle(tester);
      final settled = tester.getSize(find.byKey(const ValueKey('tile-a')));
      expect(first, closeTo(settled.height, 1));
    });

    testWidgets('$skin: emptying the queue leaves the header where it lands', (
      tester,
    ) async {
      final h = await pumpDisplayQueue(tester, [song('a')], skin: skin);
      h.change('np', 'a');
      await tester.pump();
      final header = find.byKey(const ValueKey('queue-header'));
      var last = 0.0;
      while (nowPlayingFrame.evaluate().isNotEmpty) {
        last = tester.getTopLeft(header).dy;
        await tester.pump(frame);
      }
      await settle(tester);
      expect(find.text('UP NEXT · NOTHING QUEUED'), findsOneWidget);
      expect(tester.getTopLeft(header).dy, closeTo(last, .5));
    });
  }
}
