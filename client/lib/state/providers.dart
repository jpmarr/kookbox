import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../net/room_connection.dart';
import '../platform/browser.dart';
import '../protocol/protocol.dart';

final browserProvider = Provider<Browser>((ref) => createBrowser());

class SessionState {
  const SessionState({
    this.userId,
    this.name,
    this.devAuth = false,
    this.unreachable = false,
  });

  static const signedOut = SessionState();

  final String? userId;
  final String? name;
  final bool devAuth;
  final bool unreachable;

  bool get signedIn => userId != null;
}

class ApiError implements Exception {
  ApiError(this.status, this.message);

  final int status;
  final String message;

  @override
  String toString() => message;
}

class Session extends Notifier<SessionState> {
  @override
  SessionState build() => SessionState.signedOut;

  Browser get _browser => ref.read(browserProvider);

  Future<int> refresh() async {
    final res = await _browser.api('GET', '/api/me');
    final devAuth = res.body['devAuth'] == true;
    if (res.status == 200) {
      state = SessionState(
        userId: res.body['userId'] as String?,
        name: res.body['name'] as String?,
        devAuth: devAuth,
      );
    } else if (res.status == 401) {
      state = SessionState(devAuth: devAuth);
    }
    return res.status;
  }

  Future<void> start() async {
    try {
      final status = await refresh();
      if (status == 200 || status == 401) return;
    } catch (_) {}
    state = SessionState(devAuth: state.devAuth, unreachable: true);
  }

  Future<void> devSignIn(String name) async {
    final res = await _browser.api('POST', '/api/dev/session', {'name': name});
    if (res.status != 200) throw ApiError(res.status, _message(res));
    await refresh();
  }

  Future<String> join(String token, String name) async {
    final res = await _browser.api('POST', '/api/join', {
      'token': token,
      'name': name,
      'as': state.userId ?? '',
    });
    if (res.status == 409) await _quietRefresh();
    if (res.status != 200) throw ApiError(res.status, _message(res));
    state = SessionState(
      userId: res.body['userId'] as String?,
      name: res.body['name'] as String?,
      devAuth: state.devAuth,
    );
    await _quietRefresh();
    return res.body['room'] as String? ?? '';
  }

  Future<void> _quietRefresh() async {
    try {
      await refresh();
    } catch (_) {}
  }

  Future<void> signOut() async {
    final res = await _browser.api('DELETE', '/api/session');
    if (res.status != 204 && res.status != 401) {
      throw ApiError(res.status, _message(res));
    }
    signedOutByServer();
  }

  void signedOutByServer() => state = SessionState(devAuth: state.devAuth);

  static String _message(ApiResponse res) =>
      res.body['error'] as String? ?? 'The server said ${res.status}';
}

final sessionProvider = NotifierProvider<Session, SessionState>(Session.new);

final joinTokenProvider = Provider<String?>(
  (ref) => ref.read(browserProvider).takeJoinToken(),
);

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
      onChange: (v) => state = v,
      wakeups: browser.wakeups,
    );
    ref.onDispose(_conn.dispose);
    _conn.start();
    return _conn.view;
  }

  // The WebSocket handshake hides a 401, so check the session before each connect.
  Future<AuthCheck> _authenticate() async {
    final int status;
    try {
      status = await ref.read(sessionProvider.notifier).refresh();
    } catch (_) {
      return AuthCheck.failed;
    }
    return switch (status) {
      200 => AuthCheck.ok,
      401 => AuthCheck.rejected,
      _ => AuthCheck.failed,
    };
  }

  Future<Result> send(Command cmd) => _conn.send(cmd);
}

final roomProvider = NotifierProvider.autoDispose
    .family<Room, RoomView, String>(Room.new);
