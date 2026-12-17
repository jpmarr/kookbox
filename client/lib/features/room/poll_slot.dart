import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/choreography.dart';
import '../../domain/poll.dart';
import '../../motion/motion_scope.dart';
import '../../motion/queue_choreographer.dart';
import '../../motion/retarget.dart';
import '../../protocol/protocol.dart';
import '../../skin/skin.dart';

typedef PollTileBuilder = Widget Function(
  BuildContext context,
  PollData? poll,
  bool voteFailed,
);

typedef WinCallback = void Function(Offset globalCentre);

/// Plays one entry's poll: grows the pie in, counts down, shrinks it out when
/// the poll fails or is cancelled, and reports a witnessed win once.
class PollSlot extends StatefulWidget {
  const PollSlot({
    super.key,
    required this.entry,
    required this.serverNow,
    required this.builder,
    this.cue,
    this.live = true,
    this.effects = true,
    this.self,
    this.votes = VoteOptions.none,
    this.pending,
    this.onVote,
    this.onWin,
  });

  final QueueEntry entry;
  final int? Function() serverNow;
  final PollTileBuilder builder;
  final PollCue? cue;

  /// False while the queue is catching up (snapshot, replay): no animation.
  final bool live;

  /// False for copies of a tile (pinned, measuring) so effects play once.
  final bool effects;
  final String? self;
  final VoteOptions votes;
  final VoteChoice? pending;
  final ValueChanged<VoteChoice>? onVote;
  final WinCallback? onWin;

  @override
  State<PollSlot> createState() => _PollSlotState();
}

class _PollSlotState extends State<PollSlot>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((_) => _tick());
  final _remaining = ValueNotifier<double>(1);
  final _anchor = GlobalKey();
  Retarget<double>? _presence;
  Poll? _shown;
  bool _cancelled = false;
  int _seen = 0;
  int? _second;
  bool _built = false;

  MotionContext get _motion => MotionScope.of(context);

  bool get _animate =>
      widget.live && widget.effects && !_motion.profile.reduced;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_presence == null) {
      _presence = Retarget(
        0.0,
        clock: _motion.clock,
        codec: const DoubleVector(),
      )..addListener(_changed);
      _seen = widget.cue?.serial ?? 0;
      _sync(initial: true);
    }
  }

  @override
  void didUpdateWidget(PollSlot old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _remaining.dispose();
    _presence?.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  MotionOp? _freshCue() {
    final cue = widget.cue;
    if (cue == null || cue.serial <= _seen) return null;
    _seen = cue.serial;
    return cue.op;
  }

  void _sync({bool initial = false}) {
    final presence = _presence!;
    final e = widget.entry;
    final current = e.hasPoll() ? e.poll : null;
    final shown = _shown;
    final op = _freshCue();
    final animate = !initial && _animate && op != null;
    final p = _motion.profile;

    if (current == null) {
      if (shown == null || (_cancelled && presence.isAnimating)) return;
      if (animate && op is PollCancelledOp) {
        _cancelled = true;
        presence.animateTo(0, duration: p.poll, curve: p.fadeCurve).then((ok) {
          if (ok && mounted && !widget.entry.hasPoll()) {
            setState(() {
              _shown = null;
              _cancelled = false;
            });
          }
        });
      } else {
        presence.jumpTo(0);
        _shown = null;
        _cancelled = false;
      }
      _tick();
      return;
    }

    final fresh = shown == null || pollIdentity(shown) != pollIdentity(current);
    _shown = current;
    _cancelled = false;
    final phase = phaseOf(current);
    if (fresh) {
      if (phase == PollPhase.kept || phase == PollPhase.tied) {
        presence.jumpTo(0);
      } else if (animate && op is PollStartedOp) {
        presence.jumpTo(0);
        presence.animateTo(1, duration: p.poll, curve: p.enter);
      } else {
        presence.jumpTo(1);
      }
    } else if (op is PollEndedOp) {
      if (phase == PollPhase.votedOff) {
        if (animate) _win();
      } else if (animate) {
        presence.animateTo(
          0,
          duration: p.poll,
          curve: p.fadeCurve,
          keepVelocity: false,
        );
      } else {
        presence.jumpTo(0);
      }
    } else if (phase == PollPhase.kept || phase == PollPhase.tied) {
      if (!presence.isAnimating) presence.jumpTo(0);
    }
    _tick();
  }

  void _win() {
    final onWin = widget.onWin;
    if (onWin == null) return;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final pie = _anchor.currentContext?.findRenderObject();
      if (pie is RenderBox && pie.attached) {
        return onWin(pie.localToGlobal(pie.size.center(Offset.zero)));
      }
      final tile = context.findRenderObject();
      if (tile is RenderBox && tile.attached) {
        onWin(tile.localToGlobal(tile.size.centerRight(const Offset(-40, 0))));
      }
    });
  }

  void _tick() {
    final poll = _shown;
    final now = widget.serverNow();
    final running =
        poll != null &&
        !_cancelled &&
        poll.outcome == PollOutcome.POLL_OUTCOME_UNSPECIFIED;
    if (poll != null && now != null) {
      final total = math.max(poll.durationMs, 1);
      _remaining.value = running
          ? ((poll.endsAtUnixMs.toInt() - now) / total).clamp(0.0, 1.0)
          : _remaining.value;
      final second = running ? secondsLeft(poll, now) : null;
      if (second != _second) {
        _second = second;
        if (_ticker.isActive || running) _changed();
      }
    }
    final tick = running && now != null && _remaining.value > 0;
    if (tick && !_ticker.isActive) _ticker.start();
    if (!tick && _ticker.isActive) _ticker.stop();
  }

  PollControls? _controls(Poll poll) {
    if (poll.outcome != PollOutcome.POLL_OUTCOME_UNSPECIFIED || _cancelled) {
      return null;
    }
    final now = widget.serverNow();
    final mine = widget.pending ?? votedBy(poll, widget.self);
    final open = now == null || pollOpen(poll, now);
    final v = open ? widget.votes : VoteOptions.none;
    final onVote = widget.onVote;
    final left = now == null ? null : secondsLeft(poll, now);
    return PollControls(
      status: [
        if (left != null) left > 0 ? '${left}s' : 'Closing',
        pollForecast(poll).split('.').first,
      ].join(' · '),
      mine: mine,
      onKeep: v.keep && onVote != null
          ? () => onVote(VoteChoice.VOTE_CHOICE_KEEP)
          : null,
      onSkip: v.skip && onVote != null
          ? () => onVote(VoteChoice.VOTE_CHOICE_SKIP)
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final poll = _shown;
    final presence = _presence!.value;
    final e = widget.entry;
    if (poll == null || (presence <= 0 && !_presence!.isAnimating)) {
      return widget.builder(context, null, pollFailed(e));
    }
    final phase = _cancelled ? PollPhase.cancelled : phaseOf(poll);
    final data = PollData(
      keep: poll.keepUserIds,
      skip: poll.skipUserIds,
      remaining: _remaining,
      phase: phase,
      presence: presence,
      animate: _animate && _built,
      anchor: widget.effects ? _anchor : null,
      controls: _controls(poll),
    );
    _built = true;
    return widget.builder(context, data, false);
  }
}
