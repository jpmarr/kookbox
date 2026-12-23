import 'dart:async';

import '../../platform/browser.dart';

class VisualBrowser implements Browser {
  VisualBrowser(this._real);

  final Browser _real;

  static const joinUrl = 'https://kookbox.example/join#j=VISUAL';

  @override
  Future<ApiResponse> api(
    String method,
    String path, [
    Map<String, Object?>? body,
  ]) async {
    if (path.endsWith('/join-code')) {
      return const ApiResponse(200, {'mode': 'frozen', 'url': joinUrl});
    }
    return const ApiResponse(404);
  }

  @override
  Uri get base => _real.base;

  @override
  String get deviceLabel => 'visual';

  @override
  List<String> get timeZones => _real.timeZones;

  @override
  Transport connect(Uri url) => throw UnsupportedError('no sockets');

  @override
  String? takeFragment(String key) => null;

  @override
  Stream<void> get fragmentChanges => const Stream.empty();

  @override
  String? readSetting(String key) => null;

  @override
  void writeSetting(String key, String? value) {}

  @override
  String? readSession(String key) => null;

  @override
  void writeSession(String key, String value) {}

  @override
  bool get passkeysSupported => false;

  @override
  Future<Map<String, Object?>> createPasskey(Map<String, Object?> options) =>
      throw const PasskeyException(PasskeyFailure.unsupported);

  @override
  Future<Map<String, Object?>> getPasskey(Map<String, Object?> options) =>
      throw const PasskeyException(PasskeyFailure.unsupported);

  @override
  Stream<void> get wakeups => const Stream.empty();

  @override
  Stream<void> get pageHides => const Stream.empty();

  @override
  AudioOutput createAudio({String id = speakerAudioId}) => _SilentAudio();

  @override
  String assetUrl(String key) => key;

  @override
  void reload() {}

  @override
  void navigate(String url, {bool replace = false}) {}

  @override
  Future<bool> reachable(String origin) async => false;

  @override
  void historyGo(int delta) {}

  @override
  void openExternal(String url) {}

  @override
  void Function() onActivation(void Function() onGesture) => () {};

  @override
  double get monotonicMs => 0;

  @override
  void toggleFullscreen() {}

  @override
  Future<PickedFile?> pickImage({bool camera = false}) async => null;

  @override
  Stream<PickedFile> get fileDrops => const Stream.empty();

  @override
  Stream<bool> get fileDragging => const Stream.empty();
}

class _SilentAudio implements AudioOutput {
  @override
  Future<void> play(String url) async {}

  @override
  set volume(double value) {}

  @override
  bool get canSetVolume => true;

  @override
  void prime(String url) {}

  @override
  void stop() {}

  @override
  double? get positionSeconds => null;

  @override
  Stream<AudioEvent> get events => const Stream.empty();

  @override
  void dispose() {}
}
