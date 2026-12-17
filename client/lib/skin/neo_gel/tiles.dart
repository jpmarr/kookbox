import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../motion/choreographed_queue.dart';
import '../../protocol/protocol.dart';
import '../../theme/core_tokens.dart';
import '../../ui/track_info.dart';
import '../common.dart';
import '../skin.dart';
import '../skin_scope.dart';
import 'materials.dart';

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
      child: d.icon == null
          ? Text(d.initial, style: figtree(d.size * .4, 750, fg))
          : Icon(d.icon, size: d.size * .5, color: fg),
    );
  }
}

/// The requester's avatar for a queue entry, or a disc for shuffle fill.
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
  final name = e.hasRequestedByName() && e.requestedByName.trim().isNotEmpty
      ? e.requestedByName.trim()
      : id.substring(id.indexOf(':') + 1);
  final colour =
      avatarColourNames[id.hashCode.abs() % avatarColourNames.length];
  return Tooltip(
    message: requester(e),
    child: context.skin.avatarFrame(
      context,
      AvatarData(
        icon: null,
        colour: t.color(Tk.avatar(colour)),
        initial: name.isEmpty ? '?' : name.characters.first.toUpperCase(),
        size: size,
      ),
    ),
  );
}

class Bubble extends StatelessWidget {
  const Bubble({super.key, required this.text, this.fontSize = 12});

  final String text;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final fill = t.color(Tk.balloon);
    final top = Color.lerp(fill, t.color(Tk.onSurface), .45)!;
    return CustomPaint(
      painter: _TailPainter(Color.lerp(top, fill, .45)!),
      child: Container(
        margin: const EdgeInsets.only(left: 5),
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
          child: Text(d.author, style: figtree(12, 600, dim(t, .6))),
        ),
      ],
    );
  }
}

String _subLine(QueueEntry e) => [
  if (e.track.artist.isNotEmpty) e.track.artist,
  if (e.locked) 'locked',
].join(' · ');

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
          child: Row(
            children: [
              Icon(Icons.music_off, color: dim(t, .5)),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  'Nothing playing',
                  style: figtree(16 * scale, 600, dim(t, .7)),
                ),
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

  Widget _playing(
    BuildContext context,
    QueueEntry e,
    double scale,
    double radius,
    double art,
  ) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: GelSurface(
        key: const Key('now-playing'),
        kind: GelKind.glass,
        radius: radius,
        glow: 1,
        blur: true,
        child: Padding(
          padding: EdgeInsets.all(14 * scale),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ArtThumb(track: e.track, size: art, radius: 14 * scale),
              SizedBox(width: 14 * scale),
              Expanded(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: art),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'NOW PLAYING',
                        style: figtree(
                          10.5 * scale,
                          700,
                          Color.lerp(
                            t.color(Tk.accent),
                            t.color(Tk.onSurface),
                            .45,
                          )!,
                        ).copyWith(letterSpacing: 1.5 * scale),
                      ),
                      SizedBox(height: 3 * scale),
                      Text(
                        e.track.title,
                        maxLines: d.large ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: figtree(
                          19 * scale,
                          750,
                          t.color(Tk.onSurface),
                          height: 1.15,
                        ),
                      ),
                      SizedBox(height: 2 * scale),
                      Text(
                        describeTrack(e.track),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: figtree(13 * scale, 500, dim(t, .66)),
                      ),
                      SizedBox(height: 10 * scale),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          requesterAvatar(context, e, 32 * scale),
                          SizedBox(width: 8 * scale),
                          Flexible(
                            child: e.dedication.isNotEmpty
                                ? Bubble(
                                    text: e.dedication,
                                    fontSize: 12 * scale,
                                  )
                                : Padding(
                                    padding: EdgeInsets.only(top: 8 * scale),
                                    child: Text(
                                      requester(e),
                                      style: figtree(
                                        12 * scale,
                                        600,
                                        dim(t, .6),
                                      ),
                                    ),
                                  ),
                          ),
                        ],
                      ),
                      ?SourceLink.of(e.track),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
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
    final art = (played ? 26.0 : 38.0) * scale;
    final glow = d.flash.clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 3, 14, 3),
      child: Opacity(
        opacity: played ? .5 : 1,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(t.number(Tk.radiusTile)),
            boxShadow: glow > 0
                ? [
                    BoxShadow(
                      color: t.color(Tk.accent).withValues(alpha: .5 * glow),
                      blurRadius: 18 * glow,
                    ),
                  ]
                : null,
          ),
          child: GlassPanel(
            radius: t.number(Tk.radiusTile),
            fill: .06 + .06 * glow,
            rim: .08 + .3 * glow,
            padding: EdgeInsets.fromLTRB(6, played ? 4 : 6, 10, played ? 4 : 6),
            child: Row(
              children: [
                ArtThumb(track: e.track, size: art, radius: 8 * scale),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: figtree(
                          (played ? 12 : 14) * scale,
                          650,
                          t.color(Tk.onSurface),
                        ),
                      ),
                      Row(
                        children: [
                          if (e.locked)
                            Padding(
                              padding: const EdgeInsets.only(right: 3),
                              child: Icon(
                                Icons.lock,
                                size: 11 * scale,
                                color: t.color(Tk.balloon),
                              ),
                            ),
                          Flexible(
                            child: Text(
                              [
                                if (played)
                                  'played'
                                else if (d.position != null)
                                  '#${d.position}',
                                _subLine(e),
                              ].where((s) => s.isNotEmpty).join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: figtree(
                                (played ? 10 : 11.5) * scale,
                                500,
                                dim(t, .55),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                ?SourceLink.of(e.track),
                const SizedBox(width: 6),
                requesterAvatar(
                  context,
                  e,
                  math.max(22, 26 * scale) * (played ? .85 : 1),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
