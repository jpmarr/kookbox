import 'dart:math' as math;

import 'package:flutter/animation.dart';

enum EasingType {
  linear,
  inOutSine,
  inOutCubic,
  inBounce,
  outBounce,
  inOutElastic,
  outBack;

  Curve get curve => switch (this) {
    EasingType.linear => KookCurves.linear,
    EasingType.inOutSine => KookCurves.inOutSine,
    EasingType.inOutCubic => KookCurves.inOutCubic,
    EasingType.inBounce => KookCurves.inBounce,
    EasingType.outBounce => KookCurves.outBounce,
    EasingType.inOutElastic => KookCurves.inOutElastic,
    EasingType.outBack => KookCurves.outBack,
  };
}

/// A curve with an exact derivative, for velocity across discontinuities.
abstract interface class SlopedCurve {
  double slope(double t);
}

abstract final class KookCurves {
  static const Curve linear = Curves.linear;
  static const Curve inOutSine = _InOutSine();
  static const Curve inOutCubic = _InOutCubic();
  static const Curve inBounce = _InBounce();
  static const Curve outBounce = _OutBounce();
  static const Curve inOutElastic = _InOutElastic();
  static const Curve outBack = _OutBack();
  static const Curve gentleBack = _OutBack(.8);
  static const Curve outCubic = _OutCubic();
}

class _InOutSine extends Curve implements SlopedCurve {
  const _InOutSine();

  @override
  double slope(double t) => math.pi / 2 * math.sin(math.pi * t);

  @override
  double transformInternal(double t) => -(math.cos(math.pi * t) - 1) / 2;
}

class _InOutCubic extends Curve implements SlopedCurve {
  const _InOutCubic();

  @override
  double slope(double t) {
    t *= 2;
    if (t >= 1) t -= 2;
    return 3 * t * t;
  }

  @override
  double transformInternal(double t) {
    t *= 2;
    if (t < 1) return t * t * t / 2;
    t -= 2;
    return (t * t * t + 2) / 2;
  }
}

double _bounceOut(double t) {
  if (t < 1 / 2.75) return 7.5625 * t * t;
  if (t < 2 / 2.75) {
    t -= 1.5 / 2.75;
    return 7.5625 * t * t + .75;
  }
  if (t < 2.5 / 2.75) {
    t -= 2.25 / 2.75;
    return 7.5625 * t * t + .9375;
  }
  t -= 2.625 / 2.75;
  return 7.5625 * t * t + .984375;
}

double _bounceOutSlope(double t) {
  final o = t < 1 / 2.75
      ? 0
      : t < 2 / 2.75
      ? 1.5 / 2.75
      : t < 2.5 / 2.75
      ? 2.25 / 2.75
      : 2.625 / 2.75;
  return 15.125 * (t - o);
}

class _OutBounce extends Curve implements SlopedCurve {
  const _OutBounce();

  @override
  double slope(double t) => _bounceOutSlope(t);

  @override
  double transformInternal(double t) => _bounceOut(t);
}

class _InBounce extends Curve implements SlopedCurve {
  const _InBounce();

  @override
  double slope(double t) => _bounceOutSlope(1 - t);

  @override
  double transformInternal(double t) => 1 - _bounceOut(1 - t);
}

class _InOutElastic extends Curve implements SlopedCurve {
  const _InOutElastic();

  static const _p = .3 * 1.5;
  static const _s = _p / 4;
  static const _w = 2 * math.pi / _p;

  @override
  double slope(double t) {
    final x = t * 2 - 1;
    final a = (x - _s) * _w;
    final sign = x < 0 ? 1 : -1;
    final g = math.pow(2, sign * 10 * x).toDouble();
    final dx = x < 0
        ? -.5 * g * (10 * math.ln2 * math.sin(a) + _w * math.cos(a))
        : .5 * g * (-10 * math.ln2 * math.sin(a) + _w * math.cos(a));
    return 2 * dx;
  }

  @override
  double transformInternal(double t) {
    t = t * 2 - 1;
    final wave = math.sin((t - _s) * 2 * math.pi / _p);
    if (t < 0) return -.5 * math.pow(2, 10 * t) * wave;
    return math.pow(2, -10 * t) * wave * .5 + 1;
  }
}

class _OutBack extends Curve implements SlopedCurve {
  const _OutBack([this._s = 1.70158]);

  final double _s;

  @override
  double slope(double t) {
    t -= 1;
    return 3 * (_s + 1) * t * t + 2 * _s * t;
  }

  @override
  double transformInternal(double t) {
    t -= 1;
    return t * t * ((_s + 1) * t + _s) + 1;
  }
}

class _OutCubic extends Curve implements SlopedCurve {
  const _OutCubic();

  @override
  double slope(double t) => 3 * (1 - t) * (1 - t);

  @override
  double transformInternal(double t) => 1 - (1 - t) * (1 - t) * (1 - t);
}
