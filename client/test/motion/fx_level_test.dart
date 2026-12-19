import 'dart:ui' show FrameTiming;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/motion/fx_level.dart';
import 'package:kookbox_client/skin/skin_scope.dart';
import 'package:material_ui/material_ui.dart';

import '../support/skinned.dart';

const _c = 1000 / 60;

List<FrameSample> smooth({double raster = 4, int n = 300}) =>
    List.filled(n, FrameSample(_c, raster));

List<FrameSample> janky({int n = 300, int every = 20}) => [
  for (var i = 0; i < n; i++) FrameSample(i % every == 0 ? _c * 2 : _c, 4),
];

void main() {
  group('holds', () {
    test('smooth frames with raster headroom hold', () {
      expect(FxGovernor.holds(smooth(), _c), isTrue);
    });

    test('raster p95 over half the cadence fails', () {
      expect(FxGovernor.holds(smooth(raster: _c * .6), _c), isFalse);
    });

    test('more than 2 % missed refreshes fails', () {
      expect(FxGovernor.holds(janky(every: 20), _c), isFalse);
      expect(FxGovernor.holds(janky(every: 100), _c), isTrue);
    });

    test('an isolated stall holds', () {
      final frames = [...smooth(), const FrameSample(_c * 3, 4)];
      expect(FxGovernor.holds(frames, _c), isTrue);
    });

    test('more than three stalls in a window fail', () {
      List<FrameSample> stalled(int n) => [
        ...smooth(n: 1000),
        for (var i = 0; i < n; i++) const FrameSample(_c * 3, 4),
      ];
      expect(FxGovernor.holds(stalled(3), _c), isTrue);
      expect(FxGovernor.holds(stalled(4), _c), isFalse);
    });

    test('a 25 ms hitch every 3 s holds at 120 Hz', () {
      const c = 1000 / 120;
      final frames = [
        for (var i = 0; i < 600; i++) FrameSample(i % 360 == 0 ? 25 : c, 1),
      ];
      expect(FxGovernor.holds(frames, c), isTrue);
    });
  });

  group('governor', () {
    late DateTime now;
    late FxGovernor g;

    setUp(() {
      now = DateTime(2026);
      g = FxGovernor(now: () => now);
    });

    test('a smooth start-up probe keeps full', () {
      expect(g.addWindow(smooth()), FxLevel.full);
    });

    test('a device rendering at 30 fps on a 60 Hz display steps down', () {
      final halfRate = List.filled(150, const FrameSample(_c * 2, 4));
      expect(g.addWindow(halfRate), FxLevel.lite);
    });

    test('a 120 Hz display is judged against its own cadence', () {
      final fast = List.filled(600, const FrameSample(1000 / 120, 3));
      expect(g.addWindow(fast), FxLevel.full);
      final dropped = [
        for (var i = 0; i < 600; i++)
          FrameSample(1000 / 120 * (i.isEven ? 1 : 2), 3),
      ];
      g.addWindow(dropped);
      expect(g.addWindow(dropped), FxLevel.lite);
    });

    test('stalls between 100 ms and 1 s count as misses', () {
      g.addWindow(smooth());
      final stalled = [...smooth(), const FrameSample(400, 4)];
      g.addWindow(stalled);
      expect(g.addWindow(stalled), FxLevel.lite);
    });

    test('start-up probes step down until a level holds', () {
      expect(g.addWindow(janky()), FxLevel.lite);
      expect(g.addWindow(janky()), FxLevel.off);
      expect(g.addWindow(janky()), FxLevel.off);
    });

    test('while running, two bad windows downgrade', () {
      g.addWindow(smooth());
      expect(g.addWindow(janky()), FxLevel.full);
      expect(g.addWindow(janky()), FxLevel.lite);
    });

    test('a good window resets the bad count', () {
      g.addWindow(smooth());
      g.addWindow(janky());
      g.addWindow(smooth());
      expect(g.addWindow(janky()), FxLevel.full);
    });

    test(
      'upgrades need three good windows and a minute since the last change',
      () {
        g.addWindow(janky());
        g.addWindow(smooth());
        expect(g.level, FxLevel.lite);
        for (var i = 0; i < 3; i++) {
          g.addWindow(smooth());
        }
        expect(g.level, FxLevel.lite);
        now = now.add(const Duration(minutes: 1));
        expect(g.addWindow(smooth()), FxLevel.full);
      },
    );

    group('at off', () {
      setUp(() {
        g.addWindow(janky());
        g.addWindow(janky());
      });

      test('windows no longer change the level', () {
        expect(g.level, FxLevel.off);
        for (var i = 0; i < 5; i++) {
          now = now.add(const Duration(minutes: 1));
          expect(g.addWindow(smooth()), FxLevel.off);
        }
      });

      test('retry steps to lite once the back-off has passed', () {
        expect(g.retryIn, const Duration(minutes: 1));
        expect(g.retry(), FxLevel.off);
        now = now.add(const Duration(minutes: 1));
        expect(g.retryIn, Duration.zero);
        expect(g.retry(), FxLevel.lite);
        expect(g.retryIn, isNull);
      });

      test('a retry is judged like a running level, not a probe', () {
        now = now.add(const Duration(minutes: 1));
        g.retry();
        expect(g.addWindow(janky()), FxLevel.lite);
        expect(g.addWindow(janky()), FxLevel.off);
      });

      test('falling back doubles the back-off up to 16 minutes', () {
        var gap = const Duration(minutes: 1);
        for (final next in [2, 4, 8, 16, 16]) {
          now = now.add(gap);
          g.retry();
          g.addWindow(janky());
          g.addWindow(janky());
          gap = Duration(minutes: next);
          expect(g.retryIn, gap);
        }
      });

      test('reaching full again resets the back-off', () {
        now = now.add(const Duration(minutes: 1));
        g.retry();
        g.addWindow(janky());
        g.addWindow(janky());
        expect(g.retryIn, const Duration(minutes: 2));
        now = now.add(const Duration(minutes: 2));
        g.retry();
        for (var i = 0; i < 3; i++) {
          g.addWindow(smooth());
        }
        now = now.add(const Duration(minutes: 1));
        expect(g.addWindow(smooth()), FxLevel.full);
        g.addWindow(janky());
        g.addWindow(janky());
        g.addWindow(janky());
        g.addWindow(janky());
        expect(g.retryIn, const Duration(minutes: 1));
      });
    });

    test('short windows are ignored', () {
      expect(g.addWindow(janky(n: 5)), FxLevel.full);
    });
  });

  testWidgets('a hitch straddling the warm-up is not judged', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(fxAutoProvider), FxLevel.full);
    const step = 16667;
    final vsyncs = [
      for (var t = 0; t < 1750000; t += step) t,
      for (var t = 2000000; t < 13000000; t += step) t,
    ];
    tester.binding.platformDispatcher.onReportTimings!([
      for (final v in vsyncs) _timing(v),
    ]);
    expect(container.read(fxAutoProvider), FxLevel.full);
  });

  testWidgets('jank while the window is resized is not judged', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(fxAutoProvider), FxLevel.full);
    var t = 0;
    void frames(int seconds, int step) {
      final end = t + seconds * 1000000;
      final batch = <FrameTiming>[];
      for (; t < end; t += step) {
        batch.add(_timing(t));
      }
      tester.binding.platformDispatcher.onReportTimings!(batch);
    }

    const smooth = 16667, janky = 50000;
    frames(8, smooth);
    for (var i = 0; i < 12; i++) {
      tester.binding.handleMetricsChanged();
      frames(1, janky);
    }
    expect(container.read(fxAutoProvider), FxLevel.full);
    frames(13, janky);
    expect(container.read(fxAutoProvider), FxLevel.lite);
  });

  test('parses fx levels', () {
    expect(parseFxLevel('lite'), FxLevel.lite);
    expect(parseFxLevel('fast'), isNull);
    expect(parseFxLevel(null), isNull);
  });

  testWidgets('the skin exposes the chosen level', (tester) async {
    late FxLevel seen;
    await pumpSkinned(
      tester,
      Builder(
        builder: (context) {
          seen = context.fxLevel;
          return const SizedBox();
        },
      ),
      fx: FxLevel.lite,
    );
    expect(seen, FxLevel.lite);
  });

  testWidgets('reduced motion forces fx off', (tester) async {
    late FxLevel seen;
    await pumpSkinned(
      tester,
      Builder(
        builder: (context) {
          seen = context.fxLevel;
          return const SizedBox();
        },
      ),
      fx: FxLevel.full,
      reduced: true,
    );
    expect(seen, FxLevel.off);
  });
}

FrameTiming _timing(int micros) => FrameTiming(
  vsyncStart: micros,
  buildStart: micros,
  buildFinish: micros + 1000,
  rasterStart: micros + 1000,
  rasterFinish: micros + 2000,
  rasterFinishWallTime: micros + 2000,
);
