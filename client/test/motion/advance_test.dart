import 'dart:math' as math;

import 'package:fixnum/fixnum.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/domain/choreography.dart';
import 'package:kookbox_client/features/motion_demo/motion_demo_page.dart';
import 'package:kookbox_client/motion/choreographed_queue.dart';
import 'package:kookbox_client/motion/content_morph.dart';
import 'package:kookbox_client/motion/motion_scope.dart';
import 'package:kookbox_client/motion/queue_choreographer.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/state/room_state.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fakes.dart';

const frame = Duration(milliseconds: 16);
const played = 35.0, queued = 64.0, playing = 96.0;

class Layer extends StatelessWidget {
  const Layer(this.entry, this.role, this.layer, {super.key});

  final QueueEntry entry;
  final TileRole role;
  final TileLayer layer;

  @override
  Widget build(BuildContext context) {
    if (layer == TileLayer.surface) return const ColoredBox(color: Colors.blue);
    final big = role == TileRole.playing;
    return Align(
      alignment: Alignment.topLeft,
      child: Padding(
        padding: EdgeInsets.all(big ? 12 : 4),
        child: MorphTag(
          slot: MorphSlot.title,
          child: Text(
            entry.track.title,
            style: TextStyle(fontSize: big ? 20 : 10),
          ),
        ),
      ),
    );
  }
}

void main() {
  late RoomState s;
  late QueueChoreographer c;
  var seq = 5;

  void push(Event e) {
    s = applyEvent(s, e);
    c.push(QueueView.of(s));
  }

  Event track(String id) => Event(
    roomId: 'main',
    seq: Int64(++seq),
    trackChanged: TrackChanged(
      entry: entry(id),
      previous: s.nowPlaying == null
          ? null
          : TrackEnding(entryId: s.nowPlaying!.id),
    ),
  );

  Widget queue({bool reduced = false, bool layers = true}) => ProviderScope(
    child: MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: MotionScope(
          child: Scaffold(
            body: SingleChildScrollView(
              child: ChoreographedQueue(
                choreographer: c,
                historyExtent: played,
                queuedExtent: queued,
                playingExtent: playing,
                gap: 0,
                queueHeader: const Text('Up next'),
                queueHeaderExtent: 40,
                builder: (_, e, role, flash) =>
                    DemoTile(entry: e, role: role, flash: flash),
                layerBuilder: layers
                    ? (_, e, role, layer, _, _) => Layer(e, role, layer)
                    : null,
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Rect rectOf(WidgetTester tester, Key key) {
    final origin = tester.getTopLeft(find.byType(ChoreographedQueue));
    return tester.getRect(find.byKey(key)).shift(-origin);
  }

  Rect tile(WidgetTester tester, String id) =>
      rectOf(tester, ValueKey('tile-$id'));

  bool advancing(WidgetTester tester) =>
      find.byKey(const ValueKey('now-playing-frame')).evaluate().isNotEmpty;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 80; i++) {
      await tester.pump(frame);
    }
  }

  /// Plays [n] tracks through, so the played list is full.
  Future<void> warm(WidgetTester tester, int n) async {
    for (var i = 0; i < n; i++) {
      final next = s.queue.first.id;
      push(track(next));
      push(queueEvent('main', ++seq, [removeOp(next)]));
      await settle(tester);
    }
  }

  setUp(() {
    seq = 5;
    s = applyEvent(
      RoomState(roomId: 'main'),
      snapshotEvent(
        'main',
        seq,
        now: entry('np'),
        queue: [for (final id in 'abcdefghij'.split('')) entry(id)],
      ),
    );
    c = QueueChoreographer(QueueView.of(s));
  });

  tearDown(() => c.dispose());

  testWidgets('the list moves at a constant speed under a still frame', (
    tester,
  ) async {
    await tester.pumpWidget(queue());
    await warm(tester, 3);
    final frameTops = <double>[];
    final tops = <String, List<double>>{'e': [], 'f': [], 'g': []};
    push(track('d'));
    await tester.pump();
    while (advancing(tester)) {
      frameTops.add(rectOf(tester, const ValueKey('now-playing-frame')).top);
      for (final id in tops.keys) {
        tops[id]!.add(tile(tester, id).top);
      }
      await tester.pump(frame);
    }
    expect(frameTops.length, greaterThan(20));
    expect(frameTops.toSet().length, 1, reason: 'the frame never moves');
    for (final MapEntry(key: id, value: ys) in tops.entries) {
      final steps = [for (var i = 1; i < ys.length; i++) ys[i] - ys[i - 1]];
      final inner = steps.sublist(1, steps.length - 1);
      final speed = inner.reduce((a, b) => a + b) / inner.length;
      expect(speed, lessThan(0), reason: '$id moves up');
      for (final d in inner) {
        expect(d, closeTo(speed, .05), reason: '$id moves linearly');
      }
    }
    await settle(tester);
    expect(tile(tester, 'd').top, playedLimit * played);
    expect(tile(tester, 'd').height, playing);
    expect(tile(tester, 'e').top, playedLimit * played + playing + 40);
  });

  testWidgets('the frame eases down while the played list builds up', (
    tester,
  ) async {
    await tester.pumpWidget(queue());
    push(track('a'));
    await tester.pump();
    final ys = <double>[];
    while (advancing(tester)) {
      ys.add(rectOf(tester, const ValueKey('now-playing-frame')).top);
      await tester.pump(frame);
    }
    expect(ys.first, lessThan(1));
    expect(ys.last, closeTo(played, 1.5));
    for (var i = 1; i < ys.length; i++) {
      expect(ys[i], greaterThanOrEqualTo(ys[i - 1]));
    }
  });

  testWidgets('the incoming tile never reaches past the next row', (
    tester,
  ) async {
    await tester.pumpWidget(queue());
    await warm(tester, 3);
    push(track('d'));
    await tester.pump();
    var frames = 0;
    while (advancing(tester)) {
      expect(
        tile(tester, 'd').bottom,
        lessThanOrEqualTo(tile(tester, 'e').top + .01),
      );
      frames++;
      await tester.pump(frame);
    }
    expect(frames, greaterThan(20));
  });

  testWidgets('the morph runs during the change and nothing pops after', (
    tester,
  ) async {
    await tester.pumpWidget(queue());
    await warm(tester, 1);
    push(track('b'));
    await tester.pump();
    await tester.pump(frame * 5);
    expect(find.byType(MorphLayer), findsNWidgets(2));
    while (advancing(tester)) {
      await tester.pump(frame);
    }
    expect(find.byType(MorphLayer), findsNothing);
    for (var i = 0; i < 60; i++) {
      for (final t in tester.widgetList<Transform>(
        find.descendant(
          of: find.byType(ChoreographedQueue),
          matching: find.byType(Transform),
        ),
      )) {
        expect(t.transform.getMaxScaleOnAxis(), closeTo(1, 1e-9));
      }
      await tester.pump(frame);
    }
  });

  testWidgets('a queue update during the change does not cut it short', (
    tester,
  ) async {
    await tester.pumpWidget(queue());
    await warm(tester, 3);
    push(track('d'));
    await tester.pump();
    await tester.pump(frame * 4);
    push(queueEvent('main', ++seq, [removeOp('d')]));
    await tester.pump(frame);
    expect(advancing(tester), isTrue);
  });

  testWidgets('the server refill after a change keeps it running smoothly', (
    tester,
  ) async {
    await tester.pumpWidget(queue());
    await warm(tester, 3);
    push(track('d'));
    push(queueEvent('main', ++seq, [removeOp('d')]));
    await tester.pump();
    await tester.pump(frame * 3);
    var before = {
      for (final id in ['e', 'f', 'g']) id: tile(tester, id).top,
    };
    push(
      queueEvent('main', ++seq, [insertOp(s.queue.length, entry('refill'))]),
    );
    push(queueEvent('main', ++seq, [insertOp(1, entry('req'))]));
    var frames = 0;
    while (advancing(tester)) {
      await tester.pump(frame);
      if (!advancing(tester)) break;
      frames++;
      for (final id in ['e', 'f', 'g']) {
        final y = tile(tester, id).top;
        expect((y - before[id]!).abs(), lessThan(12), reason: '$id jumped');
        before[id] = y;
      }
      final req = tile(tester, 'req');
      expect(req.top, greaterThanOrEqualTo(tile(tester, 'e').bottom - .5));
      expect(tile(tester, 'f').top, greaterThanOrEqualTo(req.bottom - .5));
    }
    expect(frames, greaterThan(15), reason: 'the refill did not cut it short');
    await settle(tester);
    final v = c.view;
    final live = [
      for (final e in v.history) e.id,
      v.nowPlaying!.id,
      for (final e in v.queue) e.id,
    ];
    final ys = {for (final id in live) id: tile(tester, id).top};
    expect([...live]..sort((a, b) => ys[a]!.compareTo(ys[b]!)), live);
  });

  testWidgets('a change mid-way starts from where the tiles are drawn', (
    tester,
  ) async {
    await tester.pumpWidget(queue());
    await warm(tester, 3);
    push(track('d'));
    push(queueEvent('main', ++seq, [removeOp('d')]));
    await tester.pump();
    await tester.pump(frame * 12);
    final before = tile(tester, 'g').top;
    final frameTop = rectOf(tester, const ValueKey('now-playing-frame')).top;
    push(track('e'));
    push(queueEvent('main', ++seq, [removeOp('e')]));
    await tester.pump();
    expect(tile(tester, 'g').top, closeTo(before, 12));
    expect(
      rectOf(tester, const ValueKey('now-playing-frame')).top,
      closeTo(frameTop, .01),
    );
  });

  testWidgets('the oldest played row fades out during the change', (
    tester,
  ) async {
    await tester.pumpWidget(queue());
    await warm(tester, 3);
    push(track('d'));
    push(queueEvent('main', ++seq, [removeOp('d')]));
    await tester.pump();
    await tester.pump(frame * 4);
    expect(advancing(tester), isTrue);
    expect(tile(tester, 'a').height, greaterThan(0));
  });

  testWidgets('a new entry promoted before it is drawn still changes', (
    tester,
  ) async {
    await tester.pumpWidget(queue());
    await warm(tester, 3);
    push(track('d'));
    push(queueEvent('main', ++seq, [removeOp('d')]));
    await tester.pump();
    await tester.pump(frame * 4);
    push(queueEvent('main', ++seq, [insertOp(0, entry('x'))]));
    push(track('x'));
    push(queueEvent('main', ++seq, [removeOp('x')]));
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(tile(tester, 'x').height, playing);
  });

  testWidgets('a second change mid-way lands every tile in order', (
    tester,
  ) async {
    await tester.pumpWidget(queue());
    await warm(tester, 3);
    push(track('d'));
    push(queueEvent('main', ++seq, [removeOp('d')]));
    await tester.pump();
    await tester.pump(frame * 10);
    push(track('e'));
    push(queueEvent('main', ++seq, [removeOp('e')]));
    await tester.pump();
    await tester.pump(frame * 5);
    push(queueEvent('main', ++seq, [insertOp(2, entry('z'))]));
    await settle(tester);
    final v = c.view;
    final live = [
      for (final e in v.history) e.id,
      v.nowPlaying!.id,
      for (final e in v.queue) e.id,
    ];
    expect(live, ['c', 'd', 'e', 'f', 'g', 'z', 'h', 'i', 'j']);
    final ys = {for (final id in live) id: tile(tester, id).top};
    final ordered = [...live]..sort((a, b) => ys[a]!.compareTo(ys[b]!));
    expect(ordered, live);
    expect(tile(tester, 'e').height, playing);
    for (final gone in ['np', 'a', 'b']) {
      expect(find.byKey(ValueKey('tile-$gone')), findsNothing);
    }
  });

  testWidgets('reduced motion crossfades without morphing', (tester) async {
    await tester.pumpWidget(queue(reduced: true));
    await warm(tester, 3);
    push(track('d'));
    await tester.pump();
    await tester.pump(frame);
    expect(advancing(tester), isTrue);
    expect(find.byType(MorphLayer), findsNothing);
    expect(tile(tester, 'e').top, playedLimit * played + playing + 40);
    await settle(tester);
    expect(advancing(tester), isFalse);
  });

  testWidgets('without layers a track change keeps the old motion', (
    tester,
  ) async {
    await tester.pumpWidget(queue(layers: false));
    push(track('a'));
    await tester.pump();
    await tester.pump(frame);
    expect(advancing(tester), isFalse);
  });

  testWidgets('an empty artist is not tagged; a cut-off title is no line', (
    tester,
  ) async {
    final group = MorphGroup()..partner = MorphGroup();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MorphScope(
          group: group,
          child: Column(
            children: [
              const MorphTag(
                slot: MorphSlot.artist,
                chars: 0,
                child: Text('4:00'),
              ),
              SizedBox(
                width: 40,
                child: MorphTag(
                  slot: MorphSlot.title,
                  child: Text(
                    'A rather long title',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    expect(group[MorphSlot.artist], isNull);
    expect(group[MorphSlot.title]!.plainLine, isFalse);
  });

  group('placeMorphs', () {
    final title = Morph(
      from: Rect.fromLTWH(100, 20, 200, 24),
      to: Rect.fromLTWH(40, 4, 60, 12),
      fromWidth: 200,
      toWidth: 60,
    );
    final artist = Morph(
      from: Rect.fromLTWH(100, 50, 80, 16),
      to: Rect.fromLTWH(110, 4, 40, 8),
    );

    test('starts and ends on the two layouts', () {
      final a = placeMorphs({MorphSlot.title: title}, 0);
      expect(a[MorphSlot.title], (dx: 100.0, dy: 20.0, scale: 1.0));
      final b = placeMorphs({MorphSlot.title: title}, 1);
      expect(b[MorphSlot.title], (dx: 40.0, dy: 4.0, scale: .5));
    });

    test('the artist keeps clear of the title end throughout', () {
      double? last;
      for (var i = 0; i <= 100; i++) {
        final k = i / 100;
        final at = placeMorphs({
          MorphSlot.title: title,
          MorphSlot.artist: artist,
        }, k);
        final x = at[MorphSlot.artist]!.dx;
        if (last != null) expect((x - last).abs(), lessThan(4));
        last = x;
      }
      final end = placeMorphs({
        MorphSlot.title: title,
        MorphSlot.artist: artist,
      }, 1);
      expect(end[MorphSlot.artist]!.dx, 110);
    });

    test('a degenerate source rect does not scale to infinity', () {
      final at = placeMorphs({
        MorphSlot.art: Morph(from: Rect.zero, to: Rect.fromLTWH(0, 0, 9, 9)),
      }, .5);
      expect(at[MorphSlot.art]!.scale, 1);
      expect(math.max(0, at[MorphSlot.art]!.dx), 0);
    });
  });
}
