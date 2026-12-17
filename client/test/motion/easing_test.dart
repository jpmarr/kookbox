import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/motion/easing.dart';

double legacyOutBack(double t) {
  const s = 1.70158;
  return (t = t - 1) * t * ((s + 1) * t + s) + 1;
}

double pennerInOutSine(double t) => -.5 * (math.cos(math.pi * t) - 1);

void main() {
  test('every curve starts at 0 and ends at 1', () {
    for (final e in EasingType.values) {
      expect(e.curve.transform(0), 0, reason: e.name);
      expect(e.curve.transform(1), closeTo(1, 1e-9), reason: e.name);
    }
  });

  test('OutBack overshoots, bounce stays in range', () {
    final samples = [for (var i = 0; i <= 100; i++) i / 100];
    expect(
      samples.map(KookCurves.outBack.transform).reduce(math.max),
      greaterThan(1.05),
    );
    for (final t in samples) {
      expect(KookCurves.outBounce.transform(t), inInclusiveRange(0, 1));
      expect(KookCurves.inBounce.transform(t), inInclusiveRange(0, 1));
    }
  });

  test('matches the Penner formulas', () {
    for (final t in [.1, .25, .5, .75, .9]) {
      expect(KookCurves.outBack.transform(t), closeTo(legacyOutBack(t), 1e-9));
      expect(
        KookCurves.inOutSine.transform(t),
        closeTo(pennerInOutSine(t), 1e-9),
      );
    }
    expect(KookCurves.inOutCubic.transform(.25), closeTo(.0625, 1e-9));
    expect(KookCurves.inOutElastic.transform(.5), closeTo(.5, 1e-6));
  });

  test('analytic slopes match the curves', () {
    for (final e in EasingType.values) {
      final c = e.curve;
      if (c is! SlopedCurve) continue;
      for (final t in [.05, .2, .33, .5, .61, .8, .97]) {
        const h = 1e-6;
        final numeric = (c.transform(t + h) - c.transform(t - h)) / (2 * h);
        expect(
          (c as SlopedCurve).slope(t),
          closeTo(numeric, 1e-3 * (1 + numeric.abs())),
          reason: '${e.name} at $t',
        );
      }
    }
  });
}
