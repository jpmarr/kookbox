import 'dart:async';
import 'dart:typed_data';

import 'browser_stub.dart' if (dart.library.js_interop) 'browser_web.dart';

abstract interface class Transport {
  /// Completes when the socket opens, or with an error if it closes first.
  Future<void> get ready;
  Stream<Uint8List> get frames;
  int? get closeCode;
  String get closeReason;
  void send(Uint8List data);
  void close([int code = 1000, String reason = '']);
}

enum AudioEvent { playing, stalled, paused, ended, error }

class PlaybackBlocked implements Exception {}

const speakerAudioId = 'kookbox-speaker';

const sessionRequestTimeout = Duration(seconds: 10);

abstract interface class AudioOutput {
  /// Throws [PlaybackBlocked] when the autoplay policy refuses playback.
  Future<void> play(String url);
  void stop();
  set volume(double value);

  /// False where only the hardware buttons set the volume, as on iPhones.
  bool get canSetVolume;

  /// Starts and stops [url] silently; call inside a user gesture.
  void prime(String url);

  /// Seconds of the current stream played out, or null without one.
  double? get positionSeconds;
  Stream<AudioEvent> get events;
  void dispose();
}

enum PasskeyFailure { cancelled, alreadyRegistered, unsupported, failed }

class PasskeyException implements Exception {
  const PasskeyException(this.failure);

  final PasskeyFailure failure;

  @override
  String toString() => 'PasskeyException(${failure.name})';
}

class ApiResponse {
  const ApiResponse(this.status, [this.body = const {}]);

  final int status;
  final Map<String, Object?> body;
}

const maxPictureBytes = 10 << 20;

class PickedFile {
  PickedFile(this.name, this.type, this.bytes, {int? size})
    : size = size ?? bytes.length;

  final String name;
  final String type;

  /// Empty when [size] is over [maxPictureBytes].
  final Uint8List bytes;
  final int size;
}

abstract interface class Browser {
  Uri get base;

  /// A coarse name for this device, such as "iPhone", for the device list.
  String get deviceLabel;

  /// The IANA time zones this browser knows, or empty if it can't list them.
  List<String> get timeZones;
  Transport connect(Uri url);

  Future<ApiResponse> api(
    String method,
    String path, [
    Map<String, Object?>? body,
  ]);

  /// Reads a `#key=value` fragment and strips it from the address bar and
  /// history. Returns '' for a malformed value.
  String? takeFragment(String key);

  /// Fires when the URL fragment changes without a page load.
  Stream<void> get fragmentChanges;
  String? readSetting(String key);
  void writeSetting(String key, String? value);

  /// Per-tab storage that survives a reload.
  String? readSession(String key);
  void writeSession(String key, String value);

  bool get passkeysSupported;

  /// Runs `navigator.credentials.create` with the server's JSON options and
  /// returns the credential as WebAuthn JSON. Calls the browser before its
  /// first await so a tap's user activation still counts.
  Future<Map<String, Object?>> createPasskey(Map<String, Object?> options);

  /// As [createPasskey], for `navigator.credentials.get`.
  Future<Map<String, Object?>> getPasskey(Map<String, Object?> options);

  Stream<void> get wakeups;
  Stream<void> get pageHides;
  AudioOutput createAudio({String id = speakerAudioId});

  /// The URL a bundled asset is served from, such as `assets/sounds/pop.wav`.
  String assetUrl(String key);
  void reload();

  /// Leaves the app for [url] in this tab; [replace] drops this page from history.
  void navigate(String url, {bool replace = false});

  /// Whether [origin] answers within a moment, so this device can resolve and trust it.
  Future<bool> reachable(String origin);

  /// Steps the tab's history by [delta] entries, as the browser's back and forward buttons do.
  void historyGo(int delta);

  /// Opens [url] in a new tab with no opener.
  void openExternal(String url);

  /// Calls [onGesture] synchronously inside each click, touch or key press, so
  /// it may start media; returns a function that stops listening.
  void Function() onActivation(void Function() onGesture);

  /// A monotonic clock in milliseconds, comparable with page timestamps.
  double get monotonicMs;

  /// Enters full screen, or leaves it; only from a user gesture.
  void toggleFullscreen();

  /// Opens the system picker for one image, asking phones for the camera when
  /// [camera] is set. Null if cancelled. Call from a user gesture.
  Future<PickedFile?> pickImage({bool camera = false});

  /// Files dropped on or pasted into the page while listened to.
  Stream<PickedFile> get fileDrops;

  /// Whether files are being dragged over the page, while listened to.
  Stream<bool> get fileDragging;
}

Browser createBrowser() => createPlatformBrowser();
