import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../net/room_connection.dart';
import '../../state/providers.dart';
import '../signin/signed_out.dart';
import 'queue_view.dart';
import 'search_panel.dart';

class RoomPage extends ConsumerWidget {
  const RoomPage({super.key, required this.roomId});

  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(roomProvider(roomId));
    final room = ref.read(roomProvider(roomId).notifier);
    final name = ref.watch(devNameProvider);
    redirectWhenSignedOut(ref, context, roomId, '/room/$roomId');
    return Scaffold(
      appBar: AppBar(
        title: Text('kookbox · $roomId'),
        actions: [
          TextButton(
            onPressed: () =>
                context.go('/display?room=${Uri.encodeComponent(roomId)}'),
            child: const Text('Display'),
          ),
          IconButton(
            tooltip: 'Sign out ${name ?? ''}',
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await ref.read(devNameProvider.notifier).signOut();
              if (context.mounted) context.go('/signin');
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LinkBanner(
              status: view.status,
              onReload: () => ref.read(browserProvider).reload(),
            ),
            NowPlaying(entry: view.room.nowPlaying),
            const Divider(),
            SearchPanel(
              send: room.send,
              enabled: view.status == LinkStatus.live,
            ),
            const Divider(),
            const ListTile(title: Text('Up next')),
            QueueList(queue: view.room.queue),
          ],
        ),
      ),
    );
  }
}
