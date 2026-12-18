import 'package:flutter/animation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../skin/registry.dart';
import 'easing.dart';

class MotionProfile {
  const MotionProfile({
    required this.standard,
    required this.poll,
    required this.toggle,
    required this.themeTween,
    required this.fade,
    required this.stagger,
    required this.enter,
    required this.move,
    required this.fadeCurve,
    required this.promote,
    required this.settle,
    required this.dragSpring,
    required this.voteSpring,
    this.reduced = false,
  });

  final Duration standard, poll, toggle, themeTween, fade, stagger;
  final Curve enter, move, fadeCurve, promote, settle;
  final SpringDescription dragSpring, voteSpring;

  final bool reduced;

  static const neoGel = MotionProfile(
    standard: Duration(milliseconds: 500),
    poll: Duration(milliseconds: 400),
    toggle: Duration(milliseconds: 150),
    themeTween: Duration(milliseconds: 800),
    fade: Duration(milliseconds: 250),
    stagger: Duration(milliseconds: 60),
    enter: KookCurves.outBack,
    move: KookCurves.inOutCubic,
    fadeCurve: KookCurves.inOutSine,
    promote: KookCurves.outBack,
    settle: KookCurves.outBounce,
    dragSpring: SpringDescription(mass: 1, stiffness: 320, damping: 24),
    voteSpring: SpringDescription(mass: 1, stiffness: 500, damping: 18),
  );

  static const minimal = MotionProfile(
    standard: Duration(milliseconds: 220),
    poll: Duration(milliseconds: 200),
    toggle: Duration(milliseconds: 100),
    themeTween: Duration(milliseconds: 400),
    fade: Duration(milliseconds: 150),
    stagger: Duration(milliseconds: 25),
    enter: KookCurves.outCubic,
    move: KookCurves.outCubic,
    fadeCurve: KookCurves.outCubic,
    promote: KookCurves.outCubic,
    settle: KookCurves.outCubic,
    dragSpring: SpringDescription(mass: 1, stiffness: 600, damping: 49),
    voteSpring: SpringDescription(mass: 1, stiffness: 700, damping: 53),
  );

  static final _reducedOf = Expando<MotionProfile>();

  MotionProfile asReduced() {
    if (reduced) return this;
    return _reducedOf[this] ??= _reduce();
  }

  MotionProfile _reduce() {
    const fade = Duration(milliseconds: 150);
    final critical = SpringDescription.withDampingRatio(
      mass: 1,
      stiffness: dragSpring.stiffness,
    );
    return MotionProfile(
      standard: fade,
      poll: fade,
      toggle: fade,
      themeTween: fade,
      fade: fade,
      stagger: Duration.zero,
      enter: KookCurves.inOutSine,
      move: KookCurves.inOutSine,
      fadeCurve: KookCurves.inOutSine,
      promote: KookCurves.inOutSine,
      settle: KookCurves.inOutSine,
      dragSpring: critical,
      voteSpring: critical,
      reduced: true,
    );
  }
}

final motionProfileProvider = Provider<MotionProfile>(
  (ref) => ref.watch(activeSkinProvider).motion,
);
