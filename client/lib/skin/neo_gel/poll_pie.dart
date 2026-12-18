import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/poll.dart';
import '../../motion/fx_level.dart';
import '../../motion/motion_scope.dart';
import '../../motion/retarget.dart';
import '../../protocol/protocol.dart';
import '../../theme/core_tokens.dart';
import '../../theme/tokens.dart';
import '../common.dart';
import '../skin.dart';
import '../skin_scope.dart';
import 'materials.dart';

Color pollSilver(ThemeTokens t) =>
    Color.lerp(t.color(Tk.onSurface), t.color(Tk.muted), .15)!;

String pollSemantics(PollData d) {
  final keep = d.keep.length, skip = d.skip.length;
  final verdict = switch (d.phase) {
    PollPhase.running => switch (predict(keep, skip)) {
      PollPhase.votedOff => 'will be voted off',
      _ => 'will stay',
    },
    PollPhase.votedOff => 'voted off',
    PollPhase.kept || PollPhase.tied => 'stays',
    PollPhase.cancelled => 'cancelled',
  };
  return 'Skip vote: $skip to skip, $keep to keep, $verdict';
}

class NeoGelPollPie extends StatefulWidget {
  const NeoGelPollPie(this.d, {super.key, this.size = 56});

  final PollData d;
  final double size;

  @override
  State<NeoGelPollPie> createState() => _NeoGelPollPieState();
}

class _NeoGelPollPieState extends State<NeoGelPollPie> {
  final _weights = <String, Retarget<double>>{};
  List<String> get _order => [...widget.d.keep, ...widget.d.skip];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(NeoGelPollPie old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final motion = MotionScope.of(context);
    final animate = widget.d.animate && !motion.profile.reduced;
    final ids = _order.toSet();
    for (final id in _weights.keys.where((k) => !ids.contains(k)).toList()) {
      _weights.remove(id)!.dispose();
    }
    for (final id in ids) {
      if (_weights.containsKey(id)) continue;
      final w = Retarget(
        animate ? 0.0 : 1.0,
        clock: motion.clock,
        codec: const DoubleVector(),
      )..addListener(_changed);
      _weights[id] = w;
      if (animate) w.springTo(1, spring: motion.profile.voteSpring);
    }
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final w in _weights.values) {
      w.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final d = widget.d;
    final presence = d.presence;
    final wedges = [
      for (final id in d.keep) (_weights[id]?.value ?? 1, t.color(NgTk.keep)),
      for (final id in d.skip) (_weights[id]?.value ?? 1, t.color(Tk.danger)),
    ];
    return Semantics(
      label: pollSemantics(d),
      child: SizedBox.square(
        dimension: widget.size,
        child: Transform.rotate(
          angle: -(1 - presence) * math.pi,
          child: Transform.scale(
            scale: math.max(0, presence),
            child: CustomPaint(
              painter: _PiePainter(
                wedges: wedges,
                remaining: d.remaining,
                glow: context.fxLevel != FxLevel.off,
                t: t,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PiePainter extends CustomPainter {
  _PiePainter({
    required this.wedges,
    required this.remaining,
    required this.glow,
    required this.t,
  }) : super(repaint: remaining);

  final List<(double, Color)> wedges;
  final ValueListenable<double> remaining;
  final bool glow;
  final ThemeTokens t;

  static const _gap = 7 * math.pi / 180;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final half = size.shortestSide / 2;
    final outer = half * .86;
    final inner = half * .62;
    final well = half * .52;

    final total = wedges.fold(0.0, (s, w) => s + math.max(0, w.$1));
    if (total > 0) {
      final blur = MaskFilter.blur(BlurStyle.normal, half * .07);
      var start = -math.pi / 2;
      for (final (w, colour) in wedges) {
        final weight = math.max(0.0, w);
        final sweep = 2 * math.pi * weight / total;
        final gap = wedges.length > 1 ? math.min(_gap, sweep * .3) : 0.0;
        final arc = sweep - gap;
        if (arc > 0) {
          final r = inner + (outer - inner) * math.min(weight, 1.1);
          final path = _segment(c, r, inner, start + gap / 2, arc);
          if (glow) {
            canvas.drawPath(
              path,
              Paint()
                ..color = colour
                ..maskFilter = blur,
            );
          }
          canvas.drawPath(path, Paint()..color = colour);
        }
        start += sweep;
      }
    }

    canvas.drawCircle(c, well, Paint()..color = glassWhite(t, .07));
    final left = remaining.value.clamp(0.0, 1.0);
    if (left > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: well),
        -math.pi / 2,
        2 * math.pi * left,
        true,
        Paint()..color = pollSilver(t),
      );
    }
  }

  static Path _segment(
    Offset c,
    double outer,
    double inner,
    double a,
    double sweep,
  ) {
    if (sweep >= 2 * math.pi - 1e-6) {
      return Path()
        ..fillType = PathFillType.evenOdd
        ..addOval(Rect.fromCircle(center: c, radius: outer))
        ..addOval(Rect.fromCircle(center: c, radius: inner));
    }
    return Path()
      ..arcTo(Rect.fromCircle(center: c, radius: outer), a, sweep, true)
      ..arcTo(
        Rect.fromCircle(center: c, radius: inner),
        a + sweep,
        -sweep,
        false,
      )
      ..close();
  }

  @override
  bool shouldRepaint(_PiePainter old) =>
      !listEquals(old.wedges, wedges) ||
      old.remaining != remaining ||
      old.glow != glow ||
      old.t != t;
}

class NeoGelPollBurst extends StatefulWidget {
  const NeoGelPollBurst({
    super.key,
    required this.colour,
    this.onDone,
    this.size = 140,
  });

  final Color colour;
  final VoidCallback? onDone;
  final double size;

  @override
  State<NeoGelPollBurst> createState() => _NeoGelPollBurstState();
}

class _NeoGelPollBurstState extends State<NeoGelPollBurst> {
  Retarget<double>? _progress;
  late int _count;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_progress != null) return;
    final motion = MotionScope.of(context);
    final level = context.fxLevel;
    _count = switch (level) {
      FxLevel.off => 0,
      FxLevel.lite => 12,
      FxLevel.full => 28,
    };
    final p = _progress = Retarget(
      0.0,
      clock: motion.clock,
      codec: const DoubleVector(),
    )..addListener(() => setState(() {}));
    if (_count == 0 || motion.profile.reduced) {
      _count = 0;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => widget.onDone?.call(),
      );
      return;
    }
    p
        .animateTo(
          1,
          duration: motion.profile.standard * 1.6,
          curve: Curves.easeOutCubic,
        )
        .then((_) => widget.onDone?.call());
  }

  @override
  void dispose() {
    _progress?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_count == 0) return const SizedBox.shrink();
    return IgnorePointer(
      child: SizedBox.square(
        dimension: widget.size,
        child: CustomPaint(
          painter: _BurstPainter(
            _progress!.value,
            _count,
            widget.colour,
            context.tokens.color(Tk.balloon),
            glow: context.fxLevel == FxLevel.full,
          ),
        ),
      ),
    );
  }
}

class _BurstPainter extends CustomPainter {
  _BurstPainter(
    this.t,
    this.count,
    this.colour,
    this.spark, {
    this.glow = true,
  });

  final double t;
  final int count;
  final Color colour, spark;
  final bool glow;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final reach = size.shortestSide / 2;
    final fade = 1 - t;
    if (glow) {
      canvas.drawCircle(
        c,
        reach * (.25 + .5 * t),
        Paint()
          ..color = colour.withValues(alpha: .35 * fade)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, reach * .25),
      );
    }
    canvas.drawCircle(
      c,
      reach * (.2 + .7 * t),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3 * fade
        ..color = colour.withValues(alpha: .8 * fade),
    );
    for (var i = 0; i < count; i++) {
      final a = 2 * math.pi * i / count + (i.isEven ? .1 : -.05);
      final speed = .55 + .45 * ((i * 37) % 11) / 10;
      final d = reach * (.2 + .8 * speed * t);
      final p = c + Offset(math.cos(a), math.sin(a)) * d;
      canvas.drawCircle(
        p,
        (i % 3 == 0 ? 3.2 : 2.2) * (1 - t * .7),
        Paint()..color = (i % 4 == 0 ? spark : colour).withValues(alpha: fade),
      );
    }
  }

  @override
  bool shouldRepaint(_BurstPainter old) =>
      old.t != t || old.colour != colour || old.count != count;
}

class NeoGelPollControls extends StatelessWidget {
  const NeoGelPollControls(this.c, {super.key, this.scale = 1});

  final PollControls c;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final mine = c.mine;
    final label = figtree(11.5 * scale, 600, glassWhite(t, .7));
    return SizedBox(
      height: 34 * scale,
      child: Row(
        children: [
          Expanded(
            child: Text(
              c.status,
              key: const Key('poll-status'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: label,
            ),
          ),
          if (mine != null)
            Text(
              mine == VoteChoice.VOTE_CHOICE_KEEP
                  ? 'You voted keep'
                  : 'You voted skip',
              key: const Key('poll-mine'),
              style: figtree(
                11.5 * scale,
                700,
                mine == VoteChoice.VOTE_CHOICE_KEEP
                    ? t.color(NgTk.keep)
                    : t.color(Tk.danger),
              ),
            )
          else ...[
            if (c.onKeep case final keep?)
              _VoteButton(
                key: const Key('vote-keep'),
                label: 'Keep',
                icon: Icons.thumb_up_rounded,
                colour: t.color(NgTk.keep),
                onPressed: keep,
                scale: scale,
              ),
            if (c.onSkip case final skip?) ...[
              SizedBox(width: 6 * scale),
              _VoteButton(
                key: const Key('vote-skip'),
                label: 'Skip',
                icon: Icons.thumb_down_rounded,
                colour: t.color(Tk.danger),
                onPressed: skip,
                scale: scale,
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _VoteButton extends StatelessWidget {
  const _VoteButton({
    super.key,
    required this.label,
    required this.icon,
    required this.colour,
    required this.onPressed,
    required this.scale,
  });

  final String label;
  final IconData icon;
  final Color colour;
  final VoidCallback onPressed;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      label: 'Vote to ${label.toLowerCase()}',
      onTap: onPressed,
      excludeSemantics: true,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              onPressed();
              return null;
            },
          ),
        },
        child: GestureDetector(
          onTap: onPressed,
          child: SizedBox(
            height: 28 * scale,
            child: GelSurface(
              kind: GelKind.candy,
              radius: 14 * scale,
              tint: colour,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 10 * scale),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      icon,
                      size: 14 * scale,
                      color: foregroundOn(colour, t),
                    ),
                    SizedBox(width: 4 * scale),
                    Text(
                      label,
                      style: figtree(12 * scale, 750, foregroundOn(colour, t)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
