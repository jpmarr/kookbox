import 'dart:async';
import 'dart:typed_data';

import 'browser_stub.dart' if (dart.library.js_interop) 'browser_web.dart';

/// A WebSocket. [frames] closes when the socket does; [closeCode] is then set.
abstract interface class Transport {
  /// Completes when the socket opens, or with an error if it closes first.
  Future<void> get ready;
  Stream<Uint8List> get frames;
  int? get closeCode;
  void send(Uint8List data);
  void close([int code = 1000]);
}

enum AudioEvent { playing, stalled, ended, error }

/// One `<audio>` element.
abstract interface class AudioOutput {
  /// Throws when the browser refuses to start playback (autoplay policy).
  Future<void> play(String url);
  void stop();
  Stream<AudioEvent> get events;
  void dispose();
}

/// Everything the app needs from the browser, so the rest is testable on the VM.
abstract interface class Browser {
  Uri get base;
  Transport connect(Uri url);

  /// POST /api/dev/session; returns the HTTP status, or throws on network failure.
  Future<int> postDevSession(String name);
  Future<void> deleteDevSession();
  String? readSetting(String key);
  void writeSetting(String key, String? value);

  /// Fires when the network comes back or the page becomes visible.
  Stream<void> get wakeups;
  AudioOutput createAudio();
  void reload();
}

Browser createBrowser() => createPlatformBrowser();
