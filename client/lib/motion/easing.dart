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

abstract final class KookCurves {
  static const Curve linear = Curves.linear;
  static const Curve inOutSine = _InOutSine();
  static const Curve inOutCubic = _InOutCubic();
  static const Curve inBounce = _InBounce();
  static const Curve outBounce = _OutBounce();
  static const Curve inOutElastic = _InOutElastic();
  static const Curve outBack = _OutBack();
}

class _InOutSine extends Curve {
  const _InOutSine();

  @override
  double transformInternal(double t) => -(math.cos(math.pi * t) - 1) / 2;
}

class _InOutCubic extends Curve {
  const _InOutCubic();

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

class _OutBounce extends Curve {
  const _OutBounce();

  @override
  double transformInternal(double t) => _bounceOut(t);
}

class _InBounce extends Curve {
  const _InBounce();

  @override
  double transformInternal(double t) => 1 - _bounceOut(1 - t);
}

class _InOutElastic extends Curve {
  const _InOutElastic();

  static const _p = .3 * 1.5;
  static const _s = _p / 4;

  @override
  double transformInternal(double t) {
    t = t * 2 - 1;
    final wave = math.sin((t - _s) * 2 * math.pi / _p);
    if (t < 0) return -.5 * math.pow(2, 10 * t) * wave;
    return math.pow(2, -10 * t) * wave * .5 + 1;
  }
}

class _OutBack extends Curve {
  const _OutBack();

  static const _s = 1.70158;

  @override
  double transformInternal(double t) {
    t -= 1;
    return t * t * ((_s + 1) * t + _s) + 1;
  }
}
