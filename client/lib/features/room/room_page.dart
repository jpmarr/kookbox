import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../net/room_connection.dart';
import '../../state/api.dart';
import '../../state/providers.dart';
import '../signin/join_waiting.dart';
import '../signin/signed_out.dart';
import 'devices_sheet.dart';
import 'handoff_sheet.dart';
import 'join_requests.dart';
import 'join_settings.dart';
import 'queue_view.dart';
import 'search_panel.dart';
import 'spotify_settings.dart';
import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';

class RoomPage extends ConsumerWidget {
  const RoomPage({super.key, required this.roomId, this.spotifyResult});

  final String roomId;
  final String? spotifyResult;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    if (session.isPending(roomId) || session.wasDenied(roomId)) {
      return JoinWaitingView(room: roomId);
    }
    final result = spotifyResult;
    if (result != null) {
      return SpotifyLinkResult(
        roomId: roomId,
        result: result,
        child: _RoomView(roomId: roomId),
      );
    }
    return _RoomView(roomId: roomId);
  }
}

enum _MenuItem { handoff, devices, joinSettings, spotify }

class _RoomView extends ConsumerWidget {
  const _RoomView({required this.roomId});

  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(roomProvider(roomId));
    final room = ref.read(roomProvider(roomId).notifier);
    final session = ref.watch(sessionProvider);
    final name = session.name;
    redirectWhenSignedOut(ref, context, roomId, '/room/$roomId');
    final spotify = ref.watch(roomSpotifyProvider(roomId)).value;
    ref.listen(roomProvider(roomId).select((v) => v.status), (prev, next) {
      if (next == LinkStatus.live && prev != LinkStatus.live) {
        ref.invalidate(roomSpotifyProvider(roomId));
      }
    });
    final manage = session.may(roomId, 'manage_room') || session.serverOwner;
    return Scaffold(
      appBar: AppBar(
        title: Text('kookbox · $roomId'),
        actions: [
          if (session.may(roomId, 'invite')) JoinRequestsButton(roomId: roomId),
          TextButton(
            onPressed: () => context.go('/display'),
            child: const Text('Display'),
          ),
          if (session.canHandoff || manage)
            PopupMenuButton<_MenuItem>(
              key: const Key('room-menu'),
              onSelected: (item) => switch (item) {
                _MenuItem.handoff => showHandoff(context),
                _MenuItem.devices => showDevices(context),
                _MenuItem.joinSettings => showJoinSettings(context, roomId),
                _MenuItem.spotify => showSpotifySettings(
                  context,
                  roomId,
                ).then((_) => ref.invalidate(roomSpotifyProvider(roomId))),
              },
              itemBuilder: (_) => [
                if (session.canHandoff)
                  const PopupMenuItem(
                    value: _MenuItem.handoff,
                    child: ListTile(
                      leading: Icon(Icons.devices),
                      title: Text('Add another device'),
                    ),
                  ),
                if (session.canHandoff)
                  const PopupMenuItem(
                    value: _MenuItem.devices,
                    child: ListTile(
                      leading: Icon(Icons.key),
                      title: Text('My devices & passkeys'),
                    ),
                  ),
                if (session.may(roomId, 'manage_room'))
                  const PopupMenuItem(
                    value: _MenuItem.joinSettings,
                    child: ListTile(
                      leading: Icon(Icons.qr_code),
                      title: Text('Join QR settings'),
                    ),
                  ),
                if (spotify != null && (manage || spotify.canManage))
                  const PopupMenuItem(
                    value: _MenuItem.spotify,
                    child: ListTile(
                      leading: Icon(Icons.music_note),
                      title: Text('Spotify'),
                    ),
                  ),
              ],
            ),
          IconButton(
            tooltip: 'Sign out ${name ?? ''}',
            icon: const Icon(Icons.logout),
            onPressed: () async {
              try {
                await ref.read(sessionProvider.notifier).signOut();
                if (context.mounted) context.go('/signin');
              } catch (e) {
                if (!context.mounted) return;
                showToast(
                  context,
                  ToastData(
                    'Sign-out failed: $e. Try again.',
                    kind: ToastKind.error,
                  ),
                );
              }
            },
          ),
        ],
      ),
      body: ListView(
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
            sources: (view.room.epoch, spotify?.available),
          ),
          const Divider(),
          const ListTile(title: Text('Up next')),
          QueueList(queue: view.room.queue),
        ],
      ),
    );
  }
}
