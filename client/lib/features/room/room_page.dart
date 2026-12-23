import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../net/room_connection.dart';
import '../../platform/browser.dart';
import '../../protocol/protocol.dart' show Event_Body;
import '../../state/api.dart';
import '../../state/providers.dart';
import '../admin/admin_page.dart';
import '../display/speaker.dart';
import '../signin/join_waiting.dart';
import '../signin/signed_out.dart';
import 'devices_sheet.dart';
import 'handoff_sheet.dart';
import 'listen_button.dart';
import 'member_sheet.dart';
import 'room_dock.dart';
import 'room_menu.dart';
import '../../domain/choreography.dart';
import '../../domain/library_location.dart';
import '../../domain/roster.dart';
import 'library/library_actions.dart';
import '../../motion/queue_choreographer.dart';
import 'play_queue.dart';
import 'notice_feed.dart';
import 'library/library_panel.dart';
import 'charts/charts_panel.dart';
import 'status_strip.dart';
import 'room_shell.dart';
import 'spotify_import_sheet.dart';
import 'users_view.dart';
import '../../ui/room_theme_sync.dart';
import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';

class RoomPage extends ConsumerWidget {
  const RoomPage({super.key, required this.roomId, this.query = const {}});

  final String roomId;

  /// The room URL's query, which holds the tab and the Music tab's place.
  final Map<String, String> query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    if (session.isPending(roomId) || session.wasDenied(roomId)) {
      return JoinWaitingView(room: roomId);
    }
    return _RoomView(roomId: roomId, query: query);
  }
}

const listenLevelSetting = 'kookbox.listenLevel';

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
  final _menuKey = GlobalKey();
  late QueueChoreographer _queue = _newQueue();
  late Speaker _speaker = _newSpeaker();
  late final StreamSubscription<void> _wakeups;

  QueueChoreographer _newQueue() => QueueChoreographer(
    QueueView.of(ref.read(roomProvider(widget.roomId)).room),
  );

  Speaker _newSpeaker() {
    final browser = ref.read(browserProvider);
    return Speaker(
      roomId: widget.roomId,
      audio: browser.createAudio(),
      fetch: (path) => browser.api('GET', path),
      local: true,
      level: _savedLevel(browser),
    );
  }

  int _savedLevel(Browser browser) {
    try {
      final saved = int.tryParse(browser.readSetting(listenLevelSetting) ?? '');
      return (saved ?? 100).clamp(1, 100);
    } catch (_) {
      return 100;
    }
  }

  // A saved 0 would leave a guest without a slider silent for good.
  void _saveLevel(int level) {
    if (level == 0) return;
    try {
      ref.read(browserProvider).writeSetting(listenLevelSetting, '$level');
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    _wakeups = ref.read(browserProvider).wakeups.listen((_) => _speaker.wake());
  }

  @override
  void didUpdateWidget(_RoomView old) {
    super.didUpdateWidget(old);
    if (old.roomId != widget.roomId) {
      _queue.dispose();
      _queue = _newQueue();
      _speaker.dispose();
      _speaker = _newSpeaker();
    }
  }

  @override
  void dispose() {
    unawaited(_wakeups.cancel());
    _speaker.dispose();
    _finder.dispose();
    _queue.dispose();
    super.dispose();
  }

  LibraryLocation get _location => LibraryLocation.fromQuery(widget.query);

  void _navigate(LibraryLocation to, {bool replace = false}) {
    final uri = Uri(
      path: '/room/${Uri.encodeComponent(widget.roomId)}',
      queryParameters: to.toQuery(),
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

  bool _gone(LinkStatus s) =>
      s == LinkStatus.roomNotFound || s == LinkStatus.notMember;

  void _openDisplay() {
    _speaker.stop();
    ref
        .read(browserProvider)
        .openExternal(
          '/display?room=${Uri.encodeQueryComponent(widget.roomId)}',
        );
  }

  Future<void> _signOut() async {
    try {
      await ref.read(sessionProvider.notifier).signOut();
      if (mounted) context.go('/signin');
    } catch (e) {
      if (!mounted) return;
      showToast(
        context,
        ToastData('Sign-out failed: $e. Try again.', kind: ToastKind.error),
      );
    }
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
    ref.listen(roomProvider(roomId).select((v) => v.room.noAudioStream), (
      _,
      silent,
    ) {
      if (silent) _speaker.stop();
    });
    ref.listen(roomProvider(roomId).select((v) => v.status), (prev, next) {
      if (next == LinkStatus.live && prev != LinkStatus.live) {
        ref.invalidate(roomSpotifyProvider(roomId));
      }
      if (_gone(next)) {
        _speaker.stop();
      }
    });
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
    final live = view.status == LinkStatus.live;
    final strip = ValueListenableBuilder(
      valueListenable: _speaker,
      builder: (context, status, _) => RoomStatusStrip(
        view: view,
        self: session.userId,
        floating: !live,
        listening: status.listening,
        onRetry: room.retryNow,
        onReload: () => ref.read(browserProvider).reload(),
      ),
    );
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
                  name: name,
                  avatar: session.avatar,
                  userId: session.userId,
                  onProfile: session.userId == null
                      ? null
                      : () => showProfileSheet(context),
                  tabs: TabBarData(
                    tabs: _tabs,
                    selected: tab,
                    onSelect: (i) => _navigate(
                      location.copyWith(
                        music: i == 1,
                        users: i == 2,
                        charts: i == 3,
                      ),
                      replace: true,
                    ),
                  ),
                  listen: view.room.noAudioStream
                      ? null
                      : ListenButton(
                          status: _speaker,
                          onStart: _gone(view.status)
                              ? null
                              : _speaker.startFromGesture,
                          onStop: _speaker.stop,
                        ),
                  menu: RoomMenu(
                    key: _menuKey,
                    roomId: roomId,
                    items: {
                      if (session.may(roomId, 'invite'))
                        RoomMenuItem.joinRequests,
                      RoomMenuItem.openDisplay,
                      if (session.canHandoff) ...[
                        RoomMenuItem.handoff,
                        RoomMenuItem.devices,
                      ],
                      if (adminSections(session, roomId).isNotEmpty)
                        RoomMenuItem.admin,
                      RoomMenuItem.signOut,
                    },
                    onSelected: (item) => switch (item) {
                      RoomMenuItem.joinRequests => null,
                      RoomMenuItem.openDisplay => _openDisplay(),
                      RoomMenuItem.handoff => showHandoff(context),
                      RoomMenuItem.devices => showDevices(context),
                      RoomMenuItem.admin =>
                        ref
                            .read(browserProvider)
                            .openExternal(adminPath(roomId)),
                      RoomMenuItem.signOut => _signOut(),
                    },
                  ),
                ),
                if (live) strip,
                RoomNoticeFeed(
                  key: ValueKey('notices-$roomId'),
                  roomId: roomId,
                  send: room.send,
                  bottomInset: dockClearance - 14,
                ),
                Expanded(
                  child: Stack(
                    children: [
                      IndexedStack(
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
                            onRated: session.userId == null
                                ? null
                                : (id, stars) {
                                    room.rated(id, stars);
                                    setState(() => _ratingsGen++);
                                  },
                            actorOf: (id) => _actor(id, members, view, session),
                            padding: const EdgeInsets.only(
                              bottom: dockClearance,
                            ),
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
                              onRated: session.userId == null
                                  ? null
                                  : room.rated,
                              addRestOfAlbum: session.serverOwner
                                  ? (id) async {
                                      final job = await importSpotifyAlbum(
                                        ref.read(apiProvider),
                                        id,
                                      );
                                      return (
                                        message: importOutcome(job),
                                        ok:
                                            job.state !=
                                            PlaylistImportState.failed,
                                      );
                                    }
                                  : null,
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
                                  fallback: session.may(
                                    roomId,
                                    'request_album',
                                  ),
                                ),
                                lock: view.room.allows(
                                  'request_locked',
                                  fallback: session.may(
                                    roomId,
                                    'request_locked',
                                  ),
                                ),
                                ban: view.room.allows(
                                  'ban_track',
                                  fallback: session.may(roomId, 'ban_track'),
                                ),
                                tags: session.serverOwner,
                              ),
                              sources: (
                                view.room.epoch,
                                spotify?.available,
                                view.room.theme?.libraryLimit,
                              ),
                              finder: _finder,
                              padding: const EdgeInsets.only(
                                bottom: dockClearance,
                              ),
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
                              padding: const EdgeInsets.only(
                                bottom: dockClearance,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (!live)
                        Positioned(top: 0, left: 0, right: 0, child: strip),
                    ],
                  ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: ValueListenableBuilder(
            valueListenable: _speaker,
            builder: (context, status, _) => RoomDock(
              key: ValueKey('dock-$roomId'),
              listening: status.listening ? _speaker : null,
              onLevelChosen: _saveLevel,
              view: view,
              send: room.send,
              self: session.userId,
              actorOf: (id) => _actor(id, members, view, session),
              canTransport: session.may(roomId, 'transport'),
              canVolume: session.may(roomId, 'volume'),
              canSkip: session.may(roomId, 'skip'),
              onRequest: () =>
                  _navigate(location.copyWith(music: true), replace: true),
            ),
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
