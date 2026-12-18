import 'dart:math' as math;

import 'package:fixnum/fixnum.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/domain/choreography.dart';
import 'package:kookbox_client/motion/queue_choreographer.dart';
import 'package:kookbox_client/features/motion_demo/kookbot_simulator.dart';
import 'package:kookbox_client/features/motion_demo/motion_demo_page.dart';
import 'package:kookbox_client/motion/choreographed_queue.dart';
import 'package:kookbox_client/motion/frame_clock.dart';
import 'package:kookbox_client/motion/motion_scope.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/state/room_state.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fakes.dart';

const frame = Duration(milliseconds: 16);

class Harness extends StatefulWidget {
  const Harness({super.key, required this.sim});

  final KookbotSimulator sim;

  @override
  State<Harness> createState() => HarnessState();
}

class HarnessState extends State<Harness> {
  late final choreographer = QueueChoreographer(QueueView.of(widget.sim.state));

  QueueView get view => choreographer.view;

  void step() => choreographer.push(
    QueueView.of(widget.sim.step()),
    live: widget.sim.lastWasLive,
  );

  @override
  void dispose() {
    choreographer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ChoreographedQueue(
    choreographer: choreographer,
    builder: (_, e, role, flash) =>
        DemoTile(entry: e, role: role, flash: flash),
  );
}

Widget app(
  Widget child, {
  bool reduced = false,
  double textScale = 1,
  Key? scope,
}) => ProviderScope(
  child: MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(
        disableAnimations: reduced,
        textScaler: TextScaler.linear(textScale),
      ),
      child: MotionScope(
        key: scope,
        child: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  ),
);

Map<String, double> tileTops(WidgetTester tester) {
  final origin = tester.getTopLeft(find.byType(ChoreographedQueue));
  return {
    for (final p in tester.widgetList<Positioned>(find.byType(Positioned)))
      if (p.key case ValueKey<String>(:final value)
          when value.startsWith('tile-'))
        value.substring(5):
            tester.getTopLeft(find.byKey(p.key!)).dy - origin.dy,
  };
}

List<String> expectedOrder(HarnessState h) => [
  if (h.view.nowPlaying != null) h.view.nowPlaying!.id,
  for (final e in h.view.queue) e.id,
];

void main() {
  testWidgets('no tile jumps under a 30 ms event burst', (tester) async {
    final key = GlobalKey<HarnessState>();
    await tester.pumpWidget(
      app(Harness(key: key, sim: KookbotSimulator(seed: 3))),
    );

    var prev = tileTops(tester);
    var steps = <String, double>{};
    var worstStep = 0.0, worstJerk = 0.0;
    var moved = 0;
    for (var f = 0; f < 190; f++) {
      if (f.isEven && f < 180) key.currentState!.step();
      await tester.pump(frame);
      final now = tileTops(tester);
      final nextSteps = <String, double>{};
      for (final MapEntry(:key, :value) in now.entries) {
        final before = prev[key];
        if (before == null) continue;
        final d = value - before;
        nextSteps[key] = d;
        if (d != 0) moved++;
        if (d.abs() > worstStep) worstStep = d.abs();
        final jerk = (d - (steps[key] ?? 0)).abs();
        if (jerk > worstJerk) worstJerk = jerk;
      }
      prev = now;
      steps = nextSteps;
    }
    expect(worstStep, lessThan(120), reason: 'a tile moved $worstStep px');
    expect(
      worstJerk,
      lessThan(32),
      reason: 'a tile changed speed by $worstJerk px/frame in one frame',
    );
    expect(moved, greaterThan(100));

    for (var i = 0; i < 120; i++) {
      await tester.pump(frame);
    }
    final h = key.currentState!;
    final tops = tileTops(tester);
    final live = expectedOrder(h);
    final ordered = [...live]..sort((a, b) => tops[a]!.compareTo(tops[b]!));
    expect(ordered, live);
    expect(tops.length, lessThanOrEqualTo(live.length + 3));
    expect(
      MotionScope.of(tester.element(find.byType(ChoreographedQueue)))
          .clock
          .hasListeners,
      isFalse,
    );
  });

  testWidgets('tiles cope with doubled text size', (tester) async {
    final key = GlobalKey<HarnessState>();
    await tester.pumpWidget(
      app(Harness(key: key, sim: KookbotSimulator(seed: 5)), textScale: 2),
    );
    for (var f = 0; f < 160; f++) {
      if (f.isEven && f < 120) key.currentState!.step();
      await tester.pump(frame);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('a queue moved under a new scope animates on its clock', (
    tester,
  ) async {
    final key = GlobalKey<HarnessState>();
    final sim = KookbotSimulator(seed: 3);
    await tester.pumpWidget(
      app(
        Harness(key: key, sim: sim),
        scope: const ValueKey(1),
      ),
    );
    for (var f = 0; f < 120; f++) {
      if (f.isEven) key.currentState!.step();
      await tester.pump(frame);
    }
    await tester.pumpWidget(
      app(
        Harness(key: key, sim: sim),
        scope: const ValueKey(2),
      ),
    );
    for (var f = 0; f < 40; f++) {
      if (f.isEven) key.currentState!.step();
      await tester.pump(frame);
    }
    for (var i = 0; i < 60; i++) {
      await tester.pump(frame);
    }
    final tops = tileTops(tester);
    final live = expectedOrder(key.currentState!);
    final ordered = [...live]..sort((a, b) => tops[a]!.compareTo(tops[b]!));
    expect(ordered, live);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion snaps positions and only fades', (tester) async {
    final key = GlobalKey<HarnessState>();
    final sim = KookbotSimulator(seed: 3);
    await tester.pumpWidget(app(Harness(key: key, sim: sim), reduced: true));
    for (var i = 0; i < 30; i++) {
      key.currentState!.step();
      await tester.pump(frame);
      for (final t in tester.widgetList<Transform>(
        find.descendant(
          of: find.byType(ChoreographedQueue),
          matching: find.byType(Transform),
        ),
      )) {
        expect(t.transform.entry(0, 0), closeTo(1, 1e-9));
        expect(t.transform.entry(1, 1), closeTo(1, 1e-9));
      }
      final tops = tileTops(tester);
      final live = expectedOrder(key.currentState!);
      final ordered = [...live]..sort((a, b) => tops[a]!.compareTo(tops[b]!));
      expect(ordered, live);
    }
    for (var i = 0; i < 30; i++) {
      await tester.pump(frame);
    }
  });

  testWidgets('narrow demo with large text lays out', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(360, 800),
              textScaler: TextScaler.linear(2),
            ),
            child: MotionScope(child: MotionDemoPage()),
          ),
        ),
      ),
    );
    await tester.pump(frame);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dragging the puck on a narrow page does not scroll', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: MotionScope(child: MotionDemoPage())),
      ),
    );
    final canvas = tester.getTopLeft(find.byKey(const Key('playground')));
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
    await tester.timedDragFrom(
      canvas + const Offset(160, 160),
      const Offset(0, -120),
      const Duration(milliseconds: 400),
    );
    await tester.pump(frame);
    expect(scroll.position.pixels, 0);
    for (var i = 0; i < 90; i++) {
      await tester.pump(frame);
    }
  });

  testWidgets('a swipe off the puck scrolls the narrow page', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: MotionScope(child: MotionDemoPage())),
      ),
    );
    final canvas = tester.getTopLeft(find.byKey(const Key('playground')));
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
    // One large first move passes the pan and scroll thresholds together.
    final gesture = await tester.startGesture(canvas + const Offset(20, 200));
    await tester.pump(frame);
    await gesture.moveBy(const Offset(0, -60));
    await tester.pump(frame);
    await gesture.moveBy(const Offset(0, -60));
    await tester.pump(frame);
    await gesture.up();
    await tester.pump(frame);
    expect(scroll.position.pixels, greaterThan(0));
    for (var i = 0; i < 90; i++) {
      await tester.pump(frame);
    }
  });

  testWidgets('the puck drags where it is after a clock change', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final page = GlobalKey();
    Widget host(Key scope) => ProviderScope(
      child: MaterialApp(
        home: MotionScope(
          key: scope,
          child: MotionDemoPage(key: page),
        ),
      ),
    );
    await tester.pumpWidget(host(const ValueKey(1)));
    final canvas = tester.getTopLeft(find.byKey(const Key('playground')));
    await tester.tapAt(canvas + const Offset(40, 180));
    for (var i = 0; i < 60; i++) {
      await tester.pump(frame);
    }
    // A new clock replaces the puck; move the new one off the old spot.
    await tester.pumpWidget(host(const ValueKey(2)));
    await tester.tapAt(canvas + const Offset(280, 60));
    for (var i = 0; i < 60; i++) {
      await tester.pump(frame);
    }
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
    final gesture = await tester.startGesture(canvas + const Offset(40, 180));
    await tester.pump(frame);
    await gesture.moveBy(const Offset(0, -60));
    await tester.pump(frame);
    await gesture.moveBy(const Offset(0, -60));
    await tester.pump(frame);
    await gesture.up();
    await tester.pump(frame);
    expect(scroll.position.pixels, greaterThan(0));
    for (var i = 0; i < 90; i++) {
      await tester.pump(frame);
    }
  });

  testWidgets('demo keeps its state across the layout breakpoint', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: MotionScope(child: MotionDemoPage())),
      ),
    );
    await tester.tap(find.byKey(const Key('sim-step')));
    await tester.tap(find.byKey(const Key('sim-step')));
    await tester.pump(frame);
    expect(find.text('2 events'), findsOneWidget);
    for (var i = 0; i < 40; i++) {
      await tester.pump(frame);
    }
    final tiles = find.byType(DemoTile).evaluate().length;
    tester.view.physicalSize = const Size(700, 1000);
    await tester.pump(frame);
    await tester.pump(frame);
    expect(find.text('2 events'), findsOneWidget);
    expect(find.byType(DemoTile).evaluate().length, tiles);
    for (var i = 0; i < 60; i++) {
      await tester.pump(frame);
    }
  });

  testWidgets('demo tiles keep doubled labels unclipped', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(2)),
            child: MotionScope(child: MotionDemoPage()),
          ),
        ),
      ),
    );
    for (var i = 0; i < 60; i++) {
      await tester.pump(frame);
    }
    final labels = tester.renderObjectList<RenderParagraph>(
      find.descendant(
        of: find.byType(DemoTile),
        matching: find.byType(RichText),
      ),
    );
    expect(labels, isNotEmpty);
    for (final p in labels) {
      expect(
        p.size.height,
        greaterThanOrEqualTo(p.getMaxIntrinsicHeight(p.size.width) - .5),
        reason: p.text.toPlainText(),
      );
    }
  });

  testWidgets('slow motion follows the page to a new clock', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final page = GlobalKey();
    final first = ManualFrameClock(), second = ManualFrameClock();
    Widget host(FrameClock clock) => ProviderScope(
      child: MaterialApp(
        home: MotionScope(
          key: ObjectKey(clock),
          clock: clock,
          child: MotionDemoPage(key: page),
        ),
      ),
    );
    await tester.pumpWidget(host(first));
    await tester.tap(find.byKey(const Key('toggle-Slow-mo')));
    await tester.pump();
    expect(first.timeScale, .2);
    await tester.pumpWidget(host(second));
    expect(first.timeScale, 1);
    expect(second.timeScale, .2);
  });

  testWidgets('demo page renders and survives a burst', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: MotionScope(child: MotionDemoPage())),
      ),
    );
    await tester.tap(find.byKey(const Key('playground')));
    await tester.tap(find.byKey(const Key('sim-burst')));
    for (var i = 0; i < 120; i++) {
      await tester.pump(frame);
    }
    await tester.tap(find.byKey(const Key('toggle-Reduced motion')));
    await tester.tap(find.byKey(const Key('sim-step')));
    for (var i = 0; i < 60; i++) {
      await tester.pump(frame);
    }
    expect(find.textContaining('events'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('scripted', () {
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

    Widget queue({
      double queuedExtent = 64,
      double gap = 6,
      int historyLimit = 3,
      bool reduced = false,
    }) => app(
      ChoreographedQueue(
        choreographer: c,
        queuedExtent: queuedExtent,
        gap: gap,
        historyLimit: historyLimit,
        builder: (_, e, role, flash) =>
            DemoTile(entry: e, role: role, flash: flash),
      ),
      reduced: reduced,
    );

    double tileHeight(WidgetTester tester, String id) =>
        tester.getSize(find.byKey(ValueKey('tile-$id'))).height;

    double contentHeight(WidgetTester tester, String id) => tester
        .getSize(
          find.descendant(
            of: find.byKey(ValueKey('tile-$id')),
            matching: find.byType(DemoTile),
          ),
        )
        .height;

    setUp(() {
      seq = 5;
      s = applyEvent(
        RoomState(roomId: 'main'),
        snapshotEvent(
          'main',
          seq,
          now: entry('np'),
          queue: [entry('a'), entry('b'), entry('c')],
        ),
      );
      c = QueueChoreographer(QueueView.of(s));
    });

    tearDown(() => c.dispose());

    testWidgets('events batched into one frame keep the retired tile', (
      tester,
    ) async {
      await tester.pumpWidget(queue());
      push(track('a'));
      push(queueEvent('main', ++seq, [removeOp('a')]));
      for (var i = 0; i < 60; i++) {
        await tester.pump(frame);
      }
      expect(tileHeight(tester, 'np'), closeTo(35, .01));
      expect(tileHeight(tester, 'a'), closeTo(96, .01));
    });

    testWidgets('a retiring tile paints at its animated height', (
      tester,
    ) async {
      await tester.pumpWidget(queue());
      push(track('a'));
      for (var i = 0; i < 8; i++) {
        await tester.pump(frame);
      }
      final h = tileHeight(tester, 'np');
      expect(h, greaterThan(40));
      expect(contentHeight(tester, 'np'), closeTo(h, .01));
      final grown = tileHeight(tester, 'a');
      expect(grown, inExclusiveRange(64, 96));
      expect(contentHeight(tester, 'a'), closeTo(grown, .01));
    });

    testWidgets('switching to reduced motion settles motion in flight', (
      tester,
    ) async {
      await tester.pumpWidget(queue());
      push(queueEvent('main', ++seq, [moveOp('c', 0), removeOp('b')]));
      for (var i = 0; i < 5; i++) {
        await tester.pump(frame);
      }
      await tester.pumpWidget(queue(reduced: true));
      await tester.pump(frame);
      final height = tester.getSize(find.byType(ChoreographedQueue)).height;
      await tester.pump(frame);
      expect(tester.getSize(find.byType(ChoreographedQueue)).height, height);
      final tops = tileTops(tester);
      expect(tops['c']! < tops['a']!, isTrue);
      expect(tops['a']! - tops['c']!, closeTo(64 + 6, .01));
      for (var i = 0; i < 20; i++) {
        await tester.pump(frame);
      }
      expect(tileTops(tester).containsKey('b'), isFalse);
    });

    testWidgets('an evicted history tile keeps its animated content size', (
      tester,
    ) async {
      await tester.pumpWidget(queue(historyLimit: 1));
      push(track('a'));
      push(queueEvent('main', ++seq, [removeOp('a')]));
      for (var i = 0; i < 2; i++) {
        await tester.pump(frame);
      }
      push(track('b'));
      push(queueEvent('main', ++seq, [removeOp('b')]));
      await tester.pump(frame);
      final h = tileHeight(tester, 'np');
      expect(h, greaterThan(60));
      expect(contentHeight(tester, 'np'), closeTo(h, .01));
      for (var i = 0; i < 40; i++) {
        await tester.pump(frame);
      }
      expect(tileTops(tester).containsKey('np'), isFalse);
    });

    testWidgets('a promotion with its refill never overlaps', (tester) async {
      await tester.pumpWidget(queue());
      push(track('a'));
      push(queueEvent('main', ++seq, [removeOp('a'), insertOp(2, entry('d'))]));
      for (var i = 0; i < 40; i++) {
        await tester.pump(frame);
        final tops = tileTops(tester);
        final order = ['a', 'b', 'c', 'd'];
        for (var k = 0; k + 1 < order.length; k++) {
          expect(
            tops[order[k]]! + tileHeight(tester, order[k]),
            lessThanOrEqualTo(tops[order[k + 1]]! + .5),
            reason: 'frame $i: ${order[k]} over ${order[k + 1]}',
          );
        }
      }
    });

    for (final (name, between, at) in [
      ('in one event', null, 1),
      ('in back-to-back events', 0, 1),
      for (final gap in [3, 8, 12, 20]) ('in events $gap frames apart', gap, 1),
      for (final gap in [0, 8, 15]) ('at one index $gap frames apart', gap, 0),
    ]) {
      testWidgets('insertions ahead of the queue $name never overlap', (
        tester,
      ) async {
        await tester.pumpWidget(queue());
        if (between == null) {
          push(
            queueEvent('main', ++seq, [
              insertOp(0, entry('x')),
              insertOp(1, entry('y')),
            ]),
          );
        } else {
          push(queueEvent('main', ++seq, [insertOp(0, entry('x'))]));
          for (var i = 0; i < between; i++) {
            await tester.pump(frame);
          }
          push(queueEvent('main', ++seq, [insertOp(at, entry('y'))]));
        }
        for (var i = 0; i < 40; i++) {
          await tester.pump(frame);
          expect(contentHeight(tester, 'x'), closeTo(64, .01));
          final tops = tileTops(tester);
          final order = at == 0
              ? ['np', 'y', 'x', 'a', 'b', 'c']
              : ['np', 'x', 'y', 'a', 'b', 'c'];
          for (var k = 0; k + 1 < order.length; k++) {
            expect(
              tops[order[k]]! + tileHeight(tester, order[k]),
              lessThanOrEqualTo(tops[order[k + 1]]! + .5),
              reason: 'frame $i: ${order[k]} over ${order[k + 1]}',
            );
          }
        }
        expect(tileHeight(tester, 'x'), closeTo(64, .01));
        expect(contentHeight(tester, 'x'), closeTo(64, .01));
      });
    }

    /// Fails if any two drawn tiles overlap, ordered by top.
    void expectNoOverlap(WidgetTester tester, String when) {
      // An opening tile shares its top with the next; shorter first.
      final tops = tileTops(tester).entries.toList()
        ..sort(
          (a, b) => a.value != b.value
              ? a.value.compareTo(b.value)
              : tileHeight(tester, a.key).compareTo(tileHeight(tester, b.key)),
        );
      for (var k = 0; k + 1 < tops.length; k++) {
        final (a, b) = (tops[k], tops[k + 1]);
        expect(
          a.value + tileHeight(tester, a.key),
          lessThanOrEqualTo(b.value + .5),
          reason: '$when: ${a.key} over ${b.key}',
        );
      }
    }

    testWidgets('staggered insertions at separate indices never overlap', (
      tester,
    ) async {
      await tester.pumpWidget(queue());
      push(queueEvent('main', ++seq, [insertOp(0, entry('x'))]));
      for (var i = 0; i < 15; i++) {
        await tester.pump(frame);
      }
      push(queueEvent('main', ++seq, [insertOp(2, entry('y'))]));
      for (var i = 0; i < 40; i++) {
        await tester.pump(frame);
        expectNoOverlap(tester, 'frame $i');
      }
    });

    testWidgets('a reconcile that removes and inserts never overlaps', (
      tester,
    ) async {
      await tester.pumpWidget(queue());
      c.push(
        QueueView(s.epoch, s.nowPlaying, [entry('b'), entry('x'), entry('c')]),
        live: false,
      );
      for (var i = 0; i < 40; i++) {
        await tester.pump(frame);
        final tops = tileTops(tester);
        final order = ['np', 'b', 'x', 'c'];
        for (var k = 0; k + 1 < order.length; k++) {
          expect(
            tops[order[k]]! + tileHeight(tester, order[k]),
            lessThanOrEqualTo(tops[order[k + 1]]! + .5),
            reason: 'frame $i: ${order[k]} over ${order[k + 1]}',
          );
        }
      }
    });

    testWidgets('a reorder keeps the scroll extent', (tester) async {
      await tester.pumpWidget(queue());
      final extent = tester.getSize(find.byType(ChoreographedQueue)).height;
      push(queueEvent('main', ++seq, [moveOp('c', 0)]));
      for (var i = 0; i < 40; i++) {
        await tester.pump(frame);
        expect(
          tester.getSize(find.byType(ChoreographedQueue)).height,
          closeTo(extent, .01),
        );
      }
    });

    testWidgets('a new gap eases in without a jump', (tester) async {
      await tester.pumpWidget(queue());
      var top = tileTops(tester)['c']!;
      await tester.pumpWidget(queue(gap: 16));
      for (var i = 0; i < 40; i++) {
        await tester.pump(frame);
        final now = tileTops(tester)['c']!;
        expect((now - top).abs(), lessThan(12), reason: 'frame $i');
        top = now;
      }
    });

    testWidgets('a reorder during an insertion keeps its height', (
      tester,
    ) async {
      await tester.pumpWidget(queue());
      push(queueEvent('main', ++seq, [insertOp(1, entry('x'))]));
      for (var i = 0; i < 25; i++) {
        await tester.pump(frame);
      }
      var h = tileHeight(tester, 'x');
      push(queueEvent('main', ++seq, [moveOp('x', 0)]));
      for (var i = 0; i < 40; i++) {
        await tester.pump(frame);
        final now = tileHeight(tester, 'x');
        expect(now, greaterThanOrEqualTo(h - .01), reason: 'frame $i');
        h = now;
      }
      expect(h, closeTo(64, .01));
    });

    for (final seed in [11, 23, 37, 41, 59]) {
      testWidgets('random insertions and removals never overlap ($seed)', (
        tester,
      ) async {
        await tester.pumpWidget(queue());
        final rng = math.Random(seed);
        var ids = ['a', 'b', 'c'];
        var n = 0;
        for (var step = 0; step < 60; step++) {
          if (ids.isNotEmpty && rng.nextDouble() < .4) {
            final id = ids.removeAt(rng.nextInt(ids.length));
            push(queueEvent('main', ++seq, [removeOp(id)]));
          } else {
            final id = 'r${n++}';
            final at = rng.nextInt(ids.length + 1);
            ids = [...ids]..insert(at, id);
            push(queueEvent('main', ++seq, [insertOp(at, entry(id))]));
          }
          for (var f = rng.nextInt(12); f >= 0; f--) {
            await tester.pump(frame);
            expectNoOverlap(tester, 'step $step');
          }
        }
      });
    }

    testWidgets('a sustained insertion burst keeps opening its tiles', (
      tester,
    ) async {
      await tester.pumpWidget(queue());
      for (var k = 0; k < 20; k++) {
        push(queueEvent('main', ++seq, [insertOp(k, entry('n$k'))]));
        await tester.pump(frame);
        await tester.pump(const Duration(milliseconds: 14));
      }
      expect(tileHeight(tester, 'n0'), greaterThan(60));
      for (var i = 0; i < 40; i++) {
        await tester.pump(frame);
      }
      for (var k = 0; k < 20; k++) {
        expect(tileHeight(tester, 'n$k'), closeTo(64, .01), reason: 'n$k');
      }
    });

    testWidgets('a historical removal holds a moving tile in place', (
      tester,
    ) async {
      await tester.pumpWidget(queue());
      push(queueEvent('main', ++seq, [moveOp('c', 0)]));
      for (var i = 0; i < 8; i++) {
        await tester.pump(frame);
      }
      final top = tileTops(tester)['c']!;
      c.push(
        QueueView(s.epoch, s.nowPlaying, [
          ...s.queue.where((e) => e.id != 'c'),
        ]),
        live: false,
      );
      for (var i = 0; i < 10 && tileTops(tester).containsKey('c'); i++) {
        await tester.pump(frame);
        expect(tileTops(tester)['c'], closeTo(top, 2));
      }
    });

    testWidgets('a resync that replaces the poll cancels its flash', (
      tester,
    ) async {
      await tester.pumpWidget(queue());
      push(
        Event(
          roomId: 'main',
          seq: Int64(++seq),
          pollStarted: PollStarted(entryId: 'b', poll: Poll()),
        ),
      );
      push(
        Event(
          roomId: 'main',
          seq: Int64(++seq),
          pollEnded: PollEnded(
            entryId: 'b',
            poll: Poll(outcome: PollOutcome.POLL_OUTCOME_KEPT),
          ),
        ),
      );
      await tester.pump(frame);
      c.push(
        QueueView(s.epoch, s.nowPlaying, [entry('a'), entry('b'), entry('c')]),
        live: false,
      );
      await tester.pump(frame);
      final tile = tester.widget<DemoTile>(
        find.descendant(
          of: find.byKey(const ValueKey('tile-b')),
          matching: find.byType(DemoTile),
        ),
      );
      expect(tile.flash, 0);
      for (var i = 0; i < 40; i++) {
        await tester.pump(frame);
      }
    });

    testWidgets('exiting tiles ignore pointers', (tester) async {
      await tester.pumpWidget(queue());
      push(queueEvent('main', ++seq, [removeOp('b')]));
      await tester.pump(frame);
      IgnorePointer ignore(String id) => tester.widget<IgnorePointer>(
        find
            .descendant(
              of: find.byKey(ValueKey('tile-$id')),
              matching: find.byType(IgnorePointer),
            )
            .first,
      );
      expect(ignore('b').ignoring, isTrue);
      expect(ignore('a').ignoring, isFalse);
      for (var i = 0; i < 40; i++) {
        await tester.pump(frame);
      }
    });

    testWidgets('a revived tile lays out at full size', (tester) async {
      await tester.pumpWidget(queue());
      push(queueEvent('main', ++seq, [removeOp('c')]));
      for (var i = 0; i < 20; i++) {
        await tester.pump(frame);
      }
      expect(tileHeight(tester, 'c'), lessThan(30));
      push(queueEvent('main', ++seq, [insertOp(0, entry('c'))]));
      await tester.pump(frame);
      expect(contentHeight(tester, 'c'), closeTo(64, .01));
      for (var i = 0; i < 40; i++) {
        await tester.pump(frame);
      }
      expect(tester.takeException(), isNull);
      expect(tileHeight(tester, 'c'), closeTo(64, .01));
    });

    testWidgets('a bulk tail removal shrinks the extent smoothly', (
      tester,
    ) async {
      await tester.pumpWidget(queue());
      double extent() => tester.getSize(find.byType(ChoreographedQueue)).height;
      final start = extent();
      push(queueEvent('main', ++seq, [removeOp('b'), removeOp('c')]));
      var prev = start, worst = 0.0;
      for (var i = 0; i < 60; i++) {
        await tester.pump(frame);
        worst = (extent() - prev).abs() > worst
            ? (extent() - prev).abs()
            : worst;
        prev = extent();
      }
      expect(start - prev, closeTo(2 * (64 + 6), .01));
      expect(worst, lessThan(20));
    });

    testWidgets('a new choreographer drops the old history', (tester) async {
      await tester.pumpWidget(queue());
      push(track('a'));
      for (var i = 0; i < 40; i++) {
        await tester.pump(frame);
      }
      expect(tileTops(tester).containsKey('np'), isTrue);
      final old = c;
      c = QueueChoreographer(QueueView('e9', entry('x'), [entry('y')]));
      await tester.pumpWidget(queue());
      for (var i = 0; i < 40; i++) {
        await tester.pump(frame);
      }
      expect(tileTops(tester).keys.toSet(), {'x', 'y'});
      old.dispose();
    });

    Future<(double, double)> promote(WidgetTester tester, bool live) async {
      await tester.pumpWidget(queue());
      c.push(
        QueueView(live ? s.epoch : 'e2', entry('a'), [entry('b'), entry('c')]),
        live: live,
      );
      var height = 0.0, scale = 0.0;
      for (var i = 0; i < 60; i++) {
        await tester.pump(frame);
        height = [height, tileHeight(tester, 'a')].reduce(math.max);
        final t = tester.widget<Transform>(
          find
              .descendant(
                of: find.byKey(const ValueKey('tile-a')),
                matching: find.byType(Transform),
              )
              .first,
        );
        scale = [scale, t.transform.entry(0, 0)].reduce(math.max);
      }
      return (height, scale);
    }

    testWidgets('a historical promotion does not overshoot', (tester) async {
      final (height, scale) = await promote(tester, false);
      expect(height, closeTo(96, .01));
      expect(scale, closeTo(1, 1e-9));
    });

    testWidgets('a live promotion bounces', (tester) async {
      final (_, scale) = await promote(tester, true);
      expect(scale, greaterThan(1.03));
    });

    testWidgets('a historical removal only fades', (tester) async {
      await tester.pumpWidget(queue());
      c.push(
        QueueView(s.epoch, s.nowPlaying, [entry('a'), entry('c')]),
        live: false,
      );
      await tester.pump(frame);
      await tester.pump(frame);
      expect(tileHeight(tester, 'b'), closeTo(64, .01));
      for (var i = 0; i < 30; i++) {
        await tester.pump(frame);
      }
      expect(tileTops(tester).containsKey('b'), isFalse);
    });

    testWidgets('a historical removal stops an insertion in flight', (
      tester,
    ) async {
      await tester.pumpWidget(queue());
      push(queueEvent('main', ++seq, [insertOp(0, entry('x'))]));
      for (var i = 0; i < 12; i++) {
        await tester.pump(frame);
      }
      final h = tileHeight(tester, 'x');
      expect(h, inExclusiveRange(0, 64));
      c.push(
        QueueView(s.epoch, s.nowPlaying, [
          ...s.queue.where((e) => e.id != 'x'),
        ]),
        live: false,
      );
      for (var i = 0; i < 10 && tileTops(tester).containsKey('x'); i++) {
        await tester.pump(frame);
        expect(tileHeight(tester, 'x'), closeTo(h, 2));
      }
    });

    testWidgets('layout changes reconcile without a room event', (
      tester,
    ) async {
      await tester.pumpWidget(queue());
      await tester.pumpWidget(queue(queuedExtent: 80));
      for (var i = 0; i < 60; i++) {
        await tester.pump(frame);
      }
      expect(tileHeight(tester, 'a'), closeTo(80, .01));
      final tops = tileTops(tester);
      expect(tops['b']! - tops['a']!, closeTo(80 + 6, .01));
    });
  });
}
