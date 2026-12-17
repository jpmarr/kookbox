import 'package:material_ui/material_ui.dart';

import '../../net/room_connection.dart';
import '../../protocol/protocol.dart';
import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';

export '../../ui/track_info.dart';

class LinkBanner extends StatelessWidget {
  const LinkBanner({super.key, required this.status, required this.onReload});

  final LinkStatus status;
  final VoidCallback onReload;

  @override
  Widget build(BuildContext context) {
    final text = switch (status) {
      LinkStatus.live => null,
      LinkStatus.connecting => 'Connecting…',
      LinkStatus.reconnecting => 'Reconnecting…',
      LinkStatus.unauthorized => 'Signed out',
      LinkStatus.notMember => "You aren't a member of this room",
      LinkStatus.roomNotFound => 'No such room',
      LinkStatus.reloadRequired => 'A new version is available',
    };
    if (text == null) return const SizedBox.shrink();
    final reload = status == LinkStatus.reloadRequired;
    return context.skin.statusOverlay(
      context,
      StatusData(
        text,
        actionLabel: reload ? 'Reload' : null,
        onAction: reload ? onReload : null,
      ),
    );
  }
}

class NowPlaying extends StatelessWidget {
  const NowPlaying({super.key, required this.entry, this.large = false});

  final QueueEntry? entry;
  final bool large;

  @override
  Widget build(BuildContext context) => context.skin.playingTile(
    context,
    PlayingData(entry: entry, large: large),
  );
}

class QueueList extends StatelessWidget {
  const QueueList({super.key, required this.queue, this.large = false});

  final List<QueueEntry> queue;
  final bool large;

  @override
  Widget build(BuildContext context) {
    if (queue.isEmpty) {
      return const ListTile(title: Text('The queue is empty'));
    }
    final skin = context.skin;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, e) in queue.indexed)
          KeyedSubtree(
            key: ValueKey('entry-${e.id}'),
            child: skin.queueTile(
              context,
              QueueTileData(entry: e, position: i + 1, large: large),
            ),
          ),
      ],
    );
  }
}
