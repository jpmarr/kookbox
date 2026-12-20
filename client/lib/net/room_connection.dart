import 'dart:async';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:fixnum/fixnum.dart';

import '../platform/browser.dart';
import '../protocol/protocol.dart';
import '../state/room_state.dart';
import 'backoff.dart';

enum LinkStatus {
  connecting,
  live,
  reconnecting,
  unauthorized,
  notMember,
  roomNotFound,
  reloadRequired,
}

class RoomView {
  const RoomView(
    this.status,
    this.room, {
    this.serverOffsetMs,
    this.replayed = false,
    this.event,
    this.retryAtLocalMs,
  });

  final LinkStatus status;
  final RoomState room;

  /// Whether [room] came from an event the server replayed on a join.
  final bool replayed;

  /// Server clock minus local clock, from fresh events; null until one arrives.
  final int? serverOffsetMs;

  /// The event that produced [room]; null when only the status changed.
  final Event? event;

  /// Local time of the next automatic reconnect attempt.
  final int? retryAtLocalMs;

  int? serverNow(int localNowMs) =>
      serverOffsetMs == null ? null : localNowMs + serverOffsetMs!;
}

enum AuthCheck { ok, rejected, failed }

class Disconnected implements Exception {
  @override
  String toString() => 'Not connected to the room';
}

class CommandTimeout implements Exception {
  @override
  String toString() => 'The server did not answer in time';
}

class CommandError implements Exception {
  CommandError(this.error);

  final Error error;

  @override
  String toString() => error.detail.isEmpty
      ? error.code.name
      : '${error.code.name}: ${error.detail}';
}

const closeProtocol = 4002;
const closeRevoked = 4003;

class RoomConnection {
  RoomConnection({
    required this.roomId,
    required this.connect,
    required this.authenticate,
    required this.onChange,
    this.onJoined,
    Stream<void>? wakeups,
    Stream<void>? pageHides,
    Backoff? backoff,
    this.timeout = const Duration(seconds: 10),
    this.commandTimeout = const Duration(seconds: 15),
    int Function()? localNow,
  }) : _localNow = localNow ?? (() => clock.now().millisecondsSinceEpoch),
       _backoff = backoff ?? Backoff(),
       _view = RoomView(LinkStatus.connecting, RoomState(roomId: roomId)) {
    _wakeups = wakeups?.listen((_) => _wake());
    _hides = pageHides?.listen((_) => _hide());
  }

  final String roomId;
  final Transport Function() connect;
  final Future<AuthCheck> Function() authenticate;
  final void Function(RoomView) onChange;

  /// Called after every successful join, including silent rejoins on wake.
  final void Function()? onJoined;
  final Duration timeout;

  /// Longer than the server's own 10s budget, so a slow answer isn't taken for a dead link.
  final Duration commandTimeout;
  final Backoff _backoff;
  final int Function() _localNow;

  RoomView _view;
  int? _freshOffset;
  Transport? _transport;
  StreamSubscription<Uint8List>? _frames;
  StreamSubscription<void>? _wakeups;
  StreamSubscription<void>? _hides;
  bool _hidden = false;
  int _attempt = 0;
  Timer? _retry;
  int? _retryAt;
  Timer? _joinTimer;
  String? _joinId;
  Int64? _joinTarget;
  bool _awaitingSnapshot = false;
  bool _resync = false;
  bool _disposed = false;
  bool _opening = false;
  int _nextId = 0;
  final _pending = <String, Completer<Result>>{};

  RoomView get view => _view;

  bool get _syncing => _joinTimer?.isActive ?? false;

  void start() => unawaited(_open());

  bool get _terminal => switch (_view.status) {
    LinkStatus.unauthorized ||
    LinkStatus.notMember ||
    LinkStatus.roomNotFound ||
    LinkStatus.reloadRequired => true,
    _ => false,
  };

  void _set(
    LinkStatus status, [
    RoomState? room,
    bool replayed = false,
    Event? event,
  ]) {
    if (_disposed) return;
    _view = RoomView(
      status,
      room ?? _view.room,
      serverOffsetMs: _freshOffset ?? _view.serverOffsetMs,
      replayed: replayed,
      event: event,
      retryAtLocalMs: _retry?.isActive ?? false ? _retryAt : null,
    );
    onChange(_view);
  }

  Future<void> _open() async {
    if (_disposed || _terminal || _opening || _transport != null) return;
    _retry?.cancel();
    _retry = null;
    _opening = true;
    _hidden = false;
    final attempt = _attempt;
    if (_view.retryAtLocalMs != null) _set(_view.status);
    AuthCheck? auth;
    try {
      auth = await authenticate().timeout(timeout);
    } catch (_) {}
    _opening = false;
    if (_disposed) return;
    if (attempt != _attempt) {
      if (!_hidden) start();
      return;
    }
    if (auth == null) return _scheduleRetry();
    switch (auth) {
      case AuthCheck.rejected:
        return _set(LinkStatus.unauthorized);
      case AuthCheck.failed:
        return _scheduleRetry();
      case AuthCheck.ok:
    }

    final t = connect();
    _transport = t;
    _freshOffset = null;
    _frames = t.frames.listen(
      (data) => _onFrame(t, data),
      onDone: () => _onClosed(t),
    );
    try {
      await t.ready.timeout(timeout);
    } on TimeoutException {
      return _drop(t, 'handshake timeout');
    } catch (_) {
      return;
    }
    if (_transport != t || _disposed) return;
    _join(t);
  }

  void _join(Transport t) {
    final room = _view.room;
    final resume = !_resync && room.hasSnapshot;
    final join = JoinRoom(
      roomId: roomId,
      policyWindows: true,
      progress: true,
      roomEvents: true,
      musicAdded: true,
      tags: true,
    );
    if (resume) {
      join
        ..epoch = room.epoch
        ..lastSeq = room.seq;
    }
    final id = _newId();
    _joinId = id;
    _joinTarget = null;
    _awaitingSnapshot = false;
    _write(t, Command(id: id, joinRoom: join));
    _joinTimer?.cancel();
    _joinTimer = Timer(commandTimeout, () => _drop(t, 'join timeout'));
  }

  void _onFrame(Transport t, Uint8List data) {
    if (_transport != t || _disposed) return;
    final Envelope env;
    try {
      env = Envelope.fromBuffer(data);
    } catch (_) {
      return _drop(t, 'bad frame');
    }
    if (needsReload(env)) {
      _set(LinkStatus.reloadRequired);
      t.close();
      return;
    }
    switch (env.whichBody()) {
      case Envelope_Body.result:
        _onResult(t, env.result);
      case Envelope_Body.event:
        _onEvent(t, env.event);
      default:
    }
  }

  void _onResult(Transport t, Result res) {
    if (res.commandId != _joinId) {
      _pending.remove(res.commandId)?.complete(res);
      return;
    }
    _joinId = null;
    switch (res.whichOutcome()) {
      case Result_Outcome.joinRoom:
        final j = res.joinRoom;
        _joinTarget = j.seq;
        onJoined?.call();
        final resumed = j.resumed && j.epoch == _view.room.epoch;
        _awaitingSnapshot = !resumed;
        if (resumed && _view.room.seq >= j.seq) _goLive();
      case Result_Outcome.error
          when res.error.code == ErrorCode.ERROR_CODE_INVALID:
        _set(LinkStatus.roomNotFound);
        t.close();
      case Result_Outcome.error
          when res.error.code == ErrorCode.ERROR_CODE_DENIED:
        _set(LinkStatus.notMember, RoomState(roomId: roomId));
        t.close();
      default:
        _drop(t, 'join failed');
    }
  }

  void _onEvent(Transport t, Event ev) {
    if (_joinTarget == null) return;
    final isSnapshot = ev.whichBody() == Event_Body.snapshot;
    if (_awaitingSnapshot && !isSnapshot) return;
    final fresh = isSnapshot || ev.seq == 0 || ev.seq > _joinTarget!;
    if (fresh && ev.atUnixMs > 0) {
      // Delays only shrink a sample, so the largest is the closest.
      final sample = ev.atUnixMs.toInt() - _localNow();
      final known = _freshOffset;
      _freshOffset = known == null ? sample : max(known, sample);
    }
    final RoomState next;
    try {
      next = applyEvent(_view.room, ev);
    } on ResyncRequired {
      _resync = true;
      return _drop(t, 'resync', retryNow: true);
    }
    _awaitingSnapshot = false;
    if (isSnapshot) _resync = false;
    if (isSnapshot || next.seq >= _joinTarget!) {
      _goLive(next, !fresh, ev);
    } else if (_view.status == LinkStatus.live) {
      _set(LinkStatus.live, next, true, ev);
    } else {
      _view = RoomView(
        _view.status,
        next,
        serverOffsetMs: _freshOffset ?? _view.serverOffsetMs,
      );
    }
  }

  void _goLive([RoomState? room, bool replayed = false, Event? event]) {
    _joinTimer?.cancel();
    _backoff.reset();
    _set(LinkStatus.live, room, replayed, event);
  }

  void _drop(Transport t, String reason, {bool retryNow = false}) {
    if (_transport != t) return;
    debugPrint('kookbox: dropping room link: $reason');
    _teardown(t);
    t.close(1000, reason);
    if (retryNow) {
      _set(LinkStatus.reconnecting);
      start();
    } else {
      _scheduleRetry();
    }
  }

  void _onClosed(Transport t) {
    if (_transport != t) return;
    debugPrint('kookbox: room link closed: ${t.closeCode} ${t.closeReason}');
    _teardown(t);
    if (t.closeCode == closeProtocol) return _set(LinkStatus.reloadRequired);
    if (t.closeCode == closeRevoked) return _set(LinkStatus.unauthorized);
    _scheduleRetry();
  }

  void _teardown(Transport t) {
    _transport = null;
    _joinId = null;
    _joinTarget = null;
    _joinTimer?.cancel();
    unawaited(_frames?.cancel());
    _frames = null;
    for (final c in _pending.values) {
      c.completeError(Disconnected());
    }
    _pending.clear();
  }

  void _scheduleRetry() {
    if (_disposed || _terminal) return;
    _retry?.cancel();
    final delay = _backoff.next();
    _retryAt = _localNow() + delay.inMilliseconds;
    _retry = Timer(delay, start);
    _set(LinkStatus.reconnecting);
  }

  void retryNow() {
    if (_retry?.isActive ?? false) start();
  }

  /// Records the caller's rating of [entryId] while it is still the one playing.
  void setMyRating(String entryId, int stars) {
    final room = _view.room;
    if (room.nowPlaying?.id != entryId || room.myRating == stars) return;
    _set(_view.status, room.withMyRating(stars));
  }

  /// The next join asks for a snapshot instead of resuming, as after a change of user.
  void forgetSnapshot() {
    _resync = true;
    final room = _view.room;
    if (room.myRating != null) _set(_view.status, room.withMyRating(null));
  }

  // A socket can look open after the device sleeps; rejoining on it proves it.
  void _wake() {
    final t = _transport;
    if (t == null) {
      if (_retry != null || _hidden) {
        _hidden = false;
        start();
      }
    } else if (_view.status == LinkStatus.live && !_syncing) {
      _join(t);
    }
  }

  // A page frozen in the back/forward cache still answers pings, so it would stay present.
  void _hide() {
    if (_disposed || _terminal) return;
    _retry?.cancel();
    _retry = null;
    _hidden = true;
    _attempt++;
    final t = _transport;
    if (t != null) {
      _teardown(t);
      t.close();
    }
    _set(LinkStatus.reconnecting);
  }

  String _newId() => 'c${_nextId++}';

  void _write(Transport t, Command cmd) => t.send(
    (Envelope(protocol: protocolVersion, command: cmd)).writeToBuffer(),
  );

  /// Throws [CommandError], [CommandTimeout] or [Disconnected].
  Future<Result> send(Command cmd) async {
    final t = _transport;
    if (t == null || _view.status != LinkStatus.live) throw Disconnected();
    final id = _newId();
    final done = Completer<Result>();
    _pending[id] = done;
    _write(t, cmd..id = id);
    final Result res;
    try {
      res = await done.future.timeout(commandTimeout);
    } on TimeoutException {
      _pending.remove(id);
      if (_transport == t) {
        _drop(t, 'command timeout (${cmd.whichKind().name})', retryNow: true);
      }
      throw CommandTimeout();
    }
    if (res.whichOutcome() == Result_Outcome.error) {
      throw CommandError(res.error);
    }
    return res;
  }

  void dispose() {
    _disposed = true;
    _retry?.cancel();
    unawaited(_wakeups?.cancel());
    unawaited(_hides?.cancel());
    final t = _transport;
    if (t != null) {
      _teardown(t);
      t.close();
    }
  }
}
