import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../net/room_connection.dart';
import '../platform/browser.dart';
import '../protocol/protocol.dart';
import 'api.dart';

final browserProvider = Provider<Browser>((ref) => createBrowser());

class RoomAccess {
  const RoomAccess({
    required this.slug,
    this.name = '',
    this.role = '',
    this.permissions = const {},
    this.canGrantListener = false,
  });

  factory RoomAccess.fromJson(Map<String, Object?> j) => RoomAccess(
    canGrantListener: j['canGrantListener'] == true,
    slug: j['slug'] as String? ?? '',
    name: j['name'] as String? ?? '',
    role: j['role'] as String? ?? '',
    permissions: {
      for (final p in j['permissions'] as List? ?? const []) p as String,
    },
  );

  final String slug;
  final String name;
  final String role;
  final Set<String> permissions;
  final bool canGrantListener;
}

class SessionState {
  const SessionState({
    this.userId,
    this.name,
    this.avatar,
    this.description = '',
    this.publicRatings = false,
    this.devAuth = false,
    this.unreachable = false,
    this.serverOwner = false,
    this.canHandoff = false,
    this.passkeys = false,
    this.displayRoom,
    this.rooms = const [],
    this.pending = const [],
    this.denied = const {},
  });

  static const signedOut = SessionState();

  final String? userId;
  final String? name;
  final String? avatar;
  final String description;
  final bool publicRatings;
  final bool devAuth;
  final bool unreachable;
  final bool serverOwner;
  final bool canHandoff;

  /// Signed in: this session may add passkeys. Signed out: the server accepts
  /// passkey sign-in.
  final bool passkeys;
  final String? displayRoom;
  final List<RoomAccess> rooms;
  final List<String> pending;
  final Set<String> denied;

  bool get signedIn => userId != null;
  bool get isDisplay => displayRoom != null;

  RoomAccess? room(String slug) {
    for (final r in rooms) {
      if (r.slug == slug) return r;
    }
    return null;
  }

  bool isMember(String slug) => room(slug) != null;

  bool may(String slug, String permission) =>
      room(slug)?.permissions.contains(permission) ?? false;

  bool isPending(String slug) => !isMember(slug) && pending.contains(slug);

  bool wasDenied(String slug) => !isMember(slug) && denied.contains(slug);

  /// Where `/` should land: the default room, else the first room the user
  /// belongs to or awaits, else null when there is none.
  String? homeRoom(String preferred) {
    if (rooms.isEmpty && pending.isEmpty) return null;
    if (isMember(preferred)) return preferred;
    if (rooms.isNotEmpty) return rooms.first.slug;
    return pending.first;
  }
}

class ApiError implements Exception {
  ApiError(this.status, this.message, [this.body = const {}]);

  final int status;
  final String message;
  final Map<String, Object?> body;

  @override
  String toString() => message;
}

String apiErrorMessage(ApiResponse res) =>
    res.body['error'] as String? ?? 'The server said ${res.status}';

class JoinResult {
  const JoinResult(this.room, {this.pending = false});

  final String room;
  final bool pending;
}

class Session extends Notifier<SessionState> {
  @override
  SessionState build() => SessionState.signedOut;

  Browser get _browser => ref.read(browserProvider);

  Future<int> refresh() async {
    final res = await _browser.api('GET', '/api/me');
    final devAuth = res.body['devAuth'] == true;
    final passkeys = res.body['passkeys'] == true;
    if (res.status == 200) {
      final b = res.body;
      final display = b['display'];
      state = SessionState(
        userId: b['userId'] as String?,
        name: b['name'] as String?,
        avatar: b['avatar'] as String?,
        description: b['description'] as String? ?? '',
        publicRatings: b['publicRatings'] == true,
        devAuth: devAuth,
        passkeys: passkeys,
        serverOwner: b['serverOwner'] == true,
        canHandoff: b['canHandoff'] == true,
        displayRoom: display is Map ? display['room'] as String? : null,
        rooms: [
          for (final r in b['rooms'] as List? ?? const [])
            RoomAccess.fromJson((r as Map).cast<String, Object?>()),
        ],
        pending: [
          for (final p in b['pending'] as List? ?? const []) p as String,
        ],
        denied: state.denied,
      );
    } else if (res.status == 401) {
      state = SessionState(
        devAuth: devAuth,
        passkeys: passkeys,
        denied: state.denied,
      );
    }
    return res.status;
  }

  Future<void> start() async {
    try {
      final status = await refresh();
      if (status == 200 || status == 401) return;
    } catch (_) {}
    state = SessionState(
      devAuth: state.devAuth,
      passkeys: state.passkeys,
      unreachable: true,
    );
  }

  Future<void> devSignIn(String name) async {
    final res = await _browser.api('POST', '/api/dev/session', {'name': name});
    if (res.status != 200) throw ApiError(res.status, apiErrorMessage(res));
    await refresh();
  }

  Future<JoinResult> join(String token, String name, {String? avatar}) async {
    final res = await _browser.api('POST', '/api/join', {
      'token': token,
      'name': name,
      'label': _browser.deviceLabel,
      'as': state.userId ?? '',
      'avatar': ?avatar,
    });
    if (res.status == 409) await _quietRefresh();
    if (res.status != 200) throw ApiError(res.status, apiErrorMessage(res));
    final room = res.body['room'] as String? ?? '';
    final pending = res.body['pending'] == true;
    state = SessionState(
      userId: res.body['userId'] as String?,
      name: res.body['name'] as String?,
      avatar: avatar,
      devAuth: state.devAuth,
      pending: pending && room.isNotEmpty ? [room] : const [],
      denied: {...state.denied}..remove(room),
    );
    if (pending && room.isNotEmpty) {
      try {
        await checkPending(room);
      } catch (_) {}
    } else {
      await _quietRefresh();
    }
    return JoinResult(room, pending: pending);
  }

  /// Rechecks a pending join; a revoked device or a dropped request means the
  /// join was denied.
  Future<void> checkPending(String room) async {
    final status = await refresh();
    final gone =
        status == 401 ||
        (status == 200 &&
            !state.isMember(room) &&
            !state.pending.contains(room));
    if (gone) state = _withDenied(room);
  }

  SessionState _withDenied(String room) => SessionState(
    userId: state.userId,
    name: state.name,
    avatar: state.avatar,
    description: state.description,
    publicRatings: state.publicRatings,
    devAuth: state.devAuth,
    serverOwner: state.serverOwner,
    canHandoff: state.canHandoff,
    passkeys: state.passkeys,
    displayRoom: state.displayRoom,
    rooms: state.rooms,
    pending: state.pending,
    denied: {...state.denied, room},
  );

  /// Redeems a handoff without reloading the session; callers refresh after.
  Future<void> redeemHandoff(String token, {required bool replace}) async {
    final res = await _browser.api('POST', '/api/handoff', {
      'token': token,
      'label': _browser.deviceLabel,
      'as': state.userId ?? '',
      'replace': replace,
    });
    if (res.status != 200) throw ApiError(res.status, apiErrorMessage(res));
    state = SessionState(
      userId: res.body['userId'] as String?,
      name: res.body['name'] as String?,
      devAuth: state.devAuth,
    );
  }

  Future<void> _quietRefresh() async {
    try {
      await refresh();
    } catch (_) {}
  }

  Future<void> signOut() async {
    final res = await _browser.api('DELETE', '/api/session');
    if (res.status != 204 && res.status != 401) {
      throw ApiError(res.status, apiErrorMessage(res));
    }
    signedOutByServer();
  }

  /// Throws [PasskeyException] when the browser refuses.
  Future<void> passkeySignIn(
    PasskeyCeremony ceremony, {
    required String as,
    required bool replace,
  }) async {
    final credential = await _browser.getPasskey(ceremony.options);
    final res = await _browser.api('POST', '/api/passkey/finish', {
      'ceremony': ceremony.id,
      'credential': credential,
      'label': _browser.deviceLabel,
      'as': as,
      'replace': replace,
    });
    if (res.status == 409) await _quietRefresh();
    if (res.status != 200) throw ApiError(res.status, apiErrorMessage(res));
    var status = 0;
    for (var attempt = 0; attempt < 3; attempt++) {
      if (attempt > 0) await Future<void>.delayed(const Duration(seconds: 1));
      try {
        status = await refresh();
      } catch (_) {
        status = 0;
      }
      if (status == 200 || status == 401) break;
    }
    if (status == 401) {
      throw ApiError(
        401,
        "Signed in, but this browser didn't keep the session.",
      );
    }
    if (status != 200) {
      throw ApiError(status, 'Signed in; reload to continue.');
    }
    if (state.userId != res.body['userId']) {
      throw ApiError(409, 'You are signed in as someone else now.');
    }
  }

  void signedOutByServer() => state = SessionState(devAuth: state.devAuth);

  bool _becomingDisplay = false;

  /// While set, a revoked room connection is the swap to a display, not a
  /// sign-out.
  bool get becomingDisplay => _becomingDisplay;

  Future<void> becomeDisplay(
    String room, {
    required String as,
    bool force = false,
  }) async {
    if (_becomingDisplay) throw StateError('already becoming a display');
    _becomingDisplay = true;
    try {
      final ApiResponse res;
      try {
        res = await _browser.api('POST', '/api/display/pair/self', {
          'room': room,
          'as': as,
          'force': force,
        });
      } catch (_) {
        if (await _isDisplayOf(room) == true) return;
        rethrow;
      }
      if (res.status >= 500 && await _isDisplayOf(room) == true) return;
      if (res.status != 200) {
        if (res.status == 409 && res.body['lastSignIn'] != true) {
          await _quietRefresh();
        }
        throw ApiError(res.status, apiErrorMessage(res), res.body);
      }
      switch (await _isDisplayOf(room, attempts: 3)) {
        case true:
          return;
        case false:
          throw ApiError(
            401,
            "This browser didn't keep the display sign-in. Reload and pair "
            'it with a code instead.',
          );
        case null:
          throw ApiError(0, "Couldn't confirm the switch. Reload the page.");
      }
    } finally {
      _becomingDisplay = false;
    }
  }

  /// Null when the session could not be checked.
  Future<bool?> _isDisplayOf(String room, {int attempts = 1}) async {
    for (var attempt = 0; attempt < attempts; attempt++) {
      if (attempt > 0) await Future<void>.delayed(const Duration(seconds: 1));
      try {
        final status = await refresh();
        if (status == 200 || status == 401) return state.displayRoom == room;
      } catch (_) {}
    }
    return null;
  }
}

final sessionProvider = NotifierProvider<Session, SessionState>(Session.new);

/// Bumped on every successful join, including silent rejoins on a live socket.
final roomJoinsProvider = Provider.family<Object, String>((ref, _) => Object());

class LinkFragment extends Notifier<String?> {
  LinkFragment(this.key);

  final String key;

  @override
  String? build() => ref.read(browserProvider).takeFragment(key);

  void set(String? value) => state = value;
}

/// The `#t=` token of an invite or handoff link.
final joinTokenProvider = NotifierProvider<LinkFragment, String?>(
  () => LinkFragment('t'),
);

/// The `#c=` code of a display pairing link.
final pairCodeProvider = NotifierProvider<LinkFragment, String?>(
  () => LinkFragment('c'),
);

/// Picks up a `#t=` or `#c=` that arrives without a page load.
final fragmentWatcherProvider = Provider<void>((ref) {
  final browser = ref.read(browserProvider);
  final sub = browser.fragmentChanges.listen((_) {
    for (final p in [joinTokenProvider, pairCodeProvider]) {
      final value = browser.takeFragment(ref.read(p.notifier).key);
      if (value != null) ref.read(p.notifier).set(value);
    }
  });
  ref.onDispose(sub.cancel);
});

class Room extends Notifier<RoomView> {
  Room(this.roomId);

  final String roomId;
  late RoomConnection _conn;

  @override
  RoomView build() {
    final browser = ref.read(browserProvider);
    final base = browser.base;
    final wsUrl = Uri(
      scheme: base.scheme == 'https' ? 'wss' : 'ws',
      host: base.host,
      port: base.port,
      path: '/ws',
    );
    _conn = RoomConnection(
      roomId: roomId,
      connect: () => browser.connect(wsUrl),
      authenticate: _authenticate,
      onChange: _onChange,
      onJoined: _onJoined,
      wakeups: browser.wakeups,
      pageHides: browser.pageHides,
    );
    ref.onDispose(_conn.dispose);
    _conn.start();
    return _conn.view;
  }

  void _onChange(RoomView v) {
    state = v;
    final user = switch (v.event) {
      final ev? when ev.whichBody() == Event_Body.memberChanged =>
        ev.memberChanged.userId,
      final ev? when ev.whichBody() == Event_Body.banned =>
        ev.banned.ban.target.userId,
      final ev? when ev.whichBody() == Event_Body.unbanned =>
        ev.unbanned.target.userId,
      _ => '',
    };
    if (user.isEmpty) return;
    _refreshMembers();
    if (user == ref.read(sessionProvider).userId) {
      unawaited(
        ref.read(sessionProvider.notifier).refresh().catchError((_) => 0),
      );
    }
  }

  void _refreshMembers() => ref.invalidate(roomMembersProvider(roomId));

  void _onJoined() {
    _refreshMembers();
    ref.invalidate(roomJoinsProvider(roomId));
  }

  String? _userId;

  // The WebSocket handshake hides a 401, so check the session before each connect.
  Future<AuthCheck> _authenticate() async {
    final int status;
    try {
      status = await ref.read(sessionProvider.notifier).refresh();
    } catch (_) {
      return AuthCheck.failed;
    }
    final user = ref.read(sessionProvider).userId;
    if (_userId != null && user != _userId) _conn.forgetSnapshot();
    _userId = user ?? _userId;
    return switch (status) {
      200 => AuthCheck.ok,
      401 => AuthCheck.rejected,
      _ => AuthCheck.failed,
    };
  }

  Future<Result> send(Command cmd) => _conn.send(cmd);

  void rated(String entryId, int stars) => _conn.setMyRating(entryId, stars);

  void retryNow() => _conn.retryNow();
}

final roomProvider = NotifierProvider.autoDispose
    .family<Room, RoomView, String>(Room.new);
