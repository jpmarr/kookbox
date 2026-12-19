import 'package:flutter/animation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../skin/registry.dart';
import 'easing.dart';

/// Fractions of a track change: when the leaving content has gone, and
/// when the transport fades out and back in.
class AdvanceTiming {
  const AdvanceTiming({
    required this.swap,
    required this.extrasOut,
    required this.extrasIn,
  });

  final double swap, extrasOut, extrasIn;
}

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
    required this.advance,
    required this.reveal,
    required this.timing,
    this.reduced = false,
  });

  final Duration standard, poll, toggle, themeTween, fade, stagger;
  final Curve enter, move, fadeCurve, promote, settle;

  /// The now-playing track change, and how the incoming tile opens.
  final Duration advance;
  final Curve reveal;
  final AdvanceTiming timing;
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
    advance: Duration(milliseconds: 500),
    reveal: KookCurves.gentleBack,
    timing: AdvanceTiming(swap: .4, extrasOut: .25, extrasIn: .7),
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
    advance: Duration(milliseconds: 280),
    reveal: KookCurves.outCubic,
    timing: AdvanceTiming(swap: .35, extrasOut: .2, extrasIn: .75),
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
      advance: fade,
      reveal: KookCurves.inOutSine,
      timing: timing,
      reduced: true,
    );
  }
}

final motionProfileProvider = Provider<MotionProfile>(
  (ref) => ref.watch(activeSkinProvider).motion,
);
