import 'dart:async';
import 'dart:typed_data';

import 'browser_stub.dart' if (dart.library.js_interop) 'browser_web.dart';

abstract interface class Transport {
  /// Completes when the socket opens, or with an error if it closes first.
  Future<void> get ready;
  Stream<Uint8List> get frames;
  int? get closeCode;
  void send(Uint8List data);
  void close([int code = 1000]);
}

enum AudioEvent { playing, stalled, ended, error }

class PlaybackBlocked implements Exception {}

const sessionRequestTimeout = Duration(seconds: 10);

abstract interface class AudioOutput {
  /// Throws [PlaybackBlocked] when the autoplay policy refuses playback.
  Future<void> play(String url);
  void stop();
  Stream<AudioEvent> get events;
  void dispose();
}

class ApiResponse {
  const ApiResponse(this.status, [this.body = const {}]);

  final int status;
  final Map<String, Object?> body;
}

abstract interface class Browser {
  Uri get base;
  Transport connect(Uri url);

  /// Calls a same-origin JSON endpoint with the session cookie.
  Future<ApiResponse> api(
    String method,
    String path, [
    Map<String, Object?>? body,
  ]);

  /// Returns the invite token in the URL fragment (`#t=…`) and removes it from the address bar and history.
  String? takeJoinToken();
  String? readSetting(String key);
  void writeSetting(String key, String? value);

  Stream<void> get wakeups;
  AudioOutput createAudio();
  void reload();
}

Browser createBrowser() => createPlatformBrowser();
