import 'dart:async';
import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/features/display/speaker.dart';
import 'package:kookbox_client/net/backoff.dart';
import 'package:kookbox_client/platform/browser.dart';

import '../support/fakes.dart';

class FakeAnchors {
  final paths = <String>[];
  ApiResponse Function(String sid) reply = (_) => anchor(0);
  Completer<void>? gate;

  Future<ApiResponse> fetch(String path) async {
    paths.add(path);
    final sid = Uri.parse(path).queryParameters['sid']!;
    if (gate case final g?) await g.future;
    return reply(sid);
  }
}

ApiResponse anchor(int first, {int epoch = 0, int? live, int? liveEpoch}) =>
    ApiResponse(200, {
      'firstFrameStreamPosMs': first,
      'epoch': epoch,
      'liveStreamPosMs': ?live,
      'liveEpoch': ?liveEpoch,
    });

void main() {
  late FakeAnchors anchors;
  setUp(() => anchors = FakeAnchors());

  Speaker make(FakeAudio audio) => Speaker(
    roomId: 'main',
    audio: audio,
    fetch: anchors.fetch,
    backoff: Backoff(random: Random(0)),
    random: Random(0),
  );

  test('plays the room stream with a fresh sid', () {
    fakeAsync((async) {
      final audio = FakeAudio();
      final s = make(audio)..start();
      async.flushMicrotasks();
      expect(s.value, SpeakerStatus.connecting);
      expect(audio.played.single, startsWith('/rooms/main/stream.mp3?sid='));
      audio.emit(AudioEvent.playing);
      expect(s.value, SpeakerStatus.playing);
    });
  });

  test('a local speaker plays the full-level stream at its own level', () {
    fakeAsync((async) {
      final audio = FakeAudio();
      final s = Speaker(
        roomId: 'main',
        audio: audio,
        fetch: anchors.fetch,
        local: true,
        level: 50,
      )..start();
      async.flushMicrotasks();
      expect(audio.played.single, endsWith('&level=full'));
      expect(audio.volumes, [.25]);
      s.setLevel(100);
      expect(audio.volumes.last, 1);
      s.dispose();

      final roomAudio = FakeAudio();
      make(roomAudio).start();
      expect(roomAudio.played.single, isNot(contains('level')));
      expect(roomAudio.volumes, isEmpty);
    });
  });

  test('reconnects with a new sid when the stream ends or errors', () {
    fakeAsync((async) {
      final audio = FakeAudio();
      final s = make(audio)..start();
      async.flushMicrotasks();
      audio.emit(AudioEvent.playing);
      audio.emit(AudioEvent.error);
      expect(s.value, SpeakerStatus.retrying);
      audio.emit(AudioEvent.error);
      async.elapse(const Duration(seconds: 1));
      expect(audio.played, hasLength(2));
      expect(audio.played[0], isNot(audio.played[1]));
      audio.emit(AudioEvent.playing);
      audio.emit(AudioEvent.ended);
      async.elapse(const Duration(seconds: 1));
      expect(audio.played, hasLength(3));
    });
  });

  test('an outside pause reconnects a speaker', () {
    fakeAsync((async) {
      final audio = FakeAudio();
      make(audio).start();
      async.flushMicrotasks();
      audio.emit(AudioEvent.playing);
      audio.emit(AudioEvent.paused);
      async.elapse(const Duration(seconds: 1));
      expect(audio.played, hasLength(2));
    });
  });

  test('a stall longer than the limit reconnects; a short one does not', () {
    fakeAsync((async) {
      final audio = FakeAudio();
      final s = make(audio)..start();
      async.flushMicrotasks();
      audio.emit(AudioEvent.playing);
      audio.emit(AudioEvent.stalled);
      async.elapse(const Duration(seconds: 2));
      audio.emit(AudioEvent.playing);
      async.elapse(const Duration(seconds: 10));
      expect(audio.played, hasLength(1));
      audio.emit(AudioEvent.stalled);
      async.elapse(const Duration(seconds: 5));
      expect(s.value, SpeakerStatus.retrying);
      async.elapse(const Duration(seconds: 1));
      expect(audio.played, hasLength(2));
    });
  });

  test('a refused play() asks for a tap; stop is final', () {
    fakeAsync((async) {
      final audio = FakeAudio()..refuse = PlaybackBlocked();
      final s = make(audio)..start();
      async.flushMicrotasks();
      expect(s.value, SpeakerStatus.blocked);
      audio.refuse = null;
      s.start();
      async.flushMicrotasks();
      audio.emit(AudioEvent.playing);
      s.stop();
      expect(s.value, SpeakerStatus.off);
      audio.emit(AudioEvent.error);
      async.elapse(const Duration(minutes: 1));
      expect(audio.played, hasLength(2));
    });
  });

  test('other play() failures reconnect without a tap', () {
    fakeAsync((async) {
      final audio = FakeAudio()..refuse = StateError('network');
      final s = make(audio)..start();
      async.flushMicrotasks();
      expect(s.value, SpeakerStatus.retrying);
      audio.refuse = null;
      async.elapse(const Duration(seconds: 1));
      expect(audio.played, hasLength(2));
    });
  });

  test('dispose during a pending play() is quiet', () {
    fakeAsync((async) {
      final audio = FakeAudio()..refuse = PlaybackBlocked();
      final s = make(audio)..start();
      s.dispose();
      async.flushMicrotasks();
      async.elapse(const Duration(minutes: 1));
      expect(audio.played, hasLength(1));
    });
  });

  test('anchors after playing and reports the heard position', () {
    fakeAsync((async) {
      final audio = FakeAudio()..positionSeconds = 2.5;
      anchors.reply = (_) => anchor(-40);
      final s = make(audio)..start();
      async.flushMicrotasks();
      expect(s.heardPosMs(), isNull);
      audio.emit(AudioEvent.playing);
      async.flushMicrotasks();
      expect(anchors.paths.single, '/rooms/main/stream/anchor?sid=${s.sid}');
      expect(s.anchored.value, isTrue);
      expect(s.heardPosMs(), 2460);
      audio.emit(AudioEvent.playing);
      async.flushMicrotasks();
      expect(anchors.paths, hasLength(1));
      audio.emit(AudioEvent.error);
      expect(s.anchored.value, isFalse);
      expect(s.heardPosMs(), isNull);
    });
  });

  test('retries a missing anchor without interrupting playback', () {
    fakeAsync((async) {
      final audio = FakeAudio()..positionSeconds = 0;
      var calls = 0;
      anchors.reply = (_) => ++calls < 3 ? const ApiResponse(404) : anchor(5);
      final s = make(audio)..start();
      async.flushMicrotasks();
      audio.emit(AudioEvent.playing);
      async.elapse(const Duration(seconds: 1));
      expect(s.heardPosMs(), 5);

      anchors.reply = (_) => const ApiResponse(503);
      audio.emit(AudioEvent.error);
      async.elapse(const Duration(seconds: 1));
      audio.emit(AudioEvent.playing);
      final before = anchors.paths.length;
      async.elapse(const Duration(minutes: 2));
      expect(s.value, SpeakerStatus.playing);
      expect(audio.played, hasLength(2));
      expect(anchors.paths.length - before, lessThan(15));
      expect(s.heardPosMs(), isNull);
    });
  });

  test('a late anchor for an old sid is ignored', () {
    fakeAsync((async) {
      final audio = FakeAudio()..positionSeconds = 0;
      anchors
        ..gate = Completer<void>()
        ..reply = (sid) => anchor(sid.hashCode);
      final s = make(audio)..start();
      async.flushMicrotasks();
      audio.emit(AudioEvent.playing);
      async.flushMicrotasks();
      final old = s.sid;
      s.stop();
      anchors.gate!.complete();
      async.flushMicrotasks();
      expect(s.anchored.value, isFalse);

      anchors.gate = null;
      s.start();
      async.flushMicrotasks();
      expect(s.sid, isNot(old));
      audio.emit(AudioEvent.playing);
      async.flushMicrotasks();
      expect(s.heardPosMs(), s.sid.hashCode);
      s.dispose();
      async.elapse(const Duration(minutes: 5));
    });
  });

  test('drifting too far behind live or a new epoch reconnects', () {
    fakeAsync((async) {
      final audio = FakeAudio()..positionSeconds = 10;
      anchors.reply = (_) => anchor(0, live: 13000);
      final s = make(audio)..start();
      async.flushMicrotasks();
      audio.emit(AudioEvent.playing);
      async.elapse(const Duration(seconds: 31));
      expect(audio.played, hasLength(1));

      anchors.reply = (_) => anchor(0, live: 14500);
      async.elapse(const Duration(seconds: 30));
      expect(audio.played, hasLength(2));

      audio.emit(AudioEvent.playing);
      anchors.reply = (_) => anchor(0, live: 10000);
      async.elapse(const Duration(seconds: 31));
      expect(audio.played, hasLength(2));
      anchors.reply = (_) => anchor(0, live: 10000, liveEpoch: 1);
      async.elapse(const Duration(seconds: 31));
      expect(audio.played, hasLength(3));
      expect(s.value, isNot(SpeakerStatus.playing));
    });
  });

  test('a gesture starts a blocked speaker once; wake retries at once', () {
    fakeAsync((async) {
      final audio = FakeAudio()..refuse = PlaybackBlocked();
      final s = make(audio)..start();
      async.flushMicrotasks();
      expect(s.value, SpeakerStatus.blocked);
      s.wake();
      expect(audio.played, hasLength(1));
      audio.refuse = null;
      s
        ..startFromGesture()
        ..startFromGesture();
      async.flushMicrotasks();
      expect(audio.played, hasLength(2));

      audio.emit(AudioEvent.error);
      expect(s.value, SpeakerStatus.retrying);
      s.wake();
      async.flushMicrotasks();
      expect(audio.played, hasLength(3));
      expect(s.value, SpeakerStatus.connecting);
    });
  });

  test('a vanished anchor during a drift check reconnects', () {
    fakeAsync((async) {
      final audio = FakeAudio()..positionSeconds = 1;
      final s = make(audio)..start();
      async.flushMicrotasks();
      audio.emit(AudioEvent.playing);
      async.flushMicrotasks();
      anchors.reply = (_) => const ApiResponse(503);
      async.elapse(const Duration(seconds: 31));
      expect(s.value, SpeakerStatus.playing);
      anchors.reply = (_) => const ApiResponse(404);
      async.elapse(const Duration(seconds: 30));
      expect(audio.played, hasLength(2));
    });
  });
}
