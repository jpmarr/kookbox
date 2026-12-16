import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/features/display/speaker.dart';
import 'package:kookbox_client/net/backoff.dart';
import 'package:kookbox_client/platform/browser.dart';

import '../support/fakes.dart';

void main() {
  Speaker make(FakeAudio audio) => Speaker(
    roomId: 'main',
    audio: audio,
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
}
