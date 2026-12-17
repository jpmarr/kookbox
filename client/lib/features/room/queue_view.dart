import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../net/room_connection.dart';
import '../../protocol/protocol.dart';
import '../../state/providers.dart';

String describeTrack(Track t) =>
    [t.artist, t.album].where((s) => s.isNotEmpty).join(' · ');

String requester(QueueEntry e) {
  final id = e.requestedByUserId;
  if (id.isEmpty) return 'shuffle';
  if (e.hasRequestedByName()) return 'requested by ${e.requestedByName}';
  final i = id.indexOf(':');
  return 'requested by ${i < 0 ? 'someone' : id.substring(i + 1)}';
}

/// Attribution that Spotify's terms require beside its tracks.
class SourceLink extends ConsumerWidget {
  const SourceLink._(this.link);

  static SourceLink? of(Track t) =>
      t.link.isEmpty ? null : SourceLink._(t.link);

  final String link;

  @override
  Widget build(BuildContext context, WidgetRef ref) => TextButton.icon(
    key: const Key('source-link'),
    icon: const Icon(Icons.open_in_new, size: 16),
    label: const Text('Spotify'),
    onPressed: () => ref.read(browserProvider).openExternal(link),
  );
}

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
    return MaterialBanner(
      content: Text(text),
      actions: [
        if (status == LinkStatus.reloadRequired)
          TextButton(onPressed: onReload, child: const Text('Reload'))
        else
          const SizedBox.shrink(),
      ],
    );
  }
}

class NowPlaying extends StatelessWidget {
  const NowPlaying({super.key, required this.entry, this.large = false});

  final QueueEntry? entry;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final e = entry;
    if (e == null) {
      return ListTile(
        title: Text('Nothing playing', style: large ? text.displaySmall : null),
      );
    }
    return ListTile(
      key: const Key('now-playing'),
      leading: const Icon(Icons.play_arrow),
      title: Text(
        e.track.title,
        style: large ? text.displayMedium : text.titleLarge,
      ),
      subtitle: Text(
        [
          describeTrack(e.track),
          requester(e),
          if (e.dedication.isNotEmpty) '“${e.dedication}”',
        ].where((s) => s.isNotEmpty).join('\n'),
        style: large ? text.headlineSmall : null,
      ),
      trailing: SourceLink.of(e.track),
    );
  }
}

class QueueList extends StatelessWidget {
  const QueueList({super.key, required this.queue, this.large = false});

  final List<QueueEntry> queue;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    if (queue.isEmpty) {
      return const ListTile(title: Text('The queue is empty'));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, e) in queue.indexed)
          ListTile(
            key: ValueKey('entry-${e.id}'),
            dense: !large,
            leading: Text('${i + 1}'),
            title: Text(
              e.track.title,
              style: large ? text.headlineSmall : null,
            ),
            subtitle: Text(
              [
                describeTrack(e.track),
                requester(e),
              ].where((s) => s.isNotEmpty).join(' — '),
            ),
            trailing: SourceLink.of(e.track),
          ),
      ],
    );
  }
}
