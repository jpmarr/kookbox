import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:fixnum/fixnum.dart';
import 'package:kookbox_client/platform/browser.dart';
import 'package:kookbox_client/protocol/protocol.dart';

class FixedRandom implements Random {
  @override
  int nextInt(int max) => max - 1;
  @override
  bool nextBool() => true;
  @override
  double nextDouble() => 1;
}

class FakeTransport implements Transport {
  final _ready = Completer<void>();
  final _frames = StreamController<Uint8List>();
  final sent = <Command>[];
  bool closed = false;

  @override
  int? closeCode;

  @override
  String closeReason = '';

  @override
  Future<void> get ready => _ready.future;

  @override
  Stream<Uint8List> get frames => _frames.stream;

  Result? Function(Command)? answer = (c) => c.hasListTags()
      ? Result(listTags: ListTagsResult())
      : c.hasListSavedThemes()
      ? Result(listSavedThemes: ListSavedThemesResult())
      : c.hasPing()
      ? Result(ping: PingResult())
      : null;

  @override
  void send(Uint8List data) {
    final c = Envelope.fromBuffer(data).command;
    sent.add(c);
    if (answer?.call(c) case final r?) {
      scheduleMicrotask(() {
        if (!closed) pushResult(r..commandId = c.id);
      });
    }
  }

  @override
  void close([int code = 1000, String reason = '']) {
    if (closed) return;
    closed = true;
    closeCode ??= code;
    if (closeReason.isEmpty) closeReason = reason;
    _frames.close();
  }

  void open() => _ready.complete();

  void push(Envelope env) => _frames.add(env.writeToBuffer());

  void pushResult(Result r) =>
      push(Envelope(protocol: protocolVersion, result: r));

  void pushEvent(Event e) =>
      push(Envelope(protocol: protocolVersion, event: e));

  void serverClose(int code) {
    if (!_ready.isCompleted) _ready.completeError(StateError('closed'));
    closeCode = code;
    close(code);
  }
}

class FakeAudio implements AudioOutput {
  final _events = StreamController<AudioEvent>.broadcast(sync: true);
  final played = <String>[];
  final volumes = <double>[];
  int stops = 0;
  bool disposed = false;
  Object? refuse;
  @override
  double? positionSeconds;

  @override
  Stream<AudioEvent> get events => _events.stream;

  @override
  Future<void> play(String url) async {
    played.add(url);
    if (refuse != null) throw refuse!;
  }

  @override
  void stop() => stops++;

  @override
  set volume(double value) => volumes.add(value);

  @override
  bool canSetVolume = true;

  final primed = <String>[];
  @override
  void prime(String url) => primed.add(url);

  void emit(AudioEvent e) => _events.add(e);

  @override
  void dispose() => disposed = true;
}

class FakeBrowser implements Browser {
  FakeBrowser({this.name, this.devAuth = true});

  String? name;
  bool devAuth;
  int devStatus = 200;
  ApiResponse joinResponse = const ApiResponse(200, {'room': 'main'});
  int? meFailure;
  int signOutStatus = 204;
  Map<String, Object?>? lastJoin;
  String? joinToken;
  String? pairCode;
  String? avatar;
  String? displayRoom;
  List<Map<String, Object?>>? rooms;
  List<String> pending = [];
  bool? canHandoff = true;
  bool serverOwner = false;
  String? userId;
  final handlers = <String, ApiResponse Function(Map<String, Object?>? body)>{};
  final bodies = <String, List<Map<String, Object?>?>>{};
  final gates = <String, Completer<void>>{};
  final calls = <String>[];
  final settings = <String, String>{};
  final session = <String, String>{};
  final transports = <FakeTransport>[];
  final audio = FakeAudio();
  final otherAudio = <String, FakeAudio>{};
  final wakeupController = StreamController<void>.broadcast();
  final posted = <String>[];
  int reloads = 0;
  ApiResponse anchorReply = const ApiResponse(200, {
    'firstFrameStreamPosMs': 0,
    'epoch': 0,
  });
  bool passkeys = false;
  @override
  bool passkeysSupported = true;
  PasskeyException? passkeyError;
  final passkeyOptions = <Map<String, Object?>>[];

  @override
  Future<Map<String, Object?>> createPasskey(
    Map<String, Object?> options,
  ) async {
    passkeyOptions.add(options);
    if (passkeyError case final e?) throw e;
    return {'id': 'cred', 'made': true};
  }

  @override
  Future<Map<String, Object?>> getPasskey(Map<String, Object?> options) async {
    passkeyOptions.add(options);
    if (passkeyError case final e?) throw e;
    return {'id': 'cred', 'used': true};
  }

  @override
  Uri get base => page;

  @override
  String get deviceLabel => 'Test';

  @override
  List<String> timeZones = const ['Europe/London', 'America/New_York'];

  void on(
    String route,
    ApiResponse Function(Map<String, Object?>? body) handler,
  ) => handlers[route] = handler;

  int count(String route) => calls.where((c) => c == route).length;

  void member(
    String room,
    List<String> permissions, {
    bool canGrantListener = true,
  }) => rooms = [
    ...?rooms?.where((r) => r['slug'] != room),
    {
      'slug': room,
      'name': room,
      'role': 'listener',
      'permissions': permissions,
      'canGrantListener': canGrantListener,
    },
  ];

  @override
  FakeTransport connect(Uri url) {
    final t = FakeTransport();
    transports.add(t);
    return t;
  }

  @override
  Future<ApiResponse> api(
    String method,
    String path, [
    Map<String, Object?>? body,
  ]) async {
    final route = '$method $path';
    calls.add(route);
    (bodies[route] ??= []).add(body);
    if (gates[route] case final gate?) await gate.future;
    if (handlers[route] case final handler?) return handler(body);
    if (method == 'GET' && path.contains('/stream/anchor?')) return anchorReply;
    switch (route) {
      case 'GET /api/me':
        if (meFailure case final status?) return ApiResponse(status);
        final n = name;
        if (n == null) {
          return ApiResponse(401, {'devAuth': devAuth, 'passkeys': passkeys});
        }
        return ApiResponse(200, {
          'userId': userId ?? 'u_$n',
          'name': n,
          'avatar': avatar,
          'devAuth': devAuth,
          'display': displayRoom == null ? null : {'room': displayRoom},
          'rooms': ?rooms,
          'pending': pending,
          'canHandoff': ?canHandoff,
          'passkeys': passkeys,
          'serverOwner': serverOwner,
        });
      case 'POST /api/dev/session':
        posted.add(body!['name']! as String);
        if (devStatus == 200) name = body['name']! as String;
        return ApiResponse(devStatus);
      case 'POST /api/join':
        posted.add('join:${body!['token']}:${body['name']}');
        lastJoin = body;
        if (joinResponse.status != 200) return joinResponse;
        name ??= body['name']! as String;
        avatar ??= body['avatar'] as String?;
        if (joinResponse.body['pending'] == true) {
          pending = [joinResponse.body['room']! as String];
        }
        return ApiResponse(200, {
          ...joinResponse.body,
          'userId': 'u_$name',
          'name': name,
          'avatar': avatar,
        });
      case 'POST /api/join/preview':
        return const ApiResponse(200, {});
      case 'DELETE /api/session':
        if (signOutStatus != 204) return ApiResponse(signOutStatus);
        name = null;
        return const ApiResponse(204);
    }
    return const ApiResponse(404);
  }

  @override
  String? takeFragment(String key) {
    switch (key) {
      case 't':
        final t = joinToken;
        joinToken = null;
        return t;
      case 'c':
        final c = pairCode;
        pairCode = null;
        return c;
    }
    return null;
  }

  bool storageFails = false;

  @override
  String? readSetting(String key) {
    if (storageFails) throw StateError('storage unavailable');
    return settings[key];
  }

  @override
  void writeSetting(String key, String? value) {
    if (storageFails) throw StateError('storage unavailable');
    value == null ? settings.remove(key) : settings[key] = value;
  }

  @override
  String? readSession(String key) => session[key];

  @override
  void writeSession(String key, String value) => session[key] = value;

  @override
  Stream<void> get wakeups => wakeupController.stream;

  final pageHideController = StreamController<void>.broadcast(sync: true);

  @override
  Stream<void> get pageHides => pageHideController.stream;

  final fragmentController = StreamController<void>.broadcast(sync: true);

  @override
  Stream<void> get fragmentChanges => fragmentController.stream;

  void arriveFragment({String? t, String? c}) {
    joinToken = t;
    pairCode = c;
    fragmentController.add(null);
  }

  @override
  AudioOutput createAudio({String id = speakerAudioId}) =>
      id == speakerAudioId ? audio : otherAudio[id] = FakeAudio();

  @override
  String assetUrl(String key) => 'assets/$key';

  @override
  void reload() => reloads++;

  final navigations = <String>[];
  final opened = <String>[];

  @override
  void navigate(String url, {bool replace = false}) {
    navigations.add(url);
    if (replace) replacedHistory = true;
  }

  bool replacedHistory = false;

  final reachableOrigins = <String>{};
  Uri page = Uri.parse('http://localhost:8080/room/main');

  @override
  Future<bool> reachable(String origin) async =>
      reachableOrigins.contains(origin);

  final historySteps = <int>[];

  @override
  void historyGo(int delta) => historySteps.add(delta);

  @override
  void openExternal(String url) => opened.add(url);

  final gestures = <void Function()>[];

  void gesture() {
    for (final g in List.of(gestures)) {
      g();
    }
  }

  @override
  void Function() onActivation(void Function() onGesture) {
    gestures.add(onGesture);
    return () => gestures.remove(onGesture);
  }

  @override
  double monotonicMs = 0;

  int fullscreenToggles = 0;

  @override
  void toggleFullscreen() => fullscreenToggles++;

  PickedFile? nextPick;
  final picks = <bool>[];

  @override
  Future<PickedFile?> pickImage({bool camera = false}) async {
    picks.add(camera);
    return nextPick;
  }

  final drops = StreamController<PickedFile>.broadcast();
  final dragging = StreamController<bool>.broadcast();

  @override
  Stream<PickedFile> get fileDrops => drops.stream;

  @override
  Stream<bool> get fileDragging => dragging.stream;
}

QueueEntry entry(String id, {String title = '', String by = ''}) => QueueEntry(
  id: id,
  track: Track(
    ref: TrackRef(source: 'local', id: id),
    title: title.isEmpty ? 'Song $id' : title,
    artist: 'Artist',
  ),
  requestedByUserId: by.isEmpty ? null : by,
);

Event snapshotEvent(
  String room,
  int seq, {
  String epoch = 'e1',
  QueueEntry? now,
  List<QueueEntry> queue = const [],
}) => Event(
  roomId: room,
  seq: Int64(seq),
  snapshot: Snapshot(epoch: epoch, nowPlaying: now, queue: queue),
);

Event queueEvent(String room, int seq, List<QueueOp> ops) => Event(
  roomId: room,
  seq: Int64(seq),
  queueChanged: QueueChanged(ops: ops),
);

QueueOp insertOp(int index, QueueEntry e) => QueueOp(
  insert: QueueInsert(index: index, entry: e),
);
QueueOp removeOp(String id) => QueueOp(remove: QueueRemove(entryId: id));
QueueOp moveOp(String id, int to) => QueueOp(
  move: QueueMove(entryId: id, toIndex: to),
);
QueueOp updateOp(QueueEntry e) => QueueOp(update: QueueUpdate(entry: e));
