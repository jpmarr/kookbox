import 'dart:async';

import 'package:flutter/foundation.dart';

/// Shows the room volume, or the user's own value while they drag, and sends
/// drags at most once per [interval] with the final value always sent.
class VolumeControl {
  VolumeControl(
    this._send, {
    this.interval = const Duration(milliseconds: 150),
    this.settle = const Duration(seconds: 2),
  });

  final Future<bool> Function(int volume) _send;
  final Duration interval;

  /// How long a confirmed value is held while waiting for its room update.
  final Duration settle;
  final shown = ValueNotifier<int?>(null);

  int? _room, _held, _queued, _sent, _confirmed, _echoed;
  var _gesture = 0, _dragging = false;
  Timer? _gap, _wait;
  Future<bool>? _last;
  var _disposed = false;

  void sync(int? room) {
    _room = room;
    if (_held != null && room == _sent) _echoed = room;
    if (_held != null && _confirmed != null && room == _confirmed) _release();
    if (_held == null) shown.value = room;
  }

  void drag(int volume) {
    if (!_dragging) _begin();
    _held = volume;
    shown.value = volume;
    if (_gap == null) {
      _push(volume);
    } else {
      _queued = volume;
    }
  }

  Future<void> end(int volume) async {
    if (!_dragging) _begin();
    _dragging = false;
    final gesture = _gesture;
    _held = volume;
    shown.value = volume;
    _gap?.cancel();
    _gap = null;
    _queued = null;
    if (volume != _sent) _push(volume);
    final ok = await _last ?? false;
    if (_disposed || gesture != _gesture) return;
    if (!ok || _room == volume || _echoed == volume) return _release();
    _confirmed = volume;
    _wait = Timer(settle, () {
      if (gesture == _gesture) _release();
    });
  }

  /// Drops a drag that ended without a release, such as a disposed slider.
  void cancel() {
    if (!_dragging) return;
    _dragging = false;
    _gap?.cancel();
    _gap = null;
    _queued = null;
    _release();
  }

  void _begin() {
    _dragging = true;
    _gesture++;
    _wait?.cancel();
    _confirmed = null;
  }

  void _release() {
    _gesture++;
    _dragging = false;
    _wait?.cancel();
    _held = null;
    _sent = null;
    _confirmed = null;
    _echoed = null;
    shown.value = _room;
  }

  void _push(int volume) {
    _sent = volume;
    _echoed = null;
    _gap = Timer(interval, _flush);
    _last = _send(volume);
  }

  void _flush() {
    _gap = null;
    final next = _queued;
    _queued = null;
    if (next != null && next != _sent) _push(next);
  }

  void dispose() {
    _disposed = true;
    _gap?.cancel();
    _wait?.cancel();
    shown.dispose();
  }
}
