import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/physics.dart';

import 'easing.dart';
import 'frame_clock.dart';

abstract class MotionVector<T> {
  const MotionVector();

  int get length;

  void write(T value, List<double> out);

  T read(List<double> v);
}

class DoubleVector extends MotionVector<double> {
  const DoubleVector();

  @override
  int get length => 1;

  @override
  void write(double value, List<double> out) => out[0] = value;

  @override
  double read(List<double> v) => v[0];
}

class OffsetVector extends MotionVector<Offset> {
  const OffsetVector();

  @override
  int get length => 2;

  @override
  void write(Offset value, List<double> out) => out
    ..[0] = value.dx
    ..[1] = value.dy;

  @override
  Offset read(List<double> v) => Offset(v[0], v[1]);
}

/// Time constant of the incoming-velocity term a mid-flight retarget adds.
const residualTau = 0.06;

abstract class _Segment {
  double get duration;

  List<double> get startVelocity;

  void sample(double t, List<double> pos, List<double> vel);
}

class _CurveSegment implements _Segment {
  /// With [inherit], the residual term swaps the curve's own start velocity
  /// for [v0] so velocity is continuous across the retarget.
  _CurveSegment(
    this.from,
    this.to,
    List<double> v0,
    this.duration,
    this.curve, {
    required bool inherit,
  }) : k = List.filled(to.length, 0),
       startVelocity = inherit ? List.of(v0) : List.filled(to.length, 0) {
    if (!inherit) return;
    final start = _slope(0) / duration;
    for (var i = 0; i < to.length; i++) {
      k[i] = v0[i] - (to[i] - from[i]) * start;
    }
  }

  final List<double> from, to, k;
  @override
  final List<double> startVelocity;
  @override
  final double duration;
  final Curve curve;

  /// Wide enough for Cubic's solver tolerance, and never samples the clamped
  /// endpoints, which some curves only approach.
  double _slope(double u) {
    final c = curve;
    if (c is SlopedCurve) return (c as SlopedCurve).slope(u.clamp(0.0, 1.0));
    const h = .01;
    final a = (u - h / 2).clamp(1e-6, 1 - h - 1e-6), b = a + h;
    return (curve.transform(b) - curve.transform(a)) / h;
  }

  @override
  void sample(double t, List<double> pos, List<double> vel) {
    if (t >= duration) {
      for (var i = 0; i < to.length; i++) {
        pos[i] = to[i];
        vel[i] = 0;
      }
      return;
    }
    final u = t / duration;
    final c = curve.transform(u), dc = _slope(u) / duration;
    final e = math.exp(-t / residualTau), w = (1 - u) * (1 - u);
    final r = t * e * w;
    final dr = e * w * (1 - t / residualTau) - t * e * 2 * (1 - u) / duration;
    for (var i = 0; i < to.length; i++) {
      final d = to[i] - from[i];
      pos[i] = from[i] + d * c + k[i] * r;
      vel[i] = d * dc + k[i] * dr;
    }
  }
}

class _SpringSegment implements _Segment {
  _SpringSegment(
    SpringDescription spring,
    List<double> from,
    this.to,
    this.startVelocity,
  ) : sims = [
        for (var i = 0; i < to.length; i++)
          SpringSimulation(
            spring,
            from[i],
            to[i],
            startVelocity[i],
            snapToEnd: true,
            tolerance: const Tolerance(distance: 1e-3, velocity: 1e-2),
          ),
      ];

  final List<SpringSimulation> sims;
  final List<double> to;
  @override
  final List<double> startVelocity;

  @override
  double get duration => double.infinity;

  bool done(double t) => sims.every((s) => s.isDone(t));

  @override
  void sample(double t, List<double> pos, List<double> vel) {
    for (var i = 0; i < sims.length; i++) {
      final s = sims[i];
      if (s.isDone(t)) {
        pos[i] = to[i];
        vel[i] = 0;
      } else {
        pos[i] = s.x(t);
        vel[i] = s.dx(t);
      }
    }
  }
}

/// An animated value: a new target continues from the current value and
/// velocity, and superseded completions chain to the final target.
class Retarget<T> extends ChangeNotifier implements ValueListenable<T> {
  Retarget(T initial, {required this.clock, required this.codec})
    : _pos = List.filled(codec.length, 0),
      _vel = List.filled(codec.length, 0),
      _target = initial {
    codec.write(initial, _pos);
  }

  final FrameClock clock;
  final MotionVector<T> codec;
  final List<double> _pos, _vel;
  T _target;
  _Segment? _segment;
  Duration _start = Duration.zero;
  Completer<bool>? _chain;
  int _generation = 0;
  bool _listening = false;
  bool _disposed = false;
  bool _unannounced = false;

  @override
  T get value => codec.read(_pos);

  T get velocity => codec.read(_vel);

  T get target => _target;

  bool get isAnimating => _segment != null;

  /// Bumps on every new instruction; recipes compare it before continuing.
  int get generation => _generation;

  Future<bool> animateTo(
    T target, {
    required Duration duration,
    Curve curve = Curves.linear,
    bool keepVelocity = true,
  }) {
    if (_disposed) return Future.value(false);
    if (_segment == null && _equals(_encode(target), _pos)) {
      _generation++;
      _target = target;
      return Future.value(true);
    }
    if (duration <= Duration.zero) return jumpTo(target, completed: true);
    if (_segment is _CurveSegment && target == _target) return _chain!.future;
    _sync();
    final to = _encode(target);
    if (_segment == null && _equals(to, _pos)) {
      _generation++;
      _target = target;
      _announce();
      return Future.value(true);
    }
    return _begin(
      target,
      _CurveSegment(
        List.of(_pos),
        to,
        List.of(_vel),
        duration.inMicroseconds / 1e6,
        curve,
        inherit: keepVelocity && _segment != null,
      ),
    );
  }

  Future<bool> springTo(
    T target, {
    required SpringDescription spring,
    T? velocity,
  }) {
    if (_disposed) return Future.value(false);
    _sync();
    final v0 = velocity == null ? List.of(_vel) : _encode(velocity);
    final to = _encode(target);
    if (_equals(to, _pos) && v0.every((v) => v == 0)) {
      if (_segment != null) return jumpTo(target, completed: true);
      _generation++;
      _target = target;
      _announce();
      return Future.value(true);
    }
    return _begin(target, _SpringSegment(spring, List.of(_pos), to, v0));
  }

  void setDirect(T value) => jumpTo(value);

  Future<bool> jumpTo(T target, {bool completed = false}) {
    if (_disposed) return Future.value(false);
    final moved = _segment != null || !_equals(_encode(target), _pos);
    final waiting = _halt(completed);
    codec.write(target, _pos);
    _vel.fillRange(0, _vel.length, 0);
    _target = target;
    if (moved) notifyListeners();
    return waiting;
  }

  void stop() {
    if (_segment == null) return;
    _sync();
    _halt(false);
    _vel.fillRange(0, _vel.length, 0);
    _target = value;
    notifyListeners();
  }

  Future<bool> _begin(T target, _Segment segment) {
    _generation++;
    _target = target;
    _segment = segment;
    _start = clock.now;
    _vel.setAll(0, segment.startVelocity);
    if (!_listening) {
      _listening = true;
      clock.addListener(_onFrame);
    }
    return (_chain ??= Completer<bool>()).future;
  }

  Future<bool> _halt(bool completed) {
    _generation++;
    _unannounced = false;
    _segment = null;
    _unlisten();
    final chain = _chain;
    _chain = null;
    chain?.complete(completed);
    return Future.value(completed);
  }

  void _unlisten() {
    if (!_listening) return;
    _listening = false;
    clock.removeListener(_onFrame);
  }

  void _sync() {
    final segment = _segment;
    if (segment == null || clock.now == _start) return;
    final t = (clock.now - _start).inMicroseconds / 1e6;
    segment.sample(t, _pos, _vel);
    if (_finished(segment, t)) _halt(true);
    _unannounced = true;
  }

  /// Delivers a value [_sync] sampled after the segment it finished stopped
  /// listening, so a no-op retarget still reports where it settled.
  void _announce() {
    if (!_unannounced || _segment != null) return;
    _unannounced = false;
    notifyListeners();
  }

  static bool _finished(_Segment segment, double t) =>
      segment is _SpringSegment ? segment.done(t) : t >= segment.duration;

  void _onFrame(Duration now) {
    final segment = _segment;
    if (segment == null) return;
    if (now == _start) {
      if (_unannounced) {
        _unannounced = false;
        notifyListeners();
      }
      return;
    }
    _unannounced = false;
    final t = (now - _start).inMicroseconds / 1e6;
    segment.sample(t, _pos, _vel);
    final finished = _finished(segment, t);
    if (finished) {
      _segment = null;
      _unlisten();
    }
    final chain = finished ? _chain : null;
    if (finished) _chain = null;
    notifyListeners();
    chain?.complete(true);
  }

  List<double> _encode(T v) {
    final out = List<double>.filled(codec.length, 0);
    codec.write(v, out);
    return out;
  }

  static bool _equals(List<double> a, List<double> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _halt(false);
    super.dispose();
  }
}
