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
import '../../domain/choreography.dart';
import '../../motion/queue_choreographer.dart';
import 'join_settings.dart';
import 'play_queue.dart';
import 'notice_feed.dart';
import 'search_panel.dart';
import 'status_strip.dart';
import 'room_shell.dart';
import 'spotify_settings.dart';
import 'theme_settings.dart';
import 'users_view.dart';
import '../../ui/room_theme_sync.dart';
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

enum _MenuItem { handoff, devices, joinSettings, theme, spotify }

class _RoomView extends ConsumerStatefulWidget {
  const _RoomView({required this.roomId});

  final String roomId;

  @override
  ConsumerState<_RoomView> createState() => _RoomViewState();
}

class _RoomViewState extends ConsumerState<_RoomView> {
  var _tab = 0;
  final _finder = LibraryFinder();
  late QueueChoreographer _queue = _newQueue();

  QueueChoreographer _newQueue() => QueueChoreographer(
    QueueView.of(ref.read(roomProvider(widget.roomId)).room),
  );

  @override
  void didUpdateWidget(_RoomView old) {
    super.didUpdateWidget(old);
    if (old.roomId != widget.roomId) {
      _queue.dispose();
      _queue = _newQueue();
    }
  }

  @override
  void dispose() {
    _finder.dispose();
    _queue.dispose();
    super.dispose();
  }

  void _find(String query) {
    setState(() => _tab = 1);
    _finder.find(query);
  }

  static const _tabs = [
    (Icons.queue_music, 'Playlist'),
    (Icons.library_music, 'Music'),
    (Icons.people_outline, 'Users'),
  ];

  @override
  Widget build(BuildContext context) {
    final roomId = widget.roomId;
    final view = ref.watch(roomProvider(roomId));
    final room = ref.read(roomProvider(roomId).notifier);
    final session = ref.watch(sessionProvider);
    final name = session.name;
    redirectWhenSignedOut(ref, context, roomId, '/room/$roomId');
    final spotify = ref.watch(roomSpotifyProvider(roomId)).value;
    ref.listen(roomProvider(roomId), (prev, next) {
      if (prev != null && !identical(prev.room, next.room)) {
        _queue.push(QueueView.of(next.room), live: liveStep(prev, next));
      }
    });
    ref.listen(roomProvider(roomId).select((v) => v.status), (prev, next) {
      if (next == LinkStatus.live && prev != LinkStatus.live) {
        ref.invalidate(roomSpotifyProvider(roomId));
      }
    });
    final manage = session.may(roomId, 'manage_room') || session.serverOwner;
    final nowPlaying = view.room.nowPlaying;
    return RoomThemeSync(
      roomId: roomId,
      child: AmbientArtSync(
        url: nowPlaying?.track.artUrl,
        child: Scaffold(
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                RoomHeader(
                  roomId: roomId,
                  name: name,
                  avatar: session.avatar,
                  actions: [
                    if (session.may(roomId, 'invite'))
                      JoinRequestsButton(roomId: roomId),
                    IconButton(
                      tooltip: 'Display',
                      icon: const Icon(Icons.tv),
                      onPressed: () => context.go('/display'),
                    ),
                    if (session.canHandoff || manage)
                      PopupMenuButton<_MenuItem>(
                        key: const Key('room-menu'),
                        onSelected: (item) => switch (item) {
                          _MenuItem.handoff => showHandoff(context),
                          _MenuItem.devices => showDevices(context),
                          _MenuItem.joinSettings => showJoinSettings(
                            context,
                            roomId,
                          ),
                          _MenuItem.theme => showThemeSettings(context, roomId),
                          _MenuItem.spotify =>
                            showSpotifySettings(context, roomId).then(
                              (_) =>
                                  ref.invalidate(roomSpotifyProvider(roomId)),
                            ),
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
                          if (manage)
                            const PopupMenuItem(
                              value: _MenuItem.theme,
                              child: ListTile(
                                leading: Icon(Icons.palette),
                                title: Text('Room theme'),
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
                RoomStatusStrip(
                  view: view,
                  self: session.userId,
                  onRetry: room.retryNow,
                  onReload: () => ref.read(browserProvider).reload(),
                ),
                RoomNoticeFeed(
                  key: ValueKey('notices-$roomId'),
                  roomId: roomId,
                  send: room.send,
                  bottomInset: 96,
                ),
                Expanded(
                  child: IndexedStack(
                    index: _tab,
                    children: [
                      PlayQueue(
                        view: view,
                        choreographer: _queue,
                        send: room.send,
                        onFind: _find,
                        self: session.userId,
                        canSkip: session.may(roomId, 'skip'),
                        canVote: session.may(roomId, 'vote'),
                        padding: const EdgeInsets.only(bottom: 110),
                      ),
                      ListView(
                        padding: const EdgeInsets.only(bottom: 110),
                        children: [
                          SearchPanel(
                            send: room.send,
                            enabled: view.status == LinkStatus.live,
                            sources: (view.room.epoch, spotify?.available),
                            finder: _finder,
                          ),
                        ],
                      ),
                      UsersView(roomId: roomId, send: room.send),
                    ],
                  ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: RoomNavBar(
            tabs: _tabs,
            selected: _tab,
            onSelect: (i) => setState(() => _tab = i),
            onRequest: () => setState(() => _tab = 1),
          ),
          extendBody: true,
        ),
      ),
    );
  }
}
