import 'package:material_ui/material_ui.dart';

import '../../protocol/protocol.dart';
import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';

export '../../ui/track_info.dart';

class NowPlaying extends StatelessWidget {
  const NowPlaying({
    super.key,
    required this.entry,
    this.large = false,
    this.transport,
  });

  final QueueEntry? entry;
  final bool large;
  final TransportData? transport;

  @override
  Widget build(BuildContext context) => context.skin.playingTile(
    context,
    PlayingData(entry: entry, large: large, transport: transport),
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
