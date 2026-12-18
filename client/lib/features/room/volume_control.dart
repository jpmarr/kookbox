import 'dart:async';

import 'package:flutter/foundation.dart';

/// Shows the room volume, or the user's own value while they drag, and sends
/// drags at most once per [interval] with the final value always sent.
class VolumeControl {
  VolumeControl(
    this._send, {
    this.interval = const Duration(milliseconds: 150),
  });

  final Future<bool> Function(int volume) _send;
  final Duration interval;
  final shown = ValueNotifier<int?>(null);

  int? _room, _held, _queued, _sent;
  Timer? _gap;
  Future<bool>? _last;
  var _disposed = false;

  void sync(int? room) {
    _room = room;
    if (_held == null) shown.value = room;
  }

  void drag(int volume) {
    _held = volume;
    shown.value = volume;
    if (_gap == null) {
      _push(volume);
    } else {
      _queued = volume;
    }
  }

  Future<void> end(int volume) async {
    _held = volume;
    shown.value = volume;
    _gap?.cancel();
    _gap = null;
    _queued = null;
    if (volume != _sent) _push(volume);
    await _last;
    if (_disposed || _held != volume) return;
    _held = null;
    _sent = null;
    shown.value = _room;
  }

  void _push(int volume) {
    _sent = volume;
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
    shown.dispose();
  }
}
