import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

typedef FrameListener = void Function(Duration now);

/// Monotonic motion time shared by every animation; it only runs while
/// something listens.
abstract class FrameClock {
  Duration _now = Duration.zero;
  final _listeners = <FrameListener>{};
  double timeScale = 1;

  Duration get now => _now;

  bool get hasListeners => _listeners.isNotEmpty;

  void addListener(FrameListener listener) {
    if (_listeners.add(listener) && _listeners.length == 1) start();
  }

  void removeListener(FrameListener listener) {
    if (!_listeners.remove(listener)) return;
    if (_listeners.isEmpty) stop();
  }

  void start();

  void stop();

  void dispose() {
    _listeners.clear();
    stop();
  }

  void advance(Duration delta) {
    _now += delta * timeScale;
    for (final l in List.of(_listeners)) {
      if (!_listeners.contains(l)) continue;
      try {
        l(_now);
      } catch (error, stack) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            library: 'kookbox motion',
          ),
        );
      }
    }
  }
}

class TickerFrameClock extends FrameClock {
  TickerFrameClock(TickerProvider vsync) {
    _ticker = vsync.createTicker(_onTick);
  }

  late final Ticker _ticker;
  Duration _last = Duration.zero;

  void _onTick(Duration elapsed) {
    final delta = elapsed - _last;
    _last = elapsed;
    advance(delta);
  }

  @override
  void start() {
    if (_ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  @override
  void stop() => _ticker.stop();

  @override
  void dispose() {
    super.dispose();
    _ticker.dispose();
  }
}

class ManualFrameClock extends FrameClock {
  bool running = false;

  @override
  void start() => running = true;

  @override
  void stop() => running = false;

  void frames(int count, {Duration frame = const Duration(milliseconds: 16)}) {
    for (var i = 0; i < count; i++) {
      advance(frame);
    }
  }
}
