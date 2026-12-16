import 'dart:async';
import 'dart:typed_data';

import 'package:fixnum/fixnum.dart';
import 'package:kookbox_client/platform/browser.dart';
import 'package:kookbox_client/protocol/protocol.dart';

class FakeTransport implements Transport {
  final _ready = Completer<void>();
  final _frames = StreamController<Uint8List>();
  final sent = <Command>[];
  bool closed = false;

  @override
  int? closeCode;

  @override
  Future<void> get ready => _ready.future;

  @override
  Stream<Uint8List> get frames => _frames.stream;

  @override
  void send(Uint8List data) => sent.add(Envelope.fromBuffer(data).command);

  @override
  void close([int code = 1000]) {
    if (closed) return;
    closed = true;
    closeCode ??= code;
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
  int stops = 0;
  Object? refuse;

  @override
  Stream<AudioEvent> get events => _events.stream;

  @override
  Future<void> play(String url) async {
    played.add(url);
    if (refuse != null) throw refuse!;
  }

  @override
  void stop() => stops++;

  void emit(AudioEvent e) => _events.add(e);

  @override
  void dispose() {}
}

class FakeBrowser implements Browser {
  FakeBrowser({this.devStatus = 200});

  int devStatus;
  final settings = <String, String>{};
  final transports = <FakeTransport>[];
  final audio = FakeAudio();
  final wakeupController = StreamController<void>.broadcast();
  final posted = <String>[];
  int reloads = 0;

  @override
  Uri get base => Uri.parse('http://kookbox.test:8080/room/main');

  @override
  FakeTransport connect(Uri url) {
    final t = FakeTransport();
    transports.add(t);
    return t;
  }

  @override
  Future<int> postDevSession(String name) async {
    posted.add(name);
    return devStatus;
  }

  @override
  Future<void> deleteDevSession() async {}

  @override
  String? readSetting(String key) => settings[key];

  @override
  void writeSetting(String key, String? value) =>
      value == null ? settings.remove(key) : settings[key] = value;

  @override
  Stream<void> get wakeups => wakeupController.stream;

  @override
  AudioOutput createAudio() => audio;

  @override
  void reload() => reloads++;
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
