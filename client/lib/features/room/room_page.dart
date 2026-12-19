import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../net/room_connection.dart';
import '../../protocol/protocol.dart' show Event_Body;
import '../../state/api.dart';
import '../../state/providers.dart';
import '../admin/admin_page.dart';
import '../display/self_pair_dialog.dart';
import '../signin/join_waiting.dart';
import '../signin/signed_out.dart';
import 'devices_sheet.dart';
import 'handoff_sheet.dart';
import 'join_requests.dart';
import '../../domain/choreography.dart';
import '../../domain/library_location.dart';
import '../../domain/roster.dart';
import 'library/library_actions.dart';
import '../../motion/queue_choreographer.dart';
import 'join_settings.dart';
import 'play_queue.dart';
import 'notice_feed.dart';
import 'library/library_panel.dart';
import 'charts/charts_panel.dart';
import 'status_strip.dart';
import 'room_shell.dart';
import 'spotify_settings.dart';
import 'users_view.dart';
import '../../ui/room_theme_sync.dart';
import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';

class RoomPage extends ConsumerWidget {
  const RoomPage({
    super.key,
    required this.roomId,
    this.spotifyResult,
    this.query = const {},
  });

  final String roomId;
  final String? spotifyResult;

  /// The room URL's query, which holds the tab and the Music tab's place.
  final Map<String, String> query;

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
        child: _RoomView(roomId: roomId, query: query),
      );
    }
    return _RoomView(roomId: roomId, query: query);
  }
}

enum _MenuItem { handoff, devices, joinSettings, theme, spotify }

class _RoomView extends ConsumerStatefulWidget {
  const _RoomView({required this.roomId, required this.query});

  final String roomId;
  final Map<String, String> query;

  @override
  ConsumerState<_RoomView> createState() => _RoomViewState();
}

class _RoomViewState extends ConsumerState<_RoomView> {
  var _ratingsGen = 0;
  var _tagsGen = 0;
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

  LibraryLocation get _location => LibraryLocation.fromQuery(widget.query);

  void _navigate(LibraryLocation to, {bool replace = false}) {
    final spotify = widget.query['spotify'];
    final uri = Uri(
      path: '/room/${Uri.encodeComponent(widget.roomId)}',
      queryParameters: {...to.toQuery(), 'spotify': ?spotify},
    );
    final query = uri.queryParameters.isEmpty ? uri.path : uri.toString();
    if (replace) {
      Router.neglect(context, () => context.go(query));
    } else {
      context.go(query);
    }
  }

  void _chart(ChartPlace place) =>
      _navigate(_location.copyWith(charts: true, chart: place));

  void _find(String query) {
    _navigate(LibraryLocation(music: true, query: query));
    _finder.find(query);
  }

  static const _tabs = [
    (Icons.queue_music, 'Playlist'),
    (Icons.library_music, 'Music'),
    (Icons.people_outline, 'Users'),
    (Icons.leaderboard_outlined, 'Charts'),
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
      if (next.event?.whichBody() == Event_Body.tagsChanged) {
        setState(() => _tagsGen++);
      }
    });
    ref.listen(roomJoinsProvider(roomId), (_, _) => setState(() => _tagsGen++));
    ref.listen(roomProvider(roomId).select((v) => v.status), (prev, next) {
      if (next == LinkStatus.live && prev != LinkStatus.live) {
        ref.invalidate(roomSpotifyProvider(roomId));
      }
    });
    final manage = session.may(roomId, 'manage_room') || session.serverOwner;
    final location = _location;
    final tab = location.tab;
    final nowPlaying = view.room.nowPlaying;
    final members = view.room.paused || tab == 1
        ? ref.watch(roomMembersProvider(roomId)).value
        : null;
    final banned = view.room.bans.any(
      (b) => b.target.hasUserId() && b.target.userId == session.userId,
    );
    final recipients = banned
        ? const <Person>[]
        : dedicationRecipients(
            buildRoster(
              members: ref.watch(roomMembersProvider(roomId)).value ?? const {},
              present: view.room.present,
              bans: view.room.bans,
              self: session.userId,
            ),
          );
    final raters = members == null
        ? null
        : ([
            for (final m in members.values)
              if (m.publicRatings && m.userId != session.userId)
                ActorData(name: m.name, avatar: m.avatar, userId: m.userId),
          ]..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          ));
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
                  userId: session.userId,
                  actions: [
                    if (session.may(roomId, 'invite'))
                      JoinRequestsButton(roomId: roomId),
                    if (maySelfPair(session, roomId))
                      IconButton(
                        key: const Key('self-pair'),
                        tooltip: 'Turn this browser into a display',
                        icon: const Icon(Icons.tv),
                        onPressed: () => turnIntoDisplay(
                          context,
                          ref,
                          roomId,
                          session.room(roomId)?.name ?? roomId,
                        ),
                      )
                    else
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
                          _MenuItem.theme => context.go(adminPath(roomId)),
                          _MenuItem.spotify =>
                            showSpotifySettings(
                              context,
                              roomId,
                              send: room.send,
                            ).then(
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
                                title: Text('Theme & events'),
                              ),
                            ),
                          if (session.serverOwner ||
                              spotify != null &&
                                  spotify.configured &&
                                  (manage || spotify.canManage))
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
                    index: tab,
                    children: [
                      PlayQueue(
                        view: view,
                        choreographer: _queue,
                        send: room.send,
                        onFind: _find,
                        onChart: (t) => _chart(requestersOf(t)),
                        self: session.userId,
                        canSkip: session.may(roomId, 'skip'),
                        canModerateDedications: session.may(
                          roomId,
                          'moderate_dedications',
                        ),
                        canVote: session.may(roomId, 'vote'),
                        canTransport: session.may(roomId, 'transport'),
                        canVolume: session.may(roomId, 'volume'),
                        onRated: session.userId == null
                            ? null
                            : (id, stars) {
                                room.rated(id, stars);
                                setState(() => _ratingsGen++);
                              },
                        actorOf: (id) => _actor(id, members, view, session),
                        padding: const EdgeInsets.only(bottom: 110),
                        active: tab == 0,
                      ),
                      TickerMode(
                        enabled: tab == 1,
                        child: LibraryPanel(
                          key: ValueKey('library-${session.userId}'),
                          active: tab == 1,
                          raters: raters,
                          me: session.userId == null
                              ? null
                              : ActorData(
                                  name: session.name ?? 'You',
                                  avatar: session.avatar,
                                  userId: session.userId,
                                ),
                          ratingsGen: _ratingsGen,
                          tagsGen: _tagsGen,
                          onRated: session.userId == null ? null : room.rated,
                          send: room.send,
                          view: view,
                          location: location,
                          onNavigate: _navigate,
                          onHistory: ref.read(browserProvider).historyGo,
                          recipients: recipients,
                          permissions: LibraryPermissions(
                            request: view.room.allows(
                              'request_track',
                              fallback:
                                  !session.isMember(roomId) ||
                                  session.may(roomId, 'request_track'),
                            ),
                            requestAlbum: view.room.allows(
                              'request_album',
                              fallback: session.may(roomId, 'request_album'),
                            ),
                            lock: view.room.allows(
                              'request_locked',
                              fallback: session.may(roomId, 'request_locked'),
                            ),
                            ban: view.room.allows(
                              'ban_track',
                              fallback: session.may(roomId, 'ban_track'),
                            ),
                            tags: session.serverOwner,
                          ),
                          sources: (view.room.epoch, spotify?.available),
                          finder: _finder,
                          padding: const EdgeInsets.only(bottom: 110),
                        ),
                      ),
                      UsersView(
                        roomId: roomId,
                        send: room.send,
                        onChart: (userId) => _chart(requestsOf(userId)),
                      ),
                      TickerMode(
                        enabled: tab == 3,
                        child: ChartsPanel(
                          key: ValueKey('charts-$roomId'),
                          roomId: roomId,
                          send: room.send,
                          location: location,
                          onNavigate: _navigate,
                          onHistory: ref.read(browserProvider).historyGo,
                          onFind: _find,
                          live: view.status == LinkStatus.live,
                          active: tab == 3,
                          canRequest: view.room.allows(
                            'request_track',
                            fallback:
                                !session.isMember(roomId) ||
                                session.may(roomId, 'request_track'),
                          ),
                          padding: const EdgeInsets.only(bottom: 110),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: RoomNavBar(
            tabs: _tabs,
            selected: tab,
            onSelect: (i) => _navigate(
              location.copyWith(music: i == 1, users: i == 2, charts: i == 3),
            ),
            onRequest: () => _navigate(location.copyWith(music: true)),
          ),
          extendBody: true,
        ),
      ),
    );
  }
}

ActorData? _actor(
  String id,
  Map<String, RoomMember>? members,
  RoomView view,
  SessionState session,
) {
  final m = members?[id];
  final p = view.room.present[id];
  final name = id == session.userId ? session.name : m?.name ?? p?.name;
  if (name == null) return null;
  final avatar = id == session.userId ? session.avatar : m?.avatar ?? p?.avatar;
  return ActorData(name: name, avatar: avatar, userId: id);
}
