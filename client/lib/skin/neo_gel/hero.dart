import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../motion/content_morph.dart';
import '../../protocol/protocol.dart';
import '../../theme/core_tokens.dart';
import '../../ui/source_badge.dart';
import '../../ui/track_info.dart';
import '../common.dart';
import '../skin.dart';
import '../skin_scope.dart';
import 'controls.dart';
import 'materials.dart';
import 'tiles.dart';

class NeoGelHero extends StatelessWidget {
  const NeoGelHero(this.d, {super.key});

  final HeroData d;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final e = d.entry;
    if (e == null) {
      return GlassPanel(
        key: const Key('display-hero'),
        radius: 21,
        padding: const EdgeInsets.all(24),
        child: Row(
          children: [
            Icon(Icons.music_off, size: 30, color: glassWhite(t, .5)),
            const SizedBox(width: 16),
            Flexible(
              child: Text(
                'Nothing playing',
                style: figtree(26, 700, glassWhite(t, .7)),
              ),
            ),
          ],
        ),
      );
    }
    final part = d.part;
    Widget surface(Widget child) => GelSurface(
      key: part == TilePart.full ? const Key('display-hero') : null,
      kind: GelKind.glass,
      radius: 21,
      glow: 1,
      blur: true,
      child: child,
    );
    if (part == TilePart.surface) return surface(const SizedBox.expand());
    final progress = _progress(context);
    final body = LayoutBuilder(
      builder: (context, box) => Padding(
        padding: const EdgeInsets.all(16),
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
                      size: math.min(158, box.maxWidth * .24),
                      radius: 14,
                    ),
                  ),
                  const SizedBox(width: 19),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: _details(context, e)),
                            const SizedBox(width: 12),
                            avatarOrPie(context, e, 58, poll: d.poll),
                          ],
                        ),
                        if (e.dedication.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Dedication(
                              e,
                              key: const Key('hero-dedication'),
                              fontSize: 15.8,
                              avatarSize: 40,
                              maxLines: 3,
                              tailUnder: 29,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (progress != null) partOf(part.extras, progress),
          ],
        ),
      ),
    );
    return part == TilePart.full ? surface(body) : body;
  }

  Widget _details(BuildContext context, QueueEntry e) {
    final t = context.tokens;
    final who = requester(e);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'NOW PLAYING',
          style: figtree(
            11.5,
            800,
            Color.lerp(t.color(Tk.accent), t.color(Tk.onSurface), .45)!,
          ).copyWith(letterSpacing: 1.8),
        ),
        const SizedBox(height: 5),
        MorphTag(
          slot: MorphSlot.title,
          child: Text(
            e.track.title,
            key: const Key('hero-title'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: figtree(38, 800, t.color(Tk.onSurface), height: 1.05),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Flexible(
              child: MorphTag(
                slot: MorphSlot.artist,
                chars: e.track.artist.length,
                child: Text(
                  describeTrack(e.track),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: figtree(18, 500, glassWhite(t, .68)),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SourceBadge(e.track, size: 26),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Flexible(
              child: Text(
                who[0].toUpperCase() + who.substring(1),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: figtree(13.7, 600, glassWhite(t, .55)),
              ),
            ),
            if (d.voteFailed) ...[
              const SizedBox(width: 10),
              voteFailedBadge(context, 1.2),
            ],
          ],
        ),
      ],
    );
  }

  Widget? _progress(BuildContext context) {
    final listenable = d.progress;
    final elapsed = d.elapsedMs;
    if (elapsed == null || d.durationMs <= 0 || listenable == null) {
      return null;
    }
    final times = figtree(13.7, 700, glassWhite(context.tokens, .62));
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ValueListenableBuilder<double>(
            valueListenable: listenable,
            builder: (context, v, _) => NeoGelProgress(value: v, height: 6),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              Text(
                formatClock(elapsed),
                key: const Key('elapsed'),
                style: times,
              ),
              const Spacer(),
              Text(
                '−${formatClock((math.max(d.durationMs - elapsed, 0) + 999) ~/ 1000 * 1000)}',
                key: const Key('remaining'),
                style: times,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
