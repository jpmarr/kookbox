import 'package:material_ui/material_ui.dart';

import '../../domain/room_strip.dart';
import '../../theme/core_tokens.dart';
import '../../ui/avatar.dart';
import '../common.dart';
import '../skin.dart';
import '../skin_scope.dart';
import 'materials.dart';

class NeoGelToast extends StatelessWidget {
  const NeoGelToast(this.d, {super.key});

  final ToastData d;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final error = d.kind == ToastKind.error;
    final vote = d.kind == ToastKind.vote;
    final ink = t.color(Tk.onSurface);
    final sub = [
      ?d.detail,
      if (d.count > 1) '${d.position} of ${d.count}',
    ].join('  ·  ');
    final actor = d.actor;
    return GlassPanel(
      radius: 16,
      blur: true,
      base: Color.lerp(
        t.color(Tk.backgroundAlt),
        t.color(Tk.background),
        .1,
      )!.withValues(alpha: .85),
      rim: .14,
      rimColor: error
          ? t.color(Tk.danger)
          : vote
          ? t.color(Tk.accent).withValues(alpha: .7)
          : null,
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
      child: Row(
        children: [
          if (actor != null)
            actorBadge(actor, 30)
          else
            Icon(
              error
                  ? Icons.error_outline
                  : vote
                  ? Icons.how_to_vote_outlined
                  : Icons.music_note,
              size: 22,
              color: error ? t.color(Tk.danger) : t.color(Tk.accent),
            ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text.rich(
                  runsSpan(
                    d.runs,
                    figtree(13.5, 500, ink),
                    figtree(13.5, 800, ink),
                  ),
                ),
                if (sub.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      sub,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: figtree(11, 500, glassWhite(t, .58)),
                    ),
                  ),
              ],
            ),
          ),
          for (final a in d.actions) ...[
            const SizedBox(width: 8),
            GelButton(
              key: Key('toast-action-${a.label}'),
              onPressed: a.onPressed,
              tint: switch (a.tone) {
                ToastActionTone.keep => t.color(NgTk.keep),
                ToastActionTone.skip => t.color(Tk.danger),
                ToastActionTone.neutral => null,
              },
              child: Text(a.label),
            ),
          ],
        ],
      ),
    );
  }
}

class NeoGelStatus extends StatelessWidget {
  const NeoGelStatus(this.d, {super.key});

  final StatusData d;

  static const _disc = 104.0;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final actor = d.actor;
    return Center(
      widthFactor: 1,
      heightFactor: 1,
      child: SizedBox.square(
        dimension: _disc + 14,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              width: _disc,
              height: _disc,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: t.color(Tk.background).withValues(alpha: .45),
                      blurRadius: 24,
                    ),
                  ],
                ),
                child: GlassPanel(
                  radius: _disc / 2,
                  blur: true,
                  fill: .12,
                  rim: .22,
                  base: t.color(Tk.background).withValues(alpha: .45),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        statusGlyphIcon(d.glyph),
                        size: d.label == null ? 52 : 42,
                        color: t.color(Tk.onSurface),
                      ),
                      if (d.label != null)
                        Text(
                          d.label!,
                          style: figtree(12.5, 700, glassWhite(t, .8)),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (actor != null)
              Positioned(right: 0, bottom: 0, child: actorBadge(actor, 40)),
          ],
        ),
      ),
    );
  }
}

class NeoGelQuotaStrip extends StatelessWidget {
  const NeoGelQuotaStrip(this.d, {super.key});

  final QuotaData d;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final line = d.line;
    final accent = switch (line.tone) {
      StripTone.normal => t.color(Tk.balloon),
      StripTone.warning => t.color(NgTk.accentAlt),
      StripTone.danger => t.color(Tk.danger),
    };
    return GlassPanel(
      radius: 999,
      fill: .07,
      rim: .1,
      blur: d.floating,
      base: d.floating ? barBase(t, .85) : null,
      rimColor: line.tone == StripTone.normal
          ? null
          : accent.withValues(alpha: .45),
      padding: EdgeInsets.fromLTRB(12, 6, d.actionLabel == null ? 12 : 5, 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(stripIconData(line.icon), size: 15, color: accent),
          const SizedBox(width: 6),
          Flexible(
            child: Text.rich(
              runsSpan(
                line.runs,
                figtree(12.5, 500, glassWhite(t, .8)),
                figtree(12.5, 800, accent),
              ),
            ),
          ),
          if (d.actionLabel != null) ...[
            const SizedBox(width: 8),
            GelButton(onPressed: d.onAction, child: Text(d.actionLabel!)),
          ],
        ],
      ),
    );
  }
}

class NeoGelQuotaBadge extends StatelessWidget {
  const NeoGelQuotaBadge(this.d, {super.key});

  final QuotaBadgeData d;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final fill = d.tone == StripTone.normal
        ? t.color(Tk.balloon)
        : t.color(NgTk.accentAlt);
    return Container(
      constraints: const BoxConstraints(minWidth: 22),
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: t.color(Tk.background), width: 2),
      ),
      child: Text(
        d.label,
        style: figtree(11.5, 800, t.color(Tk.onBalloon)).copyWith(
          height: 1,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
