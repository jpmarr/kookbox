import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/domain/choreography.dart';
import 'package:kookbox_client/features/motion_demo/kookbot_simulator.dart';
import 'package:kookbox_client/features/motion_demo/motion_demo_page.dart';
import 'package:kookbox_client/motion/choreographed_queue.dart';
import 'package:kookbox_client/motion/motion_scope.dart';
import 'package:material_ui/material_ui.dart';

const frame = Duration(milliseconds: 16);

class Harness extends StatefulWidget {
  const Harness({super.key, required this.sim});

  final KookbotSimulator sim;

  @override
  State<Harness> createState() => HarnessState();
}

class HarnessState extends State<Harness> {
  late QueueView view = QueueView.of(widget.sim.state);
  late Choreography choreography = Choreography(view, const []);

  void step() {
    final next = QueueView.of(widget.sim.step());
    setState(() {
      choreography = choreograph(view, next, live: widget.sim.lastWasLive);
      view = next;
    });
  }

  @override
  Widget build(BuildContext context) => ChoreographedQueue(
    choreography: choreography,
    builder: (_, e, role, flash) =>
        DemoTile(entry: e, role: role, flash: flash),
  );
}

Widget app(Widget child, {bool reduced = false}) => ProviderScope(
  child: MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduced),
      child: MotionScope(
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
    var worst = 0.0;
    var moved = 0;
    for (var f = 0; f < 190; f++) {
      if (f.isEven && f < 180) key.currentState!.step();
      await tester.pump(frame);
      final now = tileTops(tester);
      for (final MapEntry(:key, :value) in now.entries) {
        final before = prev[key];
        if (before == null) continue;
        final d = (value - before).abs();
        if (d > 0) moved++;
        if (d > worst) worst = d;
      }
      prev = now;
    }
    expect(worst, lessThan(48), reason: 'a tile moved $worst px in one frame');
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
        expect(t.transform.getMaxScaleOnAxis(), closeTo(1, 1e-9));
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
}
