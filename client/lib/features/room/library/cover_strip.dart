import 'dart:math' as math;
import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../../../protocol/protocol.dart';
import '../../../skin/skin_scope.dart';
import '../../../theme/art_palette.dart';
import '../../../theme/core_tokens.dart';
import '../../../ui/source_badge.dart';
import 'search_results.dart';

bool _isArtist(LibraryNode n) => n.ref.kind == BrowseKind.BROWSE_KIND_ARTIST;

/// An artist's (round) or album's artwork.
class NodeCover extends StatelessWidget {
  const NodeCover(this.node, {super.key, required this.size});

  final LibraryNode node;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final fallback = ColoredBox(
      color: t.color(Tk.surfaceAlt),
      child: Icon(
        _isArtist(node) ? Icons.person : Icons.album,
        size: size * .5,
        color: t.color(Tk.muted),
      ),
    );
    return ClipRRect(
      borderRadius: coverRadius(context, node, size),
      child: SizedBox.square(
        dimension: size,
        child: node.artUrl.isEmpty
            ? fallback
            : Image(
                image: ResizeImage.resizeIfNeeded(
                  (size * 3).round(),
                  null,
                  artImage(node.artUrl),
                ),
                fit: BoxFit.cover,
                gaplessPlayback: true,
                frameBuilder: (_, child, frame, sync) =>
                    frame == null && !sync ? fallback : child,
                errorBuilder: (_, _, _) => fallback,
              ),
      ),
    );
  }

  static BorderRadius coverRadius(
    BuildContext context,
    LibraryNode node,
    double size,
  ) => BorderRadius.circular(
    _isArtist(node)
        ? size / 2
        : math.min(8, context.tokens.number(Tk.radiusTile)),
  );
}

class NodeSourceBadge extends StatelessWidget {
  const NodeSourceBadge(this.node, {super.key, required this.source});

  final LibraryNode node;
  final String source;

  @override
  Widget build(BuildContext context) => SourceBadge(
    Track(
      ref: TrackRef(source: source),
      link: node.link,
    ),
  );
}

/// The artists and albums a source matched; a tap opens one below the strip, or closes it.
class CoverStrip extends StatelessWidget {
  const CoverStrip({super.key, required this.group, required this.onTap});

  final ResultGroup group;
  final ValueChanged<LibraryNode>? onTap;

  static const _art = 104.0, _padding = 6.0;

  static double extent(BuildContext context) =>
      _art +
      2 * _padding +
      8 +
      MediaQuery.textScalerOf(context).scale(18) +
      _captionExtent(context);

  static double _captionExtent(BuildContext context) =>
      MediaQuery.textScalerOf(context)
          .scale(16)
          .clamp(spotifyMinSize, double.infinity);

  @override
  Widget build(BuildContext context) => ScrollConfiguration(
    behavior: ScrollConfiguration.of(context)
        .copyWith(dragDevices: PointerDeviceKind.values.toSet()),
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: _padding),
      itemCount: group.nodes.length,
      separatorBuilder: (_, _) => const SizedBox(width: 12),
      itemBuilder: (context, i) => _tile(context, group.nodes[i]),
    ),
  );

  Widget _tile(BuildContext context, LibraryNode node) {
    final theme = Theme.of(context);
    final artist = _isArtist(node);
    final open = group.isOpen(node);
    final caption = artist || node.subtitle.isEmpty
        ? (artist ? 'Artist' : 'Album')
        : node.subtitle;
    return SizedBox(
      width: _art,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            button: true,
            expanded: open,
            label: '${node.title}, ${artist ? 'artist' : 'album'}',
            excludeSemantics: true,
            onTap: onTap == null ? null : () => onTap!(node),
            child: InkWell(
              key: ValueKey('cover-${group.id}-${node.ref.id}'),
              onTap: onTap == null ? null : () => onTap!(node),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    foregroundDecoration: BoxDecoration(
                      borderRadius: NodeCover.coverRadius(context, node, _art),
                      border: open
                          ? Border.all(
                              color: theme.colorScheme.primary,
                              width: 3,
                            )
                          : null,
                    ),
                    child: NodeCover(node, size: _art),
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: MediaQuery.textScalerOf(context).scale(18),
                    child: Text(
                      node.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium,
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(
            height: _captionExtent(context),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                NodeSourceBadge(node, source: group.source),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
