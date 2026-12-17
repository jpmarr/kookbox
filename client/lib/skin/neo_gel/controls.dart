import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../motion/motion_scope.dart';
import '../../theme/core_tokens.dart';
import '../../theme/tokens.dart';
import '../common.dart';
import '../skin.dart';
import '../skin_scope.dart';
import 'materials.dart';
import 'tiles.dart';

class NeoGelPollPie extends StatelessWidget {
  const NeoGelPollPie(this.d, {super.key, this.size = 56});

  final PollData d;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final colours = [
      t.color(NgTk.keep),
      t.color(Tk.danger),
      t.color(Tk.accent),
      t.color(Tk.balloon),
    ];
    return Semantics(
      label: [for (final o in d.options) '${o.label} ${o.votes}'].join(', '),
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _PiePainter(d, colours, t)),
      ),
    );
  }
}

class _PiePainter extends CustomPainter {
  _PiePainter(this.d, this.colours, this.t);

  final PollData d;
  final List<Color> colours;
  final ThemeTokens t;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final ring = size.shortestSide * .09;
    final silver = Color.lerp(t.color(Tk.onSurface), t.color(Tk.muted), .15)!;
    canvas.drawCircle(
      rect.center,
      size.shortestSide / 2 - ring / 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = ring
        ..color = glassWhite(t, .12),
    );
    canvas.drawArc(
      rect.deflate(ring / 2),
      -math.pi / 2,
      2 * math.pi * d.remaining.clamp(0, 1),
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = ring
        ..color = silver
        ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 3),
    );
    final pie = rect.deflate(ring * 1.6);
    final votes = [
      for (final (i, o) in d.options.indexed)
        for (var v = 0; v < o.votes; v++) i,
    ];
    final bg = t.color(Tk.background);
    if (votes.isEmpty) {
      canvas.drawOval(pie, Paint()..color = glassWhite(t, .1));
    } else {
      final sweep = 2 * math.pi / votes.length;
      for (final (n, i) in votes.indexed) {
        canvas.drawArc(
          pie,
          -math.pi / 2 + n * sweep,
          sweep,
          true,
          Paint()..color = colours[i % colours.length],
        );
      }
      if (votes.length > 1) {
        final sep = Paint()
          ..color = bg
          ..strokeWidth = math.max(1.5, pie.width * .035);
        for (var n = 0; n < votes.length; n++) {
          final a = -math.pi / 2 + n * sweep;
          canvas.drawLine(
            pie.center,
            pie.center + Offset(math.cos(a), math.sin(a)) * pie.width / 2,
            sep,
          );
        }
      }
    }
    canvas.drawOval(
      pie,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = bg,
    );
    canvas.drawOval(
      pie,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.center,
          colors: [glassWhite(t, .4), glassWhite(t, 0)],
        ).createShader(pie),
    );
  }

  @override
  bool shouldRepaint(_PiePainter old) =>
      old.d.remaining != d.remaining ||
      !listEquals(_votes(old.d), _votes(d)) ||
      !listEquals(old.colours, colours) ||
      old.t != t;

  static List<int> _votes(PollData d) => [for (final o in d.options) o.votes];
}

class NeoGelTabBar extends StatelessWidget {
  const NeoGelTabBar(this.d, {super.key});

  final TabBarData d;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final motion = MotionScope.of(context).profile;
    return GlassPanel(
      radius: 24,
      base: Color.lerp(
        t.color(Tk.backgroundAlt),
        t.color(Tk.background),
        .2,
      )!.withValues(alpha: .72),
      rim: .12,
      blur: true,
      padding: const EdgeInsets.all(8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, (icon, label)) in d.tabs.indexed)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: _Tab(
                key: ValueKey('tab-$i'),
                icon: icon,
                label: label,
                selected: i == d.selected,
                onTap: () => d.onSelect(i),
                duration: motion.toggle,
                curve: motion.move,
              ),
            ),
        ],
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.duration,
    required this.curve,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Duration duration;
  final Curve curve;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final fg = selected ? t.color(Tk.onSurface) : glassWhite(t, .6);
    final body = AnimatedSize(
      duration: duration,
      curve: curve,
      alignment: Alignment.centerLeft,
      child: SizedBox(
        height: 44,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: selected ? 16 : 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: fg),
              if (selected) ...[
                const SizedBox(width: 8),
                Text(label, style: figtree(14, 700, fg)),
              ],
            ],
          ),
        ),
      ),
    );
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Stack(
            children: [
              Positioned.fill(
                child: AnimatedOpacity(
                  opacity: selected ? 1 : 0,
                  duration: duration,
                  curve: curve,
                  child: const GelSurface(
                    kind: GelKind.glass,
                    radius: 22,
                    child: SizedBox.expand(),
                  ),
                ),
              ),
              body,
            ],
          ),
        ),
      ),
    );
  }
}

class NeoGelToast extends StatelessWidget {
  const NeoGelToast(this.d, {super.key});

  final ToastData d;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final error = d.kind == ToastKind.error;
    return GlassPanel(
      radius: 16,
      blur: true,
      base: Color.lerp(
        t.color(Tk.backgroundAlt),
        t.color(Tk.background),
        .1,
      )!.withValues(alpha: .85),
      rim: .14,
      rimColor: error ? t.color(Tk.danger) : null,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Icon(
            error ? Icons.error_outline : Icons.music_note,
            size: 20,
            color: error ? t.color(Tk.danger) : t.color(Tk.accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              d.message,
              style: figtree(13.5, 550, t.color(Tk.onSurface)),
            ),
          ),
        ],
      ),
    );
  }
}

class NeoGelStatus extends StatelessWidget {
  const NeoGelStatus(this.d, {super.key});

  final StatusData d;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
      child: GlassPanel(
        radius: 999,
        blur: true,
        fill: .09,
        rimColor: t.color(Tk.balloon).withValues(alpha: .5),
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
        child: Row(
          children: [
            Icon(Icons.wifi_tethering, size: 18, color: t.color(Tk.balloon)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                d.text,
                style: figtree(13, 600, t.color(Tk.onSurface)),
              ),
            ),
            if (d.actionLabel != null)
              GelButton(onPressed: d.onAction, child: Text(d.actionLabel!))
            else
              const SizedBox(height: 34),
          ],
        ),
      ),
    );
  }
}

String _clock(Duration d) {
  final s = d.inSeconds;
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, r = s % 60;
  final mm = h > 0 ? m.toString().padLeft(2, '0') : '$m';
  return '${h > 0 ? '$h:' : ''}$mm:${r.toString().padLeft(2, '0')}';
}

class NeoGelQuotaStrip extends StatelessWidget {
  const NeoGelQuotaStrip(this.d, {super.key});

  final QuotaData d;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final left = math.max(0, d.limit - d.used);
    final base = figtree(12.5, 500, glassWhite(t, .78));
    final strong = figtree(12.5, 800, t.color(Tk.balloon));
    final wait = d.resetsIn;
    return GlassPanel(
      radius: 999,
      fill: .07,
      rim: .1,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.timer_outlined, size: 15, color: glassWhite(t, .78)),
          const SizedBox(width: 6),
          Flexible(
            child: Text.rich(
              TextSpan(
                style: base,
                children: [
                  if (left == 0 && wait != null) ...[
                    const TextSpan(text: 'You can request in '),
                    TextSpan(text: _clock(wait), style: strong),
                  ] else ...[
                    TextSpan(text: '$left', style: strong),
                    TextSpan(text: ' of ${d.limit} requests left'),
                    if (wait != null) ...[
                      const TextSpan(text: ' · resets in '),
                      TextSpan(text: _clock(wait), style: strong),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class NeoGelChartRow extends StatelessWidget {
  const NeoGelChartRow(this.d, {super.key});

  final ChartRowData d;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final numeral = figtree(34, 850, t.color(Tk.onSurface), height: 1);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: GlassPanel(
        radius: t.number(Tk.radiusTile),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Row(
          children: [
            SizedBox(
              width: 52,
              child: Stack(
                children: [
                  Text(
                    '${d.rank}',
                    style: numeral.copyWith(
                      foreground: Paint()
                        ..style = PaintingStyle.stroke
                        ..strokeWidth = 2
                        ..color = t.color(Tk.accent),
                      color: null,
                    ),
                  ),
                  Text(
                    '${d.rank}',
                    style: numeral.copyWith(
                      color: t.color(Tk.background).withValues(alpha: .6),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    d.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: figtree(14, 650, t.color(Tk.onSurface)),
                  ),
                  Text(
                    d.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: figtree(11.5, 500, glassWhite(t, .55)),
                  ),
                ],
              ),
            ),
            _Delta(d.delta),
          ],
        ),
      ),
    );
  }
}

class _Delta extends StatelessWidget {
  const _Delta(this.delta);

  final int delta;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    if (delta == 0) {
      return Text('–', style: figtree(14, 600, glassWhite(t, .5)));
    }
    final up = delta > 0;
    final c = up ? t.color(NgTk.keep) : t.color(Tk.danger);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(up ? Icons.arrow_drop_up : Icons.arrow_drop_down, color: c),
        Text('${delta.abs()}', style: figtree(13, 700, c)),
      ],
    );
  }
}

class NeoGelProgress extends StatelessWidget {
  const NeoGelProgress({super.key, required this.value, this.height = 6});

  final double value, height;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final v = value.clamp(0.0, 1.0);
    final knob = height * 2.4;
    return SizedBox(
      key: const Key('track-progress'),
      height: knob,
      child: LayoutBuilder(
        builder: (context, box) {
          final x = box.maxWidth * v;
          return Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.centerLeft,
            children: [
              Container(
                height: height,
                decoration: BoxDecoration(
                  color: glassWhite(t, .14),
                  borderRadius: BorderRadius.circular(height),
                ),
              ),
              Container(
                width: x,
                height: height,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(height),
                  gradient: LinearGradient(
                    colors: [t.color(Tk.accent), t.color(NgTk.accentAlt)],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: t.color(Tk.accent).withValues(alpha: .7),
                      blurRadius: 12,
                    ),
                  ],
                ),
              ),
              Positioned(
                left: x - knob / 2,
                child: Container(
                  width: knob,
                  height: knob,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: t.color(Tk.onSurface),
                    boxShadow: [
                      BoxShadow(
                        color: glassWhite(t, .2),
                        spreadRadius: height * .6,
                      ),
                      BoxShadow(
                        color: t.color(NgTk.accentAlt).withValues(alpha: .9),
                        blurRadius: 14,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class NeoGelHero extends StatelessWidget {
  const NeoGelHero(this.d, {super.key});

  final HeroData d;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      NeoGelPlayingTile(PlayingData(entry: d.entry, large: true)),
      if (d.elapsedMs != null && d.durationMs > 0)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 8),
          child: HeroProgress(
            data: d,
            bar: (v) => NeoGelProgress(value: v, height: 8),
          ),
        ),
    ],
  );
}
