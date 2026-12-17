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

    test('two misses in a row fail', () {
      final frames = [...smooth(), const FrameSample(_c * 3, 4)];
      expect(FxGovernor.holds(frames, _c), isFalse);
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

    test('short windows are ignored', () {
      expect(g.addWindow(janky(n: 5)), FxLevel.full);
    });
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
