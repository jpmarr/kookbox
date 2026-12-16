import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../net/backoff.dart';
import '../../platform/browser.dart';

enum SpeakerStatus { off, connecting, playing, retrying, blocked }

class Speaker extends ValueNotifier<SpeakerStatus> {
  Speaker({
    required this.roomId,
    required this._audio,
    Backoff? backoff,
    Random? random,
    this.stallLimit = const Duration(seconds: 5),
  }) : _backoff = backoff ?? Backoff(),
       _random = random ?? Random(),
       super(SpeakerStatus.off) {
    _events = _audio.events.listen(_onEvent);
  }

  final String roomId;
  final Duration stallLimit;
  final AudioOutput _audio;
  final Backoff _backoff;
  final Random _random;
  late final StreamSubscription<AudioEvent> _events;
  Timer? _retry;
  Timer? _stall;
  int _attempt = 0;
  bool _disposed = false;
  String? sid;

  /// Must first be called from a user gesture so the browser allows playback.
  Future<void> start() async {
    _retry?.cancel();
    _stall?.cancel();
    _stall = null;
    final attempt = ++_attempt;
    sid = List.generate(
      16,
      (_) => _random.nextInt(16).toRadixString(16),
    ).join();
    value = SpeakerStatus.connecting;
    try {
      await _audio.play(
        '/rooms/${Uri.encodeComponent(roomId)}/stream.mp3?sid=$sid',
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

  void stop() {
    _attempt++;
    _retry?.cancel();
    _stall?.cancel();
    _audio.stop();
    value = SpeakerStatus.off;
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
      case AudioEvent.stalled:
        _stall ??= Timer(stallLimit, _reconnect);
      case AudioEvent.ended:
      case AudioEvent.error:
        _reconnect();
    }
  }

  void _reconnect() {
    _stall?.cancel();
    _stall = null;
    _attempt++;
    _audio.stop();
    value = SpeakerStatus.retrying;
    _retry?.cancel();
    _retry = Timer(_backoff.next(), start);
  }

  @override
  void dispose() {
    _disposed = true;
    _attempt++;
    _retry?.cancel();
    _stall?.cancel();
    unawaited(_events.cancel());
    _audio.dispose();
    super.dispose();
  }
}
