import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';
import 'dart:ui_web' as ui_web;

import 'package:web/web.dart' as web;

import 'browser.dart';
import 'passkeys_web.dart' as passkeys;

Browser createPlatformBrowser() => _WebBrowser();

@JS('Intl.supportedValuesOf')
external JSArray<JSString> _supportedValuesOf(JSString key);

class _WebBrowser implements Browser {
  @override
  Uri get base => Uri.base;

  @override
  String get deviceLabel {
    final ua = web.window.navigator.userAgent;
    for (final (needle, label) in [
      ('iPhone', 'iPhone'),
      ('iPad', 'iPad'),
      ('Android', 'Android'),
      ('CrOS', 'Chromebook'),
      ('Mac OS', 'Mac'),
      ('Windows', 'Windows'),
      ('Linux', 'Linux'),
    ]) {
      if (ua.contains(needle)) return label;
    }
    return 'Browser';
  }

  @override
  List<String> get timeZones {
    try {
      return [
        for (final z in _supportedValuesOf('timeZone'.toJS).toDart) z.toDart,
      ];
    } catch (_) {
      return const [];
    }
  }

  @override
  Transport connect(Uri url) => _WebTransport(url);

  // Aborting, not just ceasing to wait, stops a late response setting the cookie.
  @override
  Future<ApiResponse> api(
    String method,
    String path, [
    Map<String, Object?>? body,
  ]) async {
    final abort = web.AbortController();
    final timer = Timer(sessionRequestTimeout, () => abort.abort());
    final init = web.RequestInit(
      method: method,
      credentials: 'same-origin',
      signal: abort.signal,
    );
    if (body != null) {
      init
        ..headers = (web.Headers()..append('Content-Type', 'application/json'))
        ..body = jsonEncode(body).toJS;
    }
    try {
      final res = await web.window.fetch(path.toJS, init).toDart;
      final text = (await res.text().toDart).toDart;
      Map<String, Object?> decoded = const {};
      if (text.isNotEmpty) {
        try {
          final v = jsonDecode(text);
          if (v is Map<String, Object?>) decoded = v;
        } on FormatException {
          decoded = const {};
        }
      }
      return ApiResponse(res.status, decoded);
    } finally {
      timer.cancel();
    }
  }

  @override
  String? takeFragment(String key) {
    final hash = web.window.location.hash;
    final prefix = '#$key=';
    if (!hash.startsWith(prefix)) return null;
    final loc = web.window.location;
    web.window.history.replaceState(null, '', '${loc.pathname}${loc.search}');
    final token = hash.substring(prefix.length);
    return RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(token) ? token : '';
  }

  @override
  String? readSession(String key) => web.window.sessionStorage.getItem(key);

  @override
  void writeSession(String key, String value) =>
      web.window.sessionStorage.setItem(key, value);

  @override
  String? readSetting(String key) => web.window.localStorage.getItem(key);

  @override
  void writeSetting(String key, String? value) {
    if (value == null) {
      web.window.localStorage.removeItem(key);
    } else {
      web.window.localStorage.setItem(key, value);
    }
  }

  @override
  Stream<void> get fragmentChanges {
    late final StreamController<void> controller;
    final changed = ((web.Event _) => controller.add(null)).toJS;
    controller = StreamController<void>.broadcast(
      onListen: () {
        web.window.addEventListener('hashchange', changed);
        web.window.addEventListener('popstate', changed);
      },
      onCancel: () {
        web.window.removeEventListener('hashchange', changed);
        web.window.removeEventListener('popstate', changed);
      },
    );
    return controller.stream;
  }

  @override
  Stream<void> get wakeups {
    late final StreamController<void> controller;
    final online = ((web.Event _) => controller.add(null)).toJS;
    final visible = ((web.Event _) {
      if (web.document.visibilityState == 'visible') controller.add(null);
    }).toJS;
    controller = StreamController<void>.broadcast(
      onListen: () {
        web.window.addEventListener('online', online);
        web.window.addEventListener('pageshow', online);
        web.document.addEventListener('visibilitychange', visible);
      },
      onCancel: () {
        web.window.removeEventListener('online', online);
        web.window.removeEventListener('pageshow', online);
        web.document.removeEventListener('visibilitychange', visible);
      },
    );
    return controller.stream;
  }

  @override
  Stream<void> get pageHides {
    late final StreamController<void> controller;
    final hidden = ((web.Event _) => controller.add(null)).toJS;
    controller = StreamController<void>.broadcast(
      sync: true,
      onListen: () => web.window.addEventListener('pagehide', hidden),
      onCancel: () => web.window.removeEventListener('pagehide', hidden),
    );
    return controller.stream;
  }

  @override
  bool get passkeysSupported => passkeys.passkeysSupported();

  @override
  Future<Map<String, Object?>> createPasskey(Map<String, Object?> options) =>
      passkeys.createPasskey(options);

  @override
  Future<Map<String, Object?>> getPasskey(Map<String, Object?> options) =>
      passkeys.getPasskey(options);

  @override
  AudioOutput createAudio({String id = speakerAudioId}) => _WebAudio(id);

  @override
  String assetUrl(String key) => ui_web.assetManager.getAssetUrl(key);

  @override
  void reload() => web.window.location.reload();

  @override
  void navigate(String url, {bool replace = false}) => replace
      ? web.window.location.replace(url)
      : web.window.location.assign(url);

  @override
  Future<bool> reachable(String origin) async {
    final abort = web.AbortController();
    final timer = Timer(
      const Duration(milliseconds: 1500),
      () => abort.abort(),
    );
    try {
      await web.window
          .fetch(
            '$origin/healthz'.toJS,
            web.RequestInit(
              mode: 'no-cors',
              cache: 'no-store',
              credentials: 'omit',
              signal: abort.signal,
            ),
          )
          .toDart;
      return true;
    } catch (_) {
      return false;
    } finally {
      timer.cancel();
    }
  }

  @override
  void historyGo(int delta) => web.window.history.go(delta);

  @override
  void openExternal(String url) =>
      web.window.open(url, '_blank', 'noopener,noreferrer');

  @override
  void Function() onActivation(void Function() onGesture) {
    final handler = ((web.Event _) => onGesture()).toJS;
    const types = ['click', 'touchend', 'keydown'];
    for (final t in types) {
      web.document.addEventListener(t, handler, true.toJS);
    }
    return () {
      for (final t in types) {
        web.document.removeEventListener(t, handler, true.toJS);
      }
    };
  }

  @override
  double get monotonicMs => web.window.performance.now();

  @override
  void toggleFullscreen() {
    final doc = web.document;
    if (doc.fullscreenElement != null) {
      doc.exitFullscreen();
    } else {
      doc.documentElement?.requestFullscreen();
    }
  }

  @override
  Future<PickedFile?> pickImage({bool camera = false}) {
    final done = Completer<PickedFile?>();
    final input = web.HTMLInputElement()
      ..type = 'file'
      ..accept = 'image/*'
      ..style.display = 'none';
    if (camera) input.setAttribute('capture', 'user');
    void finish(web.File? file) {
      input.remove();
      if (done.isCompleted) return;
      done.complete(file == null ? null : _read(file));
    }

    input
      ..addEventListener(
        'change',
        ((web.Event _) => finish(input.files?.item(0))).toJS,
      )
      ..addEventListener('cancel', ((web.Event _) => finish(null)).toJS);
    web.document.body?.append(input);
    input.click();
    return done.future;
  }

  @override
  Stream<PickedFile> get fileDrops {
    late final StreamController<PickedFile> controller;
    void emit(web.FileList? files) {
      final f = files?.item(0);
      if (f != null) {
        _read(f).then(controller.add, onError: controller.addError);
      }
    }

    final over = ((web.DragEvent e) {
      if (_hasFiles(e)) e.preventDefault();
    }).toJS;
    final drop = ((web.DragEvent e) {
      if (!_hasFiles(e)) return;
      e.preventDefault();
      emit(e.dataTransfer?.files);
    }).toJS;
    final paste = ((web.ClipboardEvent e) {
      final files = e.clipboardData?.files;
      if (files == null || files.length == 0) return;
      e.preventDefault();
      emit(files);
    }).toJS;
    controller = StreamController<PickedFile>.broadcast(
      onListen: () {
        web.document
          ..addEventListener('dragover', over)
          ..addEventListener('drop', drop)
          ..addEventListener('paste', paste);
      },
      onCancel: () {
        web.document
          ..removeEventListener('dragover', over)
          ..removeEventListener('drop', drop)
          ..removeEventListener('paste', paste);
      },
    );
    return controller.stream;
  }

  @override
  Stream<bool> get fileDragging {
    late final StreamController<bool> controller;
    final enter = ((web.DragEvent e) {
      if (_hasFiles(e)) controller.add(true);
    }).toJS;
    final leave = ((web.DragEvent e) {
      if (e.relatedTarget == null) controller.add(false);
    }).toJS;
    final end = ((web.Event _) => controller.add(false)).toJS;
    controller = StreamController<bool>.broadcast(
      onListen: () {
        web.document
          ..addEventListener('dragenter', enter)
          ..addEventListener('dragleave', leave)
          ..addEventListener('drop', end);
      },
      onCancel: () {
        web.document
          ..removeEventListener('dragenter', enter)
          ..removeEventListener('dragleave', leave)
          ..removeEventListener('drop', end);
      },
    );
    return controller.stream;
  }
}

bool _hasFiles(web.DragEvent e) {
  final types = e.dataTransfer?.types.toDart ?? const [];
  return types.any((t) => t.toDart == 'Files');
}

Future<PickedFile> _read(web.File f) async => PickedFile(
  f.name,
  f.type,
  f.size > maxPictureBytes
      ? Uint8List(0)
      : (await f.arrayBuffer().toDart).toDart.asUint8List(),
  size: f.size,
);

class _WebTransport implements Transport {
  _WebTransport(Uri url) : _ws = web.WebSocket(url.toString()) {
    _ws.binaryType = 'arraybuffer';
    _ws.addEventListener(
      'open',
      ((web.Event _) {
        if (!_ready.isCompleted) _ready.complete();
      }).toJS,
    );
    _ws.addEventListener(
      'message',
      ((web.MessageEvent e) {
        final data = e.data;
        if (data.isA<JSArrayBuffer>()) {
          _frames.add((data as JSArrayBuffer).toDart.asUint8List());
        }
      }).toJS,
    );
    _ws.addEventListener(
      'close',
      ((web.CloseEvent e) {
        closeCode = e.code;
        closeReason = e.reason;
        if (!_ready.isCompleted) {
          _ready.completeError(StateError('socket closed (${e.code})'));
        }
        _frames.close();
      }).toJS,
    );
  }

  final web.WebSocket _ws;
  final _ready = Completer<void>();
  final _frames = StreamController<Uint8List>();

  @override
  int? closeCode;

  @override
  String closeReason = '';

  @override
  Future<void> get ready => _ready.future;

  @override
  Stream<Uint8List> get frames => _frames.stream;

  @override
  void send(Uint8List data) => _ws.send(data.toJS);

  @override
  void close([int code = 1000, String reason = '']) => _ws.close(code, reason);
}

class _WebAudio implements AudioOutput {
  _WebAudio(String id) : _el = web.HTMLAudioElement()..id = id {
    _el.preload = 'none';
    for (final (name, event) in [
      ('playing', AudioEvent.playing),
      ('waiting', AudioEvent.stalled),
      ('ended', AudioEvent.ended),
      ('pause', AudioEvent.paused),
      ('error', AudioEvent.error),
    ]) {
      _el.addEventListener(
        name,
        ((web.Event _) {
          if (_el.src.isEmpty) return;
          if (event == AudioEvent.paused && _el.ended) return;
          _events.add(event);
        }).toJS,
      );
    }
  }

  final web.HTMLAudioElement _el;
  final _events = StreamController<AudioEvent>.broadcast();

  @override
  double? get positionSeconds =>
      _el.src.isEmpty ? null : _el.currentTime.toDouble();

  @override
  Stream<AudioEvent> get events => _events.stream;

  @override
  set volume(double value) => _el.volume = value.clamp(0, 1);

  // iPadOS reports itself as a Mac with a touch screen.
  @override
  bool get canSetVolume {
    final nav = web.window.navigator;
    final ua = nav.userAgent;
    return !ua.contains('iPhone') &&
        !ua.contains('iPad') &&
        !(ua.contains('Mac OS') && nav.maxTouchPoints > 1);
  }

  @override
  void prime(String url) {
    if (!_el.isConnected) web.document.body?.append(_el);
    _el
      ..muted = true
      ..src = url;
    unawaited(
      _el.play().toDart.then(
        (_) {
          if (!_el.muted) return;
          _el
            ..pause()
            ..muted = false;
        },
        onError: (Object _) {
          _el.muted = false;
        },
      ),
    );
  }

  @override
  Future<void> play(String url) async {
    if (!_el.isConnected) web.document.body?.append(_el);
    _el
      ..muted = false
      ..src = url;
    try {
      await _el.play().toDart;
    } catch (e) {
      if ('$e'.contains('NotAllowedError')) throw PlaybackBlocked();
      rethrow;
    }
  }

  @override
  void stop() {
    _el.pause();
    _el.removeAttribute('src');
    _el.load();
  }

  @override
  void dispose() {
    stop();
    _el.remove();
    _events.close();
  }
}
