import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/fx/fx_cue.dart';
import 'package:kookbox_client/fx/fx_game.dart';
import 'package:kookbox_client/fx/fx_host.dart';
import 'package:kookbox_client/fx/weather.dart';
import 'package:kookbox_client/motion/fx_level.dart';
import 'package:kookbox_client/motion/motion_scope.dart';
import 'package:kookbox_client/skin/skin.dart';
import 'package:material_ui/material_ui.dart';

const palette = FxPalette(
  ink: Colors.white,
  accent: Colors.pink,
  accentAlt: Colors.orange,
  keep: Colors.green,
  danger: Colors.red,
  balloon: Colors.yellow,
);

FxHostState host(WidgetTester tester) =>
    tester.state<FxHostState>(find.byType(FxHost));

Future<void> frames(WidgetTester tester, Duration total) async {
  const step = Duration(milliseconds: 16);
  for (var t = Duration.zero; t < total; t += step) {
    await tester.pump(step);
  }
}

void main() {
  group('budget', () {
    test('grants up to the cap and takes back what is released', () {
      final b = FxBudget(100);
      expect(b.take(60), 60);
      expect(b.take(60), 40);
      expect(b.take(10), 0);
      b.release(50);
      expect(b.live, 50);
      expect(b.take(10), 10);
      b.release(500);
      expect(b.live, 0);
    });

    test('one-shots never eat the weather reserve', () {
      final b = FxBudget(100)..reserve = 70;
      expect(b.take(50), 30);
      expect(b.take(80, weather: true), 70);
      expect(b.take(1, weather: true), 0);
      b.release(30);
      expect(b.take(40), 30);
      b.release(70, weather: true);
      expect(b.live, 30);
    });

    test('nothing plays at off, and lite is lighter than full', () {
      for (final count in [
        FxCounts.burst,
        FxCounts.confetti,
        FxCounts.hearts,
        FxCounts.tears,
        FxCounts.snow,
        FxCounts.petals,
        FxCounts.cap,
      ]) {
        expect(count(FxLevel.off), 0);
        expect(count(FxLevel.lite), lessThan(count(FxLevel.full)));
      }
      expect(
        FxCounts.snow(FxLevel.full) + FxCounts.burst(FxLevel.full),
        lessThanOrEqualTo(FxCounts.cap(FxLevel.full)),
      );
    });
  });

  group('particles', () {
    test('fall under gravity, fade out and report when all are spent', () {
      final p = Particles(3);
      for (var i = 0; i < 3; i++) {
        p
          ..life[i] = 1.0 + i
          ..vx[i] = 10;
      }
      expect(p.step(.5, gravity: 100), 3);
      expect(p.vy[0], closeTo(50, 1e-6));
      expect(p.x[0], closeTo(5, 1e-3));
      expect(p.alpha(0), 1);
      expect(p.step(.6), 2);
      expect(p.alpha(0), 0);
      expect(p.step(1), 1);
      expect(p.step(1), 0);
    });

    test('drag slows a particle without reversing it', () {
      final p = Particles(1)
        ..life[0] = 10
        ..vx[0] = 100;
      p.step(1, drag: 2);
      expect(p.vx[0], closeTo(100 * math.exp(-2), 1e-3));
      expect(p.vx[0], greaterThan(0));
    });
  });

  group('host', () {
    Future<void> pumpHost(
      WidgetTester tester, {
      FxLevel level = FxLevel.full,
      Set<FxSlot> weather = const {},
      VoidCallback? onTap,
    }) => tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: MotionScope(
            child: FxHost(
              level: level,
              palette: palette,
              weather: weather,
              still: (_, slot) => SizedBox(key: Key('still-${slot.name}')),
              child: Center(
                child: ElevatedButton(
                  onPressed: onTap,
                  child: const Text('tap'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    testWidgets('no game runs until a cue plays, and it unmounts when idle', (
      tester,
    ) async {
      await pumpHost(tester);
      expect(find.byType(GameWidget<FxGame>), findsNothing);
      host(tester).emit(const WinBurst(Offset(200, 200), Colors.red));
      await tester.pump();
      expect(host(tester).overGame, isNotNull);
      await frames(tester, const Duration(milliseconds: 300));
      expect(host(tester).overGame!.active.value, greaterThan(0));
      expect(host(tester).particles, greaterThan(0));
      await frames(tester, const Duration(seconds: 2));
      expect(host(tester).overGame?.active.value ?? 0, 0);
      expect(host(tester).particles, 0);
      await tester.pump(FxHostState.idleUnmount);
      await tester.pump();
      expect(host(tester).overGame, isNull);
    });

    testWidgets('a cue during the idle wait keeps the layer', (tester) async {
      await pumpHost(tester);
      host(tester).emit(const Hearts(Offset(100, 100)));
      await frames(tester, const Duration(seconds: 3));
      final game = host(tester).overGame;
      await tester.pump(const Duration(seconds: 1));
      host(tester).emit(const Confetti(Offset(100, 100)));
      await tester.pump(const Duration(seconds: 1, milliseconds: 500));
      expect(host(tester).overGame, same(game));
    });

    testWidgets('effects off plays nothing and shows the still weather', (
      tester,
    ) async {
      await pumpHost(tester, level: FxLevel.off, weather: {FxSlot.snow});
      host(tester).emit(const Confetti(Offset(100, 100)));
      await tester.pump();
      expect(host(tester).overGame, isNull);
      expect(host(tester).underGame, isNull);
      expect(find.byKey(const Key('still-snow')), findsOneWidget);
      expect(FxScope.busOf(tester.element(find.text('tap'))), isNull);
    });

    testWidgets('weather runs under the UI and follows the level', (
      tester,
    ) async {
      await pumpHost(tester, weather: {FxSlot.snow, FxSlot.petals});
      await frames(tester, const Duration(milliseconds: 100));
      final under = host(tester).underGame!;
      expect(under.children.whereType<SnowField>(), hasLength(1));
      expect(under.children.whereType<PetalField>(), hasLength(1));
      expect(
        host(tester).particles,
        FxCounts.snow(FxLevel.full) + FxCounts.petals(FxLevel.full),
      );
      await pumpHost(tester, level: FxLevel.lite, weather: {FxSlot.snow});
      await frames(tester, const Duration(milliseconds: 100));
      expect(host(tester).underGame, isNot(same(under)));
      expect(host(tester).particles, FxCounts.snow(FxLevel.lite));
      expect(find.byKey(const Key('still-snow')), findsNothing);
    });

    testWidgets('toggling weather hands its particles back', (tester) async {
      for (var i = 0; i < 3; i++) {
        await pumpHost(tester, weather: {FxSlot.snow});
        await frames(tester, const Duration(milliseconds: 50));
        expect(host(tester).particles, FxCounts.snow(FxLevel.full));
        await pumpHost(tester);
        await frames(tester, const Duration(milliseconds: 50));
        expect(host(tester).particles, 0);
      }
      host(tester).emit(const Confetti(Offset(100, 100)));
      await frames(tester, const Duration(milliseconds: 50));
      expect(host(tester).particles, FxCounts.confetti(FxLevel.full));
    });

    testWidgets('weather keeps its share while one-shots are busy', (
      tester,
    ) async {
      await pumpHost(tester);
      for (var i = 0; i < 12; i++) {
        host(tester).emit(const Confetti(Offset(100, 100)));
      }
      await frames(tester, const Duration(milliseconds: 50));
      await pumpHost(tester, weather: {FxSlot.snow});
      await frames(tester, const Duration(milliseconds: 50));
      final snow = host(tester).underGame!.children.whereType<SnowField>();
      expect(snow.single.p.count, FxCounts.snow(FxLevel.full));
      await frames(tester, const Duration(seconds: 3));
      expect(
        host(tester).particles,
        lessThanOrEqualTo(FxCounts.cap(FxLevel.full)),
      );
    });

    testWidgets('manual time freezes weather until it is stepped', (
      tester,
    ) async {
      FxGame.manualTime = true;
      addTearDown(() => FxGame.manualTime = false);
      await pumpHost(tester, weather: {FxSlot.snow});
      await frames(tester, const Duration(milliseconds: 50));
      final snow = host(tester).underGame!.children.whereType<SnowField>();
      final y = snow.single.p.y[0];
      await frames(tester, const Duration(seconds: 1));
      expect(snow.single.p.y[0], y);
      FxGame.stepAll(1 / 60, 30);
      expect(snow.single.p.y[0], isNot(y));
      final ticks = _Ticks();
      host(tester).underGame!.add(ticks);
      await frames(tester, const Duration(milliseconds: 200));
      expect(ticks.isMounted, isTrue);
      expect(ticks.count, 0);
      FxGame.stepAll(1 / 60, 3);
      expect(ticks.count, 3);
    });

    testWidgets('taps pass through both layers', (tester) async {
      var taps = 0;
      await pumpHost(tester, weather: {FxSlot.snow}, onTap: () => taps++);
      host(tester).emit(const WinBurst(Offset(400, 300), Colors.red));
      await tester.pump();
      await tester.tap(find.text('tap'));
      expect(taps, 1);
    });

    testWidgets('the layers never take focus', (tester) async {
      await pumpHost(tester, weather: {FxSlot.snow});
      host(tester).emit(const Confetti(Offset(10, 10)));
      await tester.pump();
      for (final game in find.byType(GameWidget<FxGame>).evaluate()) {
        expect(
          find.ancestor(
            of: find.byWidget(game.widget),
            matching: find.byType(ExcludeFocus),
          ),
          findsOneWidget,
        );
      }
      expect(find.byType(GameWidget<FxGame>), findsNWidgets(2));
    });

    testWidgets('a comet follows its target and lands once', (tester) async {
      await pumpHost(tester);
      var target = const Offset(300, 300);
      final landed = <Offset>[];
      host(tester).emit(
        Comet(
          from: const Offset(10, 10),
          target: () => target,
          onArrive: landed.add,
        ),
      );
      await frames(tester, const Duration(milliseconds: 200));
      target = const Offset(320, 340);
      await frames(tester, const Duration(seconds: 1));
      expect(landed, [const Offset(320, 340)]);
    });

    testWidgets('a comet whose target goes away fades without landing', (
      tester,
    ) async {
      await pumpHost(tester);
      Offset? target = const Offset(300, 300);
      final landed = <Offset>[];
      host(tester).emit(
        Comet(
          from: const Offset(10, 10),
          target: () => target,
          onArrive: landed.add,
        ),
      );
      await frames(tester, const Duration(milliseconds: 200));
      target = null;
      await frames(tester, const Duration(seconds: 1));
      expect(landed, isEmpty);
      expect(host(tester).overGame?.active.value ?? 0, 0);
    });

    testWidgets('tears and fireworks run their course', (tester) async {
      await pumpHost(tester, weather: {FxSlot.fireworks});
      host(tester).emit(const Tears(Rect.fromLTWH(100, 100, 80, 60)));
      await frames(tester, const Duration(seconds: 6));
      expect(host(tester).overGame?.active.value ?? 0, 0);
      expect(
        host(tester).underGame!.children.whereType<Fireworks>(),
        hasLength(1),
      );
    });
  });
}

class _Ticks extends Component {
  var count = 0;

  @override
  void update(double dt) => count++;
}
