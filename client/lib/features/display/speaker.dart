import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../net/backoff.dart';
import '../../platform/browser.dart';

enum SpeakerStatus {
  off,
  connecting,
  playing,
  retrying,
  blocked;

  bool get listening => this != off && this != blocked;
}

typedef AnchorFetch = Future<ApiResponse> Function(String path);

class Speaker extends ValueNotifier<SpeakerStatus> {
  Speaker({
    required this.roomId,
    required this._audio,
    required this._fetch,
    Backoff? backoff,
    Random? random,
    this.stallLimit = const Duration(seconds: 5),
    this.anchorRetry = const Duration(milliseconds: 250),
    this.anchorRetryMax = const Duration(seconds: 30),
    this.driftCheck = const Duration(seconds: 30),
    this.maxLagMs = 4000,
    this.local = false,
    int level = 100,
  }) : level = ValueNotifier(level),
       _backoff = backoff ?? Backoff(),
       _random = random ?? Random(),
       super(SpeakerStatus.off) {
    _events = _audio.events.listen(_onEvent);
    if (local) setLevel(level);
  }

  final String roomId;
  final Duration stallLimit;
  final Duration anchorRetry;
  final Duration anchorRetryMax;
  final Duration driftCheck;
  final int maxLagMs;

  /// Plays for this device alone: at its own [level] whatever the room volume,
  /// and stopping when paused from outside.
  final bool local;
  final ValueNotifier<int> level;
  final AudioOutput _audio;
  final AnchorFetch _fetch;
  final Backoff _backoff;
  final Random _random;
  late final StreamSubscription<AudioEvent> _events;
  final anchored = ValueNotifier<bool>(false);
  Timer? _retry;
  Timer? _stall;
  Timer? _drift;
  int _attempt = 0;
  bool _anchoring = false;
  int? _firstFrameMs;
  int? _epoch;
  bool _disposed = false;
  String? sid;

  bool get canSetLevel => _audio.canSetVolume;

  /// Sets this device's level, 0 to 100, on the server's square-law curve.
  void setLevel(int value) {
    level.value = value;
    _audio.volume = value * value / 10000;
  }

  /// The room stream position being played out now, or null before the anchor is known.
  int? heardPosMs() {
    final first = _firstFrameMs;
    final t = _audio.positionSeconds;
    if (first == null || t == null || value != SpeakerStatus.playing) {
      return null;
    }
    return first + (t * 1000).round();
  }

  /// Must first be called from a user gesture so the browser allows playback.
  Future<void> start() async {
    _clearAttempt();
    final attempt = ++_attempt;
    sid = List.generate(
      16,
      (_) => _random.nextInt(16).toRadixString(16),
    ).join();
    value = SpeakerStatus.connecting;
    try {
      await _audio.play(
        '/rooms/${Uri.encodeComponent(roomId)}/stream.mp3?sid=$sid${local ? '&level=full' : ''}',
      );
    } on PlaybackBlocked {
      if (attempt == _attempt && !_disposed) {
        _audio.stop();
        value = SpeakerStatus.blocked;
      }
    } catch (_) {
      if (attempt == _attempt && !_disposed) _reconnect();
    }
  }

  /// Starts from a user gesture unless a start is already under way.
  void startFromGesture() {
    if (value case SpeakerStatus.off || SpeakerStatus.blocked) {
      unawaited(start());
    }
  }

  void wake() {
    if (value == SpeakerStatus.retrying) unawaited(start());
  }

  void stop() {
    _attempt++;
    _clearAttempt();
    _audio.stop();
    value = SpeakerStatus.off;
  }

  void _clearAttempt() {
    _retry?.cancel();
    _stall?.cancel();
    _stall = null;
    _drift?.cancel();
    _drift = null;
    _anchoring = false;
    _firstFrameMs = null;
    _epoch = null;
    anchored.value = false;
  }

  void _onEvent(AudioEvent e) {
    if (value
        case SpeakerStatus.off ||
            SpeakerStatus.blocked ||
            SpeakerStatus.retrying) {
      return;
    }
    switch (e) {
      case AudioEvent.playing:
        _stall?.cancel();
        _stall = null;
        _backoff.reset();
        value = SpeakerStatus.playing;
        if (_firstFrameMs == null && !_anchoring) {
          unawaited(_anchor(_attempt, sid!));
        }
      case AudioEvent.stalled:
        _stall ??= Timer(stallLimit, _reconnect);
      case AudioEvent.paused when local:
        stop();
      case AudioEvent.paused:
      case AudioEvent.ended:
      case AudioEvent.error:
        _reconnect();
    }
  }

  Future<(int, Map<String, Object?>?)> _read(String sid) async {
    try {
      final res = await _fetch(
        '/rooms/${Uri.encodeComponent(roomId)}/stream/anchor?sid=$sid',
      );
      if (res.status == 200 &&
          res.body['firstFrameStreamPosMs'] is int &&
          res.body['epoch'] is int) {
        return (200, res.body);
      }
      return (res.status, null);
    } catch (_) {
      return (0, null);
    }
  }

  Future<void> _anchor(int attempt, String sid) async {
    _anchoring = true;
    var delay = anchorRetry;
    while (true) {
      final (_, body) = await _read(sid);
      if (attempt != _attempt || _disposed) return;
      if (body != null) {
        _anchoring = false;
        _firstFrameMs = body['firstFrameStreamPosMs']! as int;
        _epoch = body['epoch']! as int;
        anchored.value = true;
        _drift = Timer.periodic(driftCheck, (_) => _checkDrift(attempt, sid));
        return;
      }
      await Future<void>.delayed(delay);
      if (attempt != _attempt || _disposed) return;
      delay = delay * 2 > anchorRetryMax ? anchorRetryMax : delay * 2;
    }
  }

  Future<void> _checkDrift(int attempt, String sid) async {
    final (status, body) = await _read(sid);
    if (attempt != _attempt || _disposed) return;
    if (status == 404) return _reconnect();
    if (body == null) return;
    final heard = heardPosMs();
    final live = body['liveStreamPosMs'];
    if ((body['liveEpoch'] ?? body['epoch']) != _epoch ||
        heard != null && live is int && live - heard > maxLagMs) {
      _reconnect();
    }
  }

  void _reconnect() {
    _attempt++;
    _clearAttempt();
    _audio.stop();
    value = SpeakerStatus.retrying;
    _retry = Timer(_backoff.next(), start);
  }

  @override
  void dispose() {
    _disposed = true;
    _attempt++;
    _clearAttempt();
    unawaited(_events.cancel());
    _audio.dispose();
    anchored.dispose();
    level.dispose();
    super.dispose();
  }
}
