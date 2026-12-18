import 'dart:async';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../skin/skin.dart';

const toastShort = Duration(seconds: 2);
const toastLong = Duration(seconds: 6);
const toastBacklog = 8;

Duration toastDuration(ToastData d) =>
    d.actions.isNotEmpty || d.kind == ToastKind.error ? toastLong : toastShort;

class ShownToast {
  const ShownToast(this.id, this.data);

  final int id;
  final ToastData data;
}

class _Item {
  _Item(this.id, this.data, this.scope);

  final int id;
  ToastData data;
  final String? scope;

  bool get urgent => data.kind == ToastKind.vote;
}

class ToastQueue extends ChangeNotifier {
  final _pending = <_Item>[];
  _Item? _current;
  int _nextId = 0;
  int _shown = 0;
  Timer? _timer;
  Duration _left = Duration.zero;
  DateTime? _since;
  bool _paused = false;
  bool _disposed = false;

  ShownToast? get current {
    final c = _current;
    if (c == null) return null;
    final total = _shown + _pending.length;
    return ShownToast(
      c.id,
      total > 1 ? c.data.withCounter(_shown, total) : c.data,
    );
  }

  int get pending => _pending.length;

  bool get paused => _paused;

  /// [scope] groups toasts that [clearScope] can drop together.
  void show(ToastData data, {String? scope}) {
    if (_disposed) return;
    final tag = data.tag;
    if (tag != null) {
      final c = _current;
      if (c != null && c.data.tag == tag) {
        c.data = data;
        _restart();
        notifyListeners();
        return;
      }
      final i = _pending.indexWhere((p) => p.data.tag == tag);
      if (i >= 0) {
        _pending[i].data = data;
        notifyListeners();
        return;
      }
    }
    final item = _Item(_nextId++, data, scope);
    if (item.urgent) {
      final at = _pending.lastIndexWhere((p) => p.urgent) + 1;
      _pending.insert(at, item);
    } else {
      _pending.add(item);
    }
    while (_pending.length > toastBacklog) {
      final i = _pending.indexWhere((p) => !p.urgent);
      _pending.removeAt(i < 0 ? 0 : i);
    }
    if (_current == null) {
      _advance();
    } else {
      notifyListeners();
    }
  }

  void dismiss(int id) {
    if (_current?.id == id) _advance();
  }

  void retract(String tag) {
    final before = _pending.length;
    _pending.removeWhere((p) => p.data.tag == tag);
    if (_current?.data.tag == tag) return _advance();
    if (_pending.length != before) notifyListeners();
  }

  void clearScope(String scope) {
    final before = _pending.length;
    _pending.removeWhere((p) => p.scope == scope);
    if (_current?.scope == scope) return _advance();
    if (_pending.length != before) notifyListeners();
  }

  void pause() {
    if (_paused || _current == null) return;
    _paused = true;
    _timer?.cancel();
    final since = _since;
    if (since != null) _left -= clock.now().difference(since);
    notifyListeners();
  }

  void resume() {
    if (!_paused) return;
    _paused = false;
    _arm();
    notifyListeners();
  }

  void _advance() {
    _timer?.cancel();
    _paused = false;
    _current = _pending.isEmpty ? null : _pending.removeAt(0);
    _shown = _current == null ? 0 : _shown + 1;
    if (_current != null) _restart();
    if (!_disposed) notifyListeners();
  }

  void _restart() {
    _left = toastDuration(_current!.data);
    if (!_paused) _arm();
  }

  void _arm() {
    _timer?.cancel();
    _since = clock.now();
    final id = _current?.id;
    _timer = Timer(_left.isNegative ? Duration.zero : _left, () {
      if (_current?.id == id) _advance();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}

final toastQueueProvider = Provider<ToastQueue>((ref) {
  final queue = ToastQueue();
  ref.onDispose(queue.dispose);
  return queue;
});

final toastInsetProvider = NotifierProvider<ToastInset, double>(ToastInset.new);

class ToastInset extends Notifier<double> {
  final _claims = <Object, double>{};

  @override
  double build() => 0;

  void claim(Object owner, double inset) {
    if (!ref.mounted) return;
    _claims[owner] = inset;
    state = _claims.values.fold(0, max);
  }

  void release(Object owner) {
    if (!ref.mounted) return;
    _claims.remove(owner);
    state = _claims.values.fold(0, max);
  }
}

/// Whether a page draws the toasts itself, in its own [ToastLane].
final toastLaneClaimProvider = NotifierProvider<ToastLaneClaim, bool>(
  ToastLaneClaim.new,
);

class ToastLaneClaim extends Notifier<bool> {
  final _owners = <Object>{};

  @override
  bool build() => false;

  void claim(Object owner) {
    if (ref.mounted) state = (_owners..add(owner)).isNotEmpty;
  }

  void release(Object owner) {
    if (ref.mounted) state = (_owners..remove(owner)).isNotEmpty;
  }
}

const statusHold = Duration(milliseconds: 1500);

class StatusFlash extends ChangeNotifier {
  StatusData? _data;
  int _serial = 0;

  StatusData? get data => _data;
  int get serial => _serial;

  void show(StatusData data) {
    _data = data;
    _serial++;
    notifyListeners();
  }
}

final statusFlashProvider = Provider<StatusFlash>((ref) {
  final flash = StatusFlash();
  ref.onDispose(flash.dispose);
  return flash;
});
