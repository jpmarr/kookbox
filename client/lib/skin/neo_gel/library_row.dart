import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme/core_tokens.dart';
import '../../ui/source_badge.dart';
import '../common.dart';
import '../skin.dart';
import '../skin_scope.dart';
import '../star_rater.dart';
import 'materials.dart';

class NeoGelLibraryRow extends StatelessWidget {
  const NeoGelLibraryRow(this.d, {super.key});

  final LibraryRowData d;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final muted = glassWhite(t, .58);
    final indent = 14.0 + 20 * d.depth;
    switch (d.kind) {
      case LibraryRowKind.header:
        return Padding(
          padding: EdgeInsets.fromLTRB(indent + 4, 18, 14, 4),
          child: Row(
            children: [
              Text(
                d.title.toUpperCase(),
                style: figtree(
                  11,
                  800,
                  glassWhite(t, .72),
                ).copyWith(letterSpacing: 1.6),
              ),
              if (d.subtitle.isNotEmpty) ...[
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    d.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: figtree(11, 500, muted),
                  ),
                ),
              ],
            ],
          ),
        );
      case LibraryRowKind.loading || LibraryRowKind.failed:
        final failed = d.kind == LibraryRowKind.failed;
        return InkWell(
          onTap: d.onTap,
          child: Padding(
            padding: EdgeInsets.only(left: indent + 6),
            child: Row(
              children: [
                if (failed)
                  Icon(Icons.refresh, size: 16, color: t.color(Tk.danger))
                else
                  SizedBox.square(
                    dimension: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: t.color(Tk.accent),
                    ),
                  ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    d.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: figtree(12.5, 550, muted),
                  ),
                ),
              ],
            ),
          ),
        );
      case LibraryRowKind.more:
        final colour = d.onTap == null ? muted : t.color(Tk.accent);
        return InkWell(
          onTap: d.onTap,
          child: Padding(
            padding: EdgeInsets.only(left: indent + 4),
            child: Row(
              children: [
                Icon(Icons.expand_more, size: 18, color: colour),
                const SizedBox(width: 8),
                Text(d.title, style: figtree(12.5, 700, colour)),
              ],
            ),
          ),
        );
      case LibraryRowKind.artist ||
          LibraryRowKind.album ||
          LibraryRowKind.loose ||
          LibraryRowKind.track:
        return LayoutBuilder(
          builder: (context, c) => _item(context, c.maxWidth),
        );
    }
  }

  double _pillsWidth(
    BuildContext context,
    List<(String, String, IconData?)> statuses,
  ) => statuses.fold(
    0.0,
    (w, s) =>
        w +
        23 +
        (s.$3 == null ? 0 : 14) +
        textWidth(context, s.$1, figtree(10.5, 750, Colors.white)),
  );

  double _titleReserve(BuildContext context) =>
      96 * MediaQuery.textScalerOf(context).scale(14) / 14;

  bool _requestFits(BuildContext context, double maxWidth) {
    if (!d.requestable) return true;
    final request =
        6 +
        math.max(
          56.0,
          textWidth(context, 'Request', figtree(12.5, 750, Colors.white)) + 28,
        );
    final fixed =
        20.0 +
        20 * d.depth +
        16 +
        42 +
        (d.stars > 0 ? 48 : 0) +
        (d.sourceBadge != null ? 2 * spotifyMinSize : 0) +
        (d.menu ? 52 : 0);
    return maxWidth - fixed - request >= _titleReserve(context);
  }

  Widget _item(BuildContext context, double maxWidth) {
    final compact = maxWidth < 480;
    final iconRequest = compact || !_requestFits(context, maxWidth);
    final t = context.tokens;
    final muted = glassWhite(t, .58);
    final banned = d.banned != null;
    final track = d.track;
    final isTrack = d.kind == LibraryRowKind.track;
    final top = d.depth == 0;
    final selected = d.selected ?? false;
    final leading = switch (d.kind) {
      _ when d.selected != null => Icon(
        selected ? Icons.check_box : Icons.check_box_outline_blank,
        key: const Key('row-select'),
        size: 22,
        color: selected ? t.color(Tk.accent) : muted,
      ),
      LibraryRowKind.track when track != null => ArtThumb(
        track: track,
        size: 32,
        radius: 7,
      ),
      _ => AnimatedRotation(
        turns: d.expanded ? .25 : 0,
        duration: const Duration(milliseconds: 150),
        child: Icon(Icons.chevron_right, size: 20, color: muted),
      ),
    };
    final titleColour = banned ? t.color(Tk.danger) : t.color(Tk.onSurface);
    final statuses = [
      if (d.isNew) ('New', Tk.accent, null),
      if (d.queued case final q?) (q, NgTk.keep, Icons.queue_music),
      if (d.banned case final b?) (b, Tk.danger, Icons.block),
    ];
    Widget? text(bool fold) => fold && statuses.isNotEmpty
        ? Text.rich(
            TextSpan(
              children:
                  [
                        for (final (label, key, _) in statuses)
                          TextSpan(
                            text: label,
                            style: figtree(11.5, 750, pillLabel(key).color(t)),
                          ),
                        if (d.subtitle.isNotEmpty) TextSpan(text: d.subtitle),
                      ]
                      .expand((s) => [const TextSpan(text: ' · '), s])
                      .skip(1)
                      .toList(),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: figtree(11.5, 500, muted),
          )
        : d.subtitle.isEmpty
        ? null
        : Text(
            d.subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: figtree(11.5, 500, muted),
          );
    Widget? subtitle(bool fold) {
      final line = text(fold);
      if (d.tags.isEmpty) return line;
      return Row(
        children: [
          if (line != null) Flexible(child: line),
          for (final tag in d.tags.take(3)) Flexible(child: _TagChip(tag)),
          if (d.tags.length > 3) _TagChip('+${d.tags.length - 3}'),
        ],
      );
    }

    final radius = BorderRadius.circular(t.number(Tk.radiusTile));
    return Padding(
      padding: EdgeInsets.fromLTRB(
        (compact ? 6.0 : 10.0) + (compact ? 12 : 20) * d.depth,
        2,
        compact ? 6 : 10,
        2,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          color: selected ? t.color(Tk.accent).withValues(alpha: .14) : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: d.onTap,
            hoverColor: glassWhite(t, .05),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  SizedBox(width: 32, child: Center(child: leading)),
                  const SizedBox(width: 10),
                  if (d.cover case final cover?) ...[
                    cover,
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, inner) {
                        final fold =
                            compact ||
                            _pillsWidth(context, statuses) >
                                inner.maxWidth - _titleReserve(context);
                        return Row(
                          children: [
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    d.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: figtree(
                                      top || isTrack ? 14 : 13.5,
                                      top ? 700 : 600,
                                      titleColour,
                                    ),
                                  ),
                                  ?subtitle(fold),
                                ],
                              ),
                            ),
                            if (!fold)
                              for (final (label, key, icon) in statuses)
                                _Pill(label, key, icon: icon),
                          ],
                        );
                      },
                    ),
                  ),
                  if (d.stars > 0)
                    StarRater(
                      key: const Key('row-stars'),
                      value: d.stars,
                      size: 12,
                      label: d.othersRating ? 'Their rating' : 'Your rating',
                      colour: d.othersRating
                          ? t.color(NgTk.accentAlt)
                          : t.color(Tk.balloon),
                      emptyColour: glassWhite(t, .3),
                    ),
                  ?d.sourceBadge,
                  if (d.requestable) ...[
                    const SizedBox(width: 6),
                    _RequestButton(
                      onPressed: d.onRequest,
                      hint: d.requestHint,
                      compact: iconRequest,
                    ),
                  ],
                  if (d.menu && !compact) const SizedBox(width: 52),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.label, this.colourKey, {this.icon});

  final String label;
  final String colourKey;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final colour = t.color(colourKey);
    final ink = pillLabel(colourKey).color(t);
    return Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: colour.withValues(alpha: colour.a * .16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colour.withValues(alpha: colour.a * .55)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: ink),
            const SizedBox(width: 3),
          ],
          Text(label, style: figtree(10.5, 750, ink)),
        ],
      ),
    );
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip(this.tag);

  final String tag;

  @override
  Widget build(BuildContext context) {
    final colour = glassWhite(context.tokens, .72);
    return Container(
      margin: const EdgeInsets.only(left: 5),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: glassWhite(context.tokens, .08),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        tag,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: figtree(10, 650, colour),
      ),
    );
  }
}

class _RequestButton extends StatelessWidget {
  const _RequestButton({
    required this.onPressed,
    this.hint,
    this.compact = false,
  });

  final VoidCallback? onPressed;
  final String? hint;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final accent = t.color(Tk.accent);
    if (compact) {
      return IconButton.filled(
        onPressed: onPressed,
        tooltip: hint ?? 'Request',
        visualDensity: VisualDensity.compact,
        iconSize: 18,
        style: IconButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: t.color(Tk.onAccent),
          disabledBackgroundColor: glassWhite(t, .08),
          disabledForegroundColor: glassWhite(t, .4),
        ),
        icon: const Icon(Icons.playlist_add),
      );
    }
    final button = FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: accent,
        foregroundColor: t.color(Tk.onAccent),
        disabledBackgroundColor: glassWhite(t, .08),
        disabledForegroundColor: glassWhite(t, .4),
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        textStyle: figtree(12.5, 750, accent),
        shape: const StadiumBorder(),
      ),
      child: const Text('Request'),
    );
    return hint == null ? button : Tooltip(message: hint, child: button);
  }
}
