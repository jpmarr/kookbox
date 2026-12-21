import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../../motion/choreographed_queue.dart';
import '../../motion/content_morph.dart';
import '../../motion/fx_level.dart';
import '../../protocol/protocol.dart';
import '../../theme/core_tokens.dart';
import '../../ui/avatar.dart';
import '../../ui/source_badge.dart';
import '../../ui/track_info.dart';
import '../common.dart';
import '../skin.dart';
import '../skin_scope.dart';
import '../star_rater.dart';
import 'controls.dart';
import 'materials.dart';
import 'poll_pie.dart';

class NeoGelAvatar extends StatelessWidget {
  const NeoGelAvatar(this.d, {super.key});

  final AvatarData d;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final fg = foregroundOn(d.colour, t);
    final rim = (d.size * .078).clamp(1.5, 3.5);
    return Container(
      width: d.size,
      height: d.size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: d.colour,
        border: Border.all(color: t.color(Tk.onSurface), width: rim),
        boxShadow: [
          BoxShadow(
            color: t.color(Tk.background).withValues(alpha: .55),
            blurRadius: d.size / 4,
            offset: Offset(0, d.size / 11),
          ),
        ],
      ),
      foregroundDecoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.center,
          colors: [glassWhite(t, .35), glassWhite(t, 0)],
        ),
      ),
      alignment: Alignment.center,
      child: framedPicture(
        d,
        circle: true,
        d.icon == null
            ? Text(d.initial, style: figtree(d.size * .4, 750, fg))
            : Icon(d.icon, size: d.size * .5, color: fg),
      ),
    );
  }
}

Widget requesterAvatar(BuildContext context, QueueEntry e, double size) {
  final t = context.tokens;
  final id = e.requestedByUserId;
  if (id.isEmpty) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: glassWhite(t, .18),
        border: Border.all(color: glassWhite(t, .6), width: 2),
      ),
      child: Icon(Icons.shuffle, size: size * .5, color: t.color(Tk.onSurface)),
    );
  }
  return Tooltip(message: requester(e), child: requesterBadge(e, size));
}

Widget? recipientAvatar(BuildContext context, QueueEntry e, double size) {
  final badge = recipientBadge(e, size);
  if (badge == null) return null;
  return KeyedSubtree(
    key: const Key('dedication-recipient'),
    child: Tooltip(message: 'Dedicated to ${badge.name}', child: badge),
  );
}

Widget avatarOrPie(
  BuildContext context,
  QueueEntry e,
  double size, {
  PollData? poll,
}) {
  final avatar = requesterAvatar(context, e, size);
  final presence = poll?.presence ?? 0;
  if (poll == null || presence <= 0) return avatar;
  final pieSize = size * 1.15;
  return SizedBox(
    width: pieSize,
    height: pieSize,
    child: Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        if (presence < 1)
          Transform.translate(
            offset: Offset(-size * .9 * presence.clamp(0.0, 1.0), 0),
            child: Opacity(
              opacity: (1 - presence).clamp(0.0, 1.0),
              child: avatar,
            ),
          ),
        KeyedSubtree(
          key: poll.anchor,
          child: NeoGelPollPie(poll, key: const Key('poll-pie'), size: pieSize),
        ),
      ],
    ),
  );
}

Widget voteFailedBadge(BuildContext context, double scale) {
  final t = context.tokens;
  return Row(
    key: const Key('tile-vote-failed'),
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.shield_rounded, size: 11 * scale, color: t.color(NgTk.keep)),
      Text(' kept', style: figtree(11.5 * scale, 600, glassWhite(t, .55))),
    ],
  );
}

class Dedication extends StatelessWidget {
  const Dedication(
    this.e, {
    super.key,
    required this.fontSize,
    required this.avatarSize,
    this.maxLines,
    this.tailUnder,
  });

  final QueueEntry e;
  final double fontSize, avatarSize;
  final int? maxLines;

  /// Right-edge offset of the requester avatar's centre the bubble hangs under.
  final double? tailUnder;

  @override
  Widget build(BuildContext context) {
    final to = recipientAvatar(context, e, avatarSize);
    final bubble = Bubble(
      text: e.dedication,
      fontSize: fontSize,
      maxLines: maxLines,
      tailUnder: tailUnder,
    );
    if (tailUnder != null) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (to != null) ...[
            Padding(
              padding: const EdgeInsets.only(top: _tailDepth),
              child: to,
            ),
            SizedBox(width: avatarSize / 4),
          ],
          Flexible(child: bubble),
        ],
      );
    }
    if (to == null) return bubble;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(child: bubble),
        SizedBox(width: avatarSize / 4),
        to,
      ],
    );
  }
}

const _tailDepth = 7.0;

class Bubble extends StatelessWidget {
  const Bubble({
    super.key,
    required this.text,
    this.fontSize = 12,
    this.maxLines,
    this.tailUnder,
  });

  final String text;
  final double fontSize;
  final int? maxLines;
  final double? tailUnder;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final fill = t.color(Tk.balloon);
    final top = Color.lerp(fill, t.color(Tk.onSurface), .45)!;
    final under = tailUnder;
    return CustomPaint(
      painter: under == null
          ? _TailPainter(Color.lerp(top, fill, .45)!)
          : _TopTailPainter(top, under),
      child: Container(
        margin: under == null
            ? const EdgeInsets.only(left: 5)
            : const EdgeInsets.only(top: _tailDepth),
        constraints: BoxConstraints(minWidth: (under ?? 0) * 2),
        padding: EdgeInsets.symmetric(
          horizontal: fontSize * .75,
          vertical: fontSize * .5,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(fontSize * 1.1),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [top, fill],
          ),
          boxShadow: [
            BoxShadow(
              color: fill.withValues(alpha: .28),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Text(
          text,
          maxLines: maxLines,
          overflow: maxLines == null ? null : TextOverflow.ellipsis,
          style: figtree(fontSize, 600, t.color(Tk.onBalloon), height: 1.3),
        ),
      ),
    );
  }
}

class _TailPainter extends CustomPainter {
  _TailPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const y = 16.0;
    canvas.drawPath(
      Path()
        ..moveTo(0, y)
        ..lineTo(7, y - 6)
        ..lineTo(7, y + 6)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_TailPainter old) => old.color != color;
}

class _TopTailPainter extends CustomPainter {
  _TopTailPainter(this.color, this.fromRight);

  final Color color;
  final double fromRight;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width - fromRight;
    canvas.drawPath(
      Path()
        ..moveTo(x, 0)
        ..lineTo(x + 6, _tailDepth * 2)
        ..lineTo(x - 6, _tailDepth * 2)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_TopTailPainter old) =>
      old.color != color || old.fromRight != fromRight;
}

class NeoGelBalloon extends StatelessWidget {
  const NeoGelBalloon(this.d, {super.key});

  final BalloonData d;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Bubble(text: d.text, fontSize: 15),
        Padding(
          padding: const EdgeInsets.only(left: 14, top: 4),
          child: Text(d.author, style: figtree(12, 600, glassWhite(t, .6))),
        ),
      ],
    );
  }
}

class NeoGelPlayingTile extends StatelessWidget {
  const NeoGelPlayingTile(this.d, {super.key});

  final PlayingData d;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final e = d.entry;
    final scale = d.large ? 1.6 : 1.0;
    final radius = t.number(Tk.radiusPanel);
    if (e == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: GlassPanel(
          radius: radius,
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.music_off, color: glassWhite(t, .5)),
                  const SizedBox(width: 12),
                  if (d.transport?.pausedBy case final by?) ...[
                    actorBadge(by, 22 * scale),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(
                      d.transport?.status ?? 'Nothing playing',
                      key: d.transport?.status == null
                          ? null
                          : const Key('paused-by'),
                      style: figtree(16 * scale, 600, glassWhite(t, .7)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, box) => _playing(
        context,
        e,
        scale,
        radius,
        math.min(112 * scale, box.maxWidth * .3),
      ),
    );
  }

  Widget Function(double height)? _progress(QueueEntry e) {
    final listenable = d.progress;
    if (d.elapsedMs == null || e.track.durationMs <= 0 || listenable == null) {
      return null;
    }
    return (height) => ValueListenableBuilder<double>(
      valueListenable: listenable,
      builder: (context, v, _) =>
          NeoGelProgress(value: v, height: height, transport: d.transport),
    );
  }

  Widget _playing(
    BuildContext context,
    QueueEntry e,
    double scale,
    double radius,
    double art,
  ) {
    final t = context.tokens;
    final part = d.part;
    final c = d.collapse.clamp(0.0, 1.0);
    final full = art;
    art = lerpDouble(art, 40 * scale, c)!;
    final bar = _progress(e);
    final elapsed = d.elapsedMs ?? 0, duration = e.track.durationMs;
    final times = figtree(12 * scale, 600, glassWhite(t, .6));
    // Without the backdrop blur, the list scrolling beneath would show through.
    final opaque = d.pinned && context.fxLevel != FxLevel.full;
    Widget surface(Widget child) => DecoratedBox(
      decoration: opaque
          ? BoxDecoration(
              color: t.color(Tk.background).withValues(alpha: 1),
              borderRadius: BorderRadius.circular(radius),
            )
          : const BoxDecoration(),
      child: GelSurface(
        key: part == TilePart.full ? const Key('now-playing') : null,
        kind: GelKind.glass,
        radius: radius,
        glow: 1,
        blur: true,
        child: child,
      ),
    );
    if (part == TilePart.surface) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: surface(const SizedBox.expand()),
      );
    }
    final body = Padding(
      padding: EdgeInsets.all(lerpDouble(14, 8, c)! * scale),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          partOf(
            part.content,
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MorphTag(
                  slot: MorphSlot.art,
                  child: ArtThumb(
                    track: e.track,
                    size: art,
                    decodeSize: full,
                    radius: 14 * scale,
                  ),
                ),
                SizedBox(width: 14 * scale),
                Expanded(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: art),
                    child: _details(context, e, scale, c, bar: bar != null),
                  ),
                ),
                if (d.poll case final poll? when c > 0)
                  Padding(
                    padding: EdgeInsets.only(left: 8 * scale),
                    child: Align(
                      widthFactor: c,
                      child: Transform.scale(
                        scale: c,
                        child: Opacity(
                          opacity: c,
                          child: avatarOrPie(
                            context,
                            e,
                            28 * scale,
                            poll: PollData(
                              keep: poll.keep,
                              skip: poll.skip,
                              remaining: poll.remaining,
                              phase: poll.phase,
                              presence: poll.presence,
                              animate: false,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (d.poll?.controls case final controls?)
            folded(
              c,
              Padding(
                padding: EdgeInsets.only(top: 8 * scale),
                child: partOf(
                  part.content,
                  NeoGelPollControls(controls, scale: scale),
                ),
              ),
            ),
          if (bar != null) ...[
            SizedBox(height: lerpDouble(12, 8, c)! * scale),
            partOf(part.extras, bar(lerpDouble(5, 3, c)! * scale)),
            folded(
              c,
              Padding(
                padding: EdgeInsets.only(top: 4 * scale),
                child: partOf(
                  part.extras,
                  Row(
                    children: [
                      Text(
                        formatClock(elapsed),
                        key: const Key('elapsed'),
                        style: times,
                      ),
                      Expanded(
                        child: Center(
                          child: _rater(context, scale) ?? const SizedBox(),
                        ),
                      ),
                      Text(
                        '−${formatClock(math.max(duration - elapsed, 0))}',
                        key: const Key('remaining'),
                        style: times,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          if (bar == null)
            if (_rater(context, scale) case final rater?)
              folded(
                c,
                partOf(
                  part.extras,
                  Padding(
                    padding: EdgeInsets.only(top: 8 * scale),
                    child: Center(child: rater),
                  ),
                ),
              ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: part == TilePart.full ? surface(body) : body,
    );
  }

  Widget? _rater(BuildContext context, double scale) {
    final rating = d.rating;
    if (rating == null) return null;
    final t = context.tokens;
    return StarRater(
      value: rating,
      onRate: d.onRate,
      size: 18 * scale,
      colour: t.color(Tk.balloon),
      emptyColour: glassWhite(t, .4),
    );
  }

  Widget _details(
    BuildContext context,
    QueueEntry e,
    double scale,
    double c, {
    required bool bar,
  }) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        folded(
          c,
          Padding(
            padding: EdgeInsets.only(bottom: 3 * scale),
            child: Text(
              'NOW PLAYING',
              style: figtree(
                10.5 * scale,
                700,
                Color.lerp(t.color(Tk.accent), t.color(Tk.onSurface), .45)!,
              ).copyWith(letterSpacing: 1.5 * scale),
            ),
          ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: MorphTag(
                slot: MorphSlot.title,
                child: Text(
                  e.track.title,
                  maxLines: d.large ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: figtree(
                    lerpDouble(19, 16, c)! * scale,
                    750,
                    t.color(Tk.onSurface),
                    height: 1.15,
                  ),
                ),
              ),
            ),
            SourceBadge(e.track, size: spotifyMinSize * scale),
          ],
        ),
        SizedBox(height: 2 * scale),
        MorphTag(
          slot: MorphSlot.artist,
          chars: e.track.artist.length,
          child: Text(
            describeTrack(e.track),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: figtree(13 * scale, 500, glassWhite(t, .66)),
          ),
        ),
        if (d.transport?.status case final status? when !bar)
          folded(
            c,
            Padding(
              padding: EdgeInsets.only(top: 4 * scale),
              child: Row(
                children: [
                  Icon(
                    Icons.pause_circle_rounded,
                    size: 15 * scale,
                    color: t.color(NgTk.accentAlt),
                  ),
                  SizedBox(width: 5 * scale),
                  if (d.transport?.pausedBy case final by?) ...[
                    actorBadge(by, 16 * scale),
                    SizedBox(width: 5 * scale),
                  ],
                  Flexible(
                    child: Text(
                      status,
                      key: const Key('paused-by'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: figtree(
                        12.5 * scale,
                        700,
                        t.color(NgTk.accentAlt),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        folded(
          c,
          Padding(
            padding: EdgeInsets.only(top: 10 * scale),
            child: _requesterRow(context, e, scale, poll: d.poll),
          ),
        ),
        if (d.voteFailed)
          Padding(
            padding: EdgeInsets.only(top: 4 * scale),
            child: voteFailedBadge(context, scale),
          ),
      ],
    );
  }
}

Widget _requesterRow(
  BuildContext context,
  QueueEntry e,
  double scale, {
  PollData? poll,
}) {
  final t = context.tokens;
  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      avatarOrPie(context, e, 32 * scale, poll: poll),
      SizedBox(width: 8 * scale),
      Flexible(
        child: e.dedication.isNotEmpty
            ? Dedication(e, fontSize: 12 * scale, avatarSize: 32 * scale)
            : Padding(
                padding: EdgeInsets.only(top: 8 * scale),
                child: Text(
                  requester(e),
                  style: figtree(12 * scale, 600, glassWhite(t, .6)),
                ),
              ),
      ),
    ],
  );
}

class NeoGelQueueTile extends StatelessWidget {
  const NeoGelQueueTile(this.d, {super.key});

  final QueueTileData d;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final e = d.entry;
    final played = d.role == TileRole.history;
    final scale = d.large ? 1.4 : 1.0;
    final roomy = d.roomy && !played;
    final comment = roomy && e.dedication.isNotEmpty;
    final art = (played ? 26.0 : (roomy ? 48.0 : 38.0)) * scale;
    final glow = d.flash.clamp(0.0, 1.0);
    final muted = glassWhite(t, .55);
    final dim = played ? .5 : 1.0;
    final faded = (d.skipping ? .4 : 1) * dim;
    final surface = d.part.surface;
    final panel = GlassPanel(
      radius: t.number(Tk.radiusTile),
      fill: surface ? (.06 + .06 * glow) * dim : 0,
      rim: surface ? (.08 + .3 * glow) * dim : 0,
      padding: EdgeInsets.fromLTRB(6, played ? 4 : 6, 10, played ? 4 : 6),
      child: d.part == TilePart.surface
          ? const SizedBox.expand()
          : _withControls(
              d.poll?.controls,
              played: played,
              scale: scale,
              child: _withComment(
                comment ? e : null,
                indent: art + 10,
                tailUnder: 17 * scale,
                opacity: d.skipping ? .4 : 1,
                child: Row(
                  children: [
                    Expanded(
                      child: Opacity(
                        opacity: (d.skipping ? .4 : 1) * dim,
                        child: Row(
                          children: [
                            MorphTag(
                              slot: MorphSlot.art,
                              alpha: faded,
                              child: ArtThumb(
                                track: e.track,
                                size: art,
                                radius: 8 * scale,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  MorphTag(
                                    slot: MorphSlot.title,
                                    alpha: faded,
                                    child: Text(
                                      e.track.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style:
                                          figtree(
                                            (played ? 12 : (roomy ? 15 : 14)) *
                                                scale,
                                            650,
                                            t.color(Tk.onSurface),
                                          ).copyWith(
                                            decoration: d.skipping
                                                ? TextDecoration.lineThrough
                                                : null,
                                          ),
                                    ),
                                  ),
                                  _subtitle(
                                    context,
                                    roomy ? scale * 12 / 11.5 : scale,
                                    muted,
                                    faded,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    SourceBadge(e.track, size: spotifyMinSize * scale),
                    const SizedBox(width: 6),
                    if (d.skipping)
                      Icon(
                        Icons.skip_next,
                        key: const Key('tile-skipping'),
                        size: 22 * scale,
                        color: t.color(Tk.danger),
                      )
                    else
                      KeyedSubtree(
                        key: d.avatarAnchor,
                        child: Opacity(
                          opacity: dim,
                          child: avatarOrPie(
                            context,
                            e,
                            roomy
                                ? 34 * scale
                                : math.max(22, 26 * scale) * (played ? .85 : 1),
                            poll: played ? null : d.poll,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 3, 14, 3),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(t.number(Tk.radiusTile)),
          boxShadow: glow > 0 && surface
              ? [
                  BoxShadow(
                    color: t.color(Tk.accent).withValues(alpha: .5 * glow),
                    blurRadius: 18 * glow,
                  ),
                ]
              : null,
        ),
        child: panel,
      ),
    );
  }

  Widget _subtitle(
    BuildContext context,
    double scale,
    Color muted,
    double alpha,
  ) {
    final t = context.tokens;
    final e = d.entry;
    final played = d.role == TileRole.history;
    final voteFailed = d.voteFailed && !played;
    final dedicated = e.dedication.isNotEmpty && !played && !d.roomy;
    final sub = [
      if (e.track.artist.isNotEmpty) e.track.artist,
      if (d.detail case final detail?)
        detail
      else if (played)
        'played'
      else if (d.position != null)
        '#${d.position}',
    ].join(' · ');
    final subStyle = figtree((played ? 10 : 11.5) * scale, 500, muted);
    final sepStyle = figtree(11.5 * scale, 500, muted);
    return LayoutBuilder(
      builder: (context, box) {
        final labelled =
            e.locked &&
            _lockLabelFits(
              context,
              box.maxWidth,
              sub: (sub, subStyle),
              tail: sepStyle,
              scale: scale,
              voteFailed: voteFailed,
              dedicated: dedicated,
            );
        return Row(
          children: [
            Flexible(
              child: MorphTag(
                slot: MorphSlot.artist,
                alpha: alpha,
                chars: e.track.artist.length,
                child: Text(
                  sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: subStyle,
                ),
              ),
            ),
            if (voteFailed) ...[
              Text(' · ', style: sepStyle),
              voteFailedBadge(context, scale),
            ],
            if (dedicated) ...[
              Text(' · ', style: sepStyle),
              Flexible(child: _dedicationMark(context, e, scale, muted)),
            ],
            if (e.locked) ...[
              Text(' · ', style: sepStyle),
              Icon(
                Icons.lock,
                key: const Key('tile-locked'),
                size: 11 * scale,
                color: t.color(Tk.balloon),
                semanticLabel: labelled ? null : 'locked',
              ),
              if (labelled) Text(' locked', style: sepStyle),
            ],
          ],
        );
      },
    );
  }
}

bool _lockLabelFits(
  BuildContext context,
  double maxWidth, {
  required (String, TextStyle) sub,
  required TextStyle tail,
  required double scale,
  required bool voteFailed,
  required bool dedicated,
}) {
  final separators = 1 + (voteFailed ? 1 : 0) + (dedicated ? 1 : 0);
  final fixed =
      separators * textWidth(context, ' · ', tail) +
      (voteFailed ? 2 : 1) * 11 * scale +
      (voteFailed
          ? textWidth(
              context,
              ' kept',
              tail.copyWith(fontWeight: FontWeight.w600),
            )
          : 0) +
      textWidth(context, ' locked', tail);
  final share = (maxWidth - fixed) / (dedicated ? 2 : 1);
  return textWidth(context, sub.$1, sub.$2) <= share;
}

Widget _dedicationMark(
  BuildContext context,
  QueueEntry e,
  double scale,
  Color muted,
) {
  final t = context.tokens;
  final to = recipientName(e);
  return Tooltip(
    key: const Key('tile-dedication'),
    message: to == null ? '“${e.dedication}”' : '“${e.dedication}” for $to',
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.chat_bubble, size: 11 * scale, color: t.color(Tk.balloon)),
        if (to != null)
          Flexible(
            child: Text.rich(
              TextSpan(
                children: [
                  const TextSpan(text: ' for '),
                  if (recipientBadge(e, 14 * scale) case final badge?)
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: badge,
                    ),
                  TextSpan(text: ' $to'),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: figtree(11.5 * scale, 500, muted),
            ),
          ),
      ],
    ),
  );
}

Widget _withComment(
  QueueEntry? e, {
  required double indent,
  required double tailUnder,
  required double opacity,
  required Widget child,
}) {
  if (e == null) return child;
  return Column(
    key: const Key('tile-comment'),
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      child,
      Padding(
        padding: EdgeInsets.only(left: indent, top: 2, bottom: 2),
        child: Opacity(
          opacity: opacity,
          child: Dedication(
            e,
            fontSize: 12.5,
            avatarSize: 28,
            tailUnder: tailUnder,
          ),
        ),
      ),
    ],
  );
}

Widget _withControls(
  PollControls? c, {
  required bool played,
  required double scale,
  required Widget child,
}) {
  if (c == null || played) return child;
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      child,
      Padding(
        padding: const EdgeInsets.only(left: 4, top: 4),
        child: NeoGelPollControls(c, scale: scale),
      ),
    ],
  );
}
