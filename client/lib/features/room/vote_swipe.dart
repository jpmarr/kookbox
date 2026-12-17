import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../motion/motion_scope.dart';
import '../../motion/retarget.dart';
import '../../protocol/protocol.dart';
import '../../skin/skin_scope.dart';

const voteSwipeCommit = .35;

/// Gives up as soon as a drag leans vertical, so the list keeps scrolling.
class VoteDragRecognizer extends HorizontalDragGestureRecognizer {
  VoteDragRecognizer({super.debugOwner});

  final _starts = <int, Offset>{};
  bool _accepted = false;

  /// The drag ended because the system took the pointer, not a release.
  bool cancelled = false;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    cancelled = false;
    _starts[event.pointer] = event.position;
    super.addAllowedPointer(event);
  }

  @override
  void acceptGesture(int pointer) {
    _accepted = true;
    super.acceptGesture(pointer);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerCancelEvent) cancelled = true;
    final start = _starts[event.pointer];
    if (!_accepted && start != null && event is PointerMoveEvent) {
      final d = event.position - start;
      if (d.dy.abs() > 6 && d.dy.abs() * 2 > d.dx.abs()) {
        _starts.clear();
        resolve(GestureDisposition.rejected);
        return;
      }
    }
    super.handleEvent(event);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _accepted = false;
    _starts.clear();
    super.didStopTrackingLastPointer(pointer);
  }
}

/// Drag left to vote skip, right to vote keep; short drags spring back.
class VoteSwipe extends StatefulWidget {
  const VoteSwipe({
    super.key,
    required this.child,
    required this.onVote,
    this.keep = false,
    this.skip = false,
    this.target,
  });

  final Widget child;
  final ValueChanged<VoteChoice> onVote;
  final bool keep, skip;

  /// What a vote would land on; a drag whose target changes casts nothing.
  final Object? target;

  @override
  State<VoteSwipe> createState() => _VoteSwipeState();
}

class _VoteSwipeState extends State<VoteSwipe> {
  Retarget<double>? _dx;
  VoteDragRecognizer? _recognizer;
  double _width = 1;
  double _travel = 0;
  Object? _startTarget;

  bool get _enabled =>
      (widget.keep || widget.skip) && !MotionScope.of(context).profile.reduced;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final clock = MotionScope.of(context).clock;
    _dx ??= Retarget(0.0, clock: clock, codec: const DoubleVector())
      ..addListener(() {
        if (mounted) setState(() {});
      });
  }

  @override
  void dispose() {
    _dx?.dispose();
    super.dispose();
  }

  void _start(DragStartDetails d) {
    _travel = 0;
    _startTarget = widget.target;
  }

  void _update(DragUpdateDetails d) {
    _travel += d.delta.dx;
    final min = widget.skip ? -_width * .6 : 0.0;
    final max = widget.keep ? _width * .6 : 0.0;
    _dx!.jumpTo(_travel.clamp(min, max));
  }

  void _end(DragEndDetails d) {
    final dx = _dx!;
    final f = _travel / _width;
    final valid =
        _recognizer?.cancelled != true && _startTarget == widget.target;
    if (valid && f <= -voteSwipeCommit && widget.skip) {
      widget.onVote(VoteChoice.VOTE_CHOICE_SKIP);
    } else if (valid && f >= voteSwipeCommit && widget.keep) {
      widget.onVote(VoteChoice.VOTE_CHOICE_KEEP);
    }
    _travel = 0;
    dx.springTo(
      0,
      spring: MotionScope.of(context).profile.voteSpring,
      velocity: d.velocity.pixelsPerSecond.dx,
    );
  }

  @override
  Widget build(BuildContext context) {
    final enabled = _enabled;
    if (!enabled && _dx!.value != 0) _dx!.jumpTo(0);
    final t = context.tokens;
    final dx = _dx!.value;
    final f = (dx.abs() / (_width * voteSwipeCommit)).clamp(0.0, 1.0);
    final skipping = dx < 0;
    final colour = context.skin.voteColour(t, keep: !skipping);
    return LayoutBuilder(
      builder: (context, box) {
        _width = math.max(box.maxWidth, 1);
        return RawGestureDetector(
          gestures: {
            if (enabled)
              VoteDragRecognizer:
                  GestureRecognizerFactoryWithHandlers<VoteDragRecognizer>(
                    () => _recognizer = VoteDragRecognizer(debugOwner: this),
                    (r) => r
                      ..onStart = _start
                      ..onUpdate = _update
                      ..onEnd = _end
                      ..onCancel = () => _dx!.springTo(
                        0,
                        spring: MotionScope.of(context).profile.voteSpring,
                      ),
                  ),
          },
          child: Stack(
            children: [
              if (dx != 0)
                Positioned.fill(
                  child: Align(
                    alignment: skipping
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 26),
                      child: Opacity(
                        opacity: f,
                        child: Transform.scale(
                          scale: .6 + .4 * f,
                          child: Icon(
                            skipping
                                ? Icons.thumb_down_rounded
                                : Icons.thumb_up_rounded,
                            key: Key(skipping ? 'swipe-skip' : 'swipe-keep'),
                            color: colour,
                            size: 26,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              Transform.translate(offset: Offset(dx, 0), child: widget.child),
            ],
          ),
        );
      },
    );
  }
}
