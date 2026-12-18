import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/motion/easing.dart';
import 'package:kookbox_client/motion/frame_clock.dart';
import 'package:kookbox_client/motion/retarget.dart';

const frame = Duration(milliseconds: 16);
const half = Duration(milliseconds: 500);
const spring = SpringDescription(mass: 1, stiffness: 320, damping: 24);

Retarget<double> scalar(ManualFrameClock clock, [double v = 0]) =>
    Retarget(v, clock: clock, codec: const DoubleVector());

/// Runs frames and returns the largest per-frame step and velocity change.
({double step, double dv}) run(
  ManualFrameClock clock,
  Retarget<double> r,
  int frames, {
  void Function(int i)? each,
}) {
  var step = 0.0, dv = 0.0;
  for (var i = 0; i < frames; i++) {
    each?.call(i);
    final (x, v) = (r.value, r.velocity);
    clock.advance(frame);
    step = (r.value - x).abs() > step ? (r.value - x).abs() : step;
    dv = (r.velocity - v).abs() > dv ? (r.velocity - v).abs() : dv;
  }
  return (step: step, dv: dv);
}

void main() {
  late ManualFrameClock clock;
  setUp(() => clock = ManualFrameClock());

  test('reaches the target exactly and stops the clock', () async {
    final r = scalar(clock);
    final done = r.animateTo(100, duration: half, curve: KookCurves.outBack);
    expect(clock.running, isTrue);
    clock.frames(40);
    expect(r.value, 100);
    expect(r.velocity, 0);
    expect(await done, isTrue);
    expect(clock.running, isFalse);
  });

  test('retargeting mid-flight keeps position and velocity', () {
    for (final curve in [
      KookCurves.inOutCubic,
      KookCurves.outBack,
      KookCurves.inOutSine,
      KookCurves.inOutElastic,
      KookCurves.outBounce,
    ]) {
      final r = scalar(clock);
      r.animateTo(300, duration: half, curve: curve);
      clock.frames(12);
      final (x, v) = (r.value, r.velocity);
      expect(v.abs(), greaterThan(100), reason: '$curve');
      r.animateTo(-200, duration: half, curve: curve);
      expect(r.value, x);
      clock.advance(const Duration(microseconds: 100));
      expect(
        (r.value - x).abs(),
        lessThan(v.abs() * .002 + 1),
        reason: '$curve',
      );
      expect(r.velocity, closeTo(v, v.abs() * .1 + 30), reason: '$curve');
      clock.frames(40);
      expect(r.value, -200);
    }
  });

  test('curve to spring and spring to curve are continuous', () {
    final r = scalar(clock);
    r.animateTo(400, duration: half, curve: KookCurves.inOutCubic);
    clock.frames(10);
    var v = r.velocity;
    r.springTo(0, spring: spring);
    expect(r.velocity, v);
    clock.advance(const Duration(milliseconds: 1));
    expect(r.velocity, closeTo(v, v.abs() * .1));
    clock.frames(10);
    v = r.velocity;
    final x = r.value;
    r.animateTo(250, duration: half, curve: KookCurves.inOutSine);
    clock.advance(const Duration(milliseconds: 1));
    expect((r.value - x).abs(), lessThan(v.abs() * .002 + 1));
    expect(r.velocity, closeTo(v, v.abs() * .2 + 40));
    clock.frames(40);
    expect(r.value, 250);
  });

  test('springTo seeds velocity for an immediate retarget', () {
    final r = scalar(clock);
    r.springTo(0, spring: spring, velocity: 800);
    expect(r.velocity, 800);
    r.animateTo(10, duration: half, curve: KookCurves.inOutCubic);
    clock.advance(const Duration(microseconds: 100));
    expect(r.velocity, closeTo(800, 80));
  });

  test('the residual velocity term is bounded', () {
    final r = scalar(clock);
    r.springTo(0, spring: spring, velocity: 1000);
    r.animateTo(1, duration: half, curve: KookCurves.outBack);
    var peak = 0.0;
    for (var i = 0; i < 40; i++) {
      clock.advance(frame);
      if (r.value > peak) peak = r.value;
    }
    expect(peak, lessThan(1000 * residualTau + 2));
    expect(r.value, 1);
  });

  test('superseded futures chain to the final target', () async {
    final r = scalar(clock);
    final results = <String>[];
    r
        .animateTo(100, duration: half)
        .then((ok) => results.add('a:$ok:${r.value}'));
    clock.frames(5);
    r
        .animateTo(50, duration: half)
        .then((ok) => results.add('b:$ok:${r.value}'));
    clock.frames(5);
    await Future<void>.delayed(Duration.zero);
    expect(results, isEmpty);
    clock.frames(40);
    await Future<void>.delayed(Duration.zero);
    expect(results, ['a:true:50.0', 'b:true:50.0']);
  });

  test('stop, jumpTo and dispose cancel pending futures', () async {
    final r = scalar(clock);
    final a = r.animateTo(100, duration: half);
    clock.frames(3);
    r.stop();
    expect(await a, isFalse);
    expect(r.isAnimating, isFalse);
    final b = r.animateTo(100, duration: half);
    r.jumpTo(7);
    expect(await b, isFalse);
    expect(r.value, 7);
    final c = r.springTo(100, spring: spring);
    r.dispose();
    expect(await c, isFalse);
    expect(await r.jumpTo(5), isFalse);
    r.setDirect(6);
    expect(r.value, 7);
    expect(clock.running, isFalse);
  });

  test('same target in flight does not restart; zero duration jumps', () async {
    final r = scalar(clock);
    final a = r.animateTo(100, duration: half);
    clock.frames(10);
    final gen = r.generation;
    final b = r.animateTo(100, duration: half);
    expect(r.generation, gen);
    clock.frames(25);
    expect(await a, isTrue);
    expect(await b, isTrue);
    expect(await r.animateTo(3, duration: Duration.zero), isTrue);
    expect(r.value, 3);
    final c = r.animateTo(100, duration: half);
    clock.frames(2);
    expect(await r.animateTo(100, duration: Duration.zero), isTrue);
    expect(await c, isTrue);
    expect(r.value, 100);
    expect(r.isAnimating, isFalse);
  });

  test(
    'setDirect cancels and holds; spring takes the release velocity',
    () async {
      final r = Retarget(
        Offset.zero,
        clock: clock,
        codec: const OffsetVector(),
      );
      final a = r.animateTo(const Offset(100, 100), duration: half);
      clock.frames(3);
      r.setDirect(const Offset(10, 20));
      expect(await a, isFalse);
      expect(r.value, const Offset(10, 20));
      r.springTo(Offset.zero, spring: spring, velocity: const Offset(500, 0));
      clock.advance(const Duration(milliseconds: 1));
      expect(r.value.dx, greaterThan(10));
      clock.frames(200);
      expect(r.value, Offset.zero);
      expect(r.isAnimating, isFalse);
    },
  );

  test('a flood of retargets stays continuous and keeps moving', () {
    final r = scalar(clock);
    r.animateTo(1000, duration: half, curve: KookCurves.inOutCubic);
    var target = 1000.0;
    final res = run(
      clock,
      r,
      120,
      each: (i) {
        if (i < 100) {
          target = i.isEven ? 1000.0 + i * 5 : 900.0 - i * 3;
          r.animateTo(target, duration: half, curve: KookCurves.outBack);
        }
      },
    );
    expect(res.step, lessThan(120));
    expect(r.value, isNot(0));
    clock.frames(40);
    expect(r.value, target);
  });

  test('a listener can retarget re-entrantly', () {
    final r = scalar(clock);
    var hops = 0;
    r.addListener(() {
      if (r.value > 50 && hops == 0) {
        hops++;
        r.animateTo(0, duration: half);
      }
    });
    r.animateTo(100, duration: half);
    clock.frames(80);
    expect(r.value, 0);
  });

  test('Flutter cubic curves report a steady velocity', () {
    final r = scalar(clock);
    r.animateTo(100, duration: half, curve: Curves.easeInOut);
    clock.frames(14);
    final (x, v) = (r.value, r.velocity);
    expect(v, inInclusiveRange(150, 400));
    r.animateTo(0, duration: half);
    clock.advance(frame);
    expect((r.value - x).abs(), lessThan(v * .016 + 2));
  });

  test('a retarget from another listener samples the current time', () {
    final leader = scalar(clock), follower = scalar(clock);
    leader.addListener(
      () => follower.animateTo(leader.value + 1000, duration: half),
    );
    var heard = 0.0;
    follower.addListener(() => heard = follower.value);
    clock.addListener((_) {});
    leader.animateTo(100, duration: half);
    clock.frames(10);
    expect(follower.value, greaterThan(50));
    expect(heard, greaterThan(40));
  });

  test('a throwing listener does not stop the clock for others', () {
    final errors = <FlutterErrorDetails>[];
    final previous = FlutterError.onError;
    FlutterError.onError = errors.add;
    addTearDown(() => FlutterError.onError = previous);
    clock.addListener((_) => throw StateError('boom'));
    final r = scalar(clock);
    r.animateTo(100, duration: half);
    clock.frames(40);
    expect(r.value, 100);
    expect(errors, isNotEmpty);
  });

  test('stopping from another listener notifies with the current value', () {
    final leader = scalar(clock), other = scalar(clock);
    final seen = <double>[];
    other.addListener(() => seen.add(other.value));
    other.animateTo(100, duration: half);
    clock.frames(3);
    leader.addListener(() {
      if (other.isAnimating) other.stop();
    });
    leader.animateTo(10, duration: half);
    clock.frames(1);
    expect(other.isAnimating, isFalse);
    expect(seen.last, other.value);
  });

  test('retargets before the clock moves inherit no phantom velocity', () {
    final r = scalar(clock);
    r.animateTo(1000, duration: half, curve: KookCurves.outBack);
    clock.advance(Duration.zero);
    r.animateTo(0, duration: half, curve: KookCurves.outBack);
    var peak = 0.0;
    for (var i = 0; i < 40; i++) {
      clock.advance(frame);
      if (r.value.abs() > peak) peak = r.value.abs();
    }
    expect(peak, lessThan(1));
  });

  test('stop from its own listener does not recurse', () {
    final r = scalar(clock);
    var calls = 0;
    r.addListener(() {
      calls++;
      if (r.value >= 50) r.stop();
    });
    r.animateTo(100, duration: half);
    clock.frames(40);
    expect(r.isAnimating, isFalse);
    expect(calls, lessThan(40));
  });

  test('discarded velocity stays discarded for a same-frame retarget', () {
    final r = scalar(clock);
    r.animateTo(1000, duration: half);
    clock.frames(5);
    r.animateTo(2000, duration: half, keepVelocity: false);
    expect(r.velocity, 0);
    final x = r.value;
    r.animateTo(x, duration: half);
    clock.frames(40);
    expect(r.value, x);
  });

  test('springTo an idle value at its target does not notify', () {
    final r = scalar(clock, 50);
    var calls = 0;
    r.addListener(() {
      calls++;
      if (r.value >= 50) r.springTo(50, spring: spring);
    });
    r.springTo(50, spring: spring);
    r.animateTo(60, duration: half);
    clock.frames(40);
    expect(calls, lessThan(200));
  });

  test('velocity near a bounce impact keeps its direction', () {
    final r = scalar(clock);
    r.animateTo(100, duration: half, curve: KookCurves.outBounce);
    clock.advance(const Duration(milliseconds: 182));
    expect(r.velocity, lessThan(0));
  });

  test('zero-duration clamps from a listener do not recurse', () {
    final r = scalar(clock);
    var calls = 0;
    r.addListener(() {
      calls++;
      if (r.value >= 50) r.animateTo(50, duration: Duration.zero);
    });
    r.animateTo(100, duration: half);
    clock.frames(40);
    expect(r.value, 50);
    expect(calls, lessThan(80));
  });

  test('jumpTo and setDirect from a listener do not recurse when idle', () {
    final r = scalar(clock);
    var calls = 0;
    r.addListener(() {
      calls++;
      if (r.value >= 50) r.jumpTo(50);
      if (r.value <= -50) r.setDirect(-50);
    });
    r.animateTo(100, duration: half);
    clock.frames(40);
    expect(r.value, 50);
    r.setDirect(-80);
    expect(r.value, -50);
    expect(calls, lessThan(80));
  });

  test('a stop then restart does not replay the stopped value', () {
    final r = scalar(clock);
    r.addListener(() {
      if (r.target == 100 && r.value >= 50) r.stop();
    });
    r.animateTo(100, duration: half);
    clock.frames(40);
    expect(r.isAnimating, isFalse);
    r.animateTo(0, duration: half);
    clock.frames(1);
    expect(r.isAnimating, isTrue);
    clock.frames(40);
    expect(r.value, 0);
  });

  test(
    'an elapsed segment completes before a cross-listener retarget',
    () async {
      final leader = scalar(clock), follower = scalar(clock);
      var frames = 0;
      leader.addListener(() {
        if (++frames == 2) follower.animateTo(20, duration: half);
      });
      leader.animateTo(100, duration: half);
      final first = follower.animateTo(10, duration: frame * 2);
      clock.frames(3);
      follower.stop();
      expect(await first, isTrue);
    },
  );

  test('a no-op retarget announces the value its sync settled on', () {
    final leader = scalar(clock), follower = scalar(clock);
    final seen = <double>[];
    follower.addListener(() => seen.add(follower.value));
    var frames = 0;
    leader.addListener(() {
      if (++frames == 2) follower.springTo(10, spring: spring, velocity: 0);
    });
    leader.animateTo(100, duration: half);
    follower.animateTo(10, duration: frame * 2);
    clock.frames(4);
    expect(follower.value, 10);
    expect(seen.last, 10);
  });
}
