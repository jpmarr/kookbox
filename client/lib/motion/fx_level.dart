import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum FxLevel { off, lite, full }

class FrameSample {
  const FrameSample(this.intervalMs, this.rasterMs);

  final double intervalMs, rasterMs;
}

class FxGovernor {
  FxGovernor({this.level = FxLevel.full, DateTime Function()? now})
    : _now = now ?? DateTime.now;

  static const window = Duration(seconds: 5);
  static const _upgradeGap = Duration(minutes: 1);
  static const _retryBase = Duration(minutes: 1);
  static const _retryCap = Duration(minutes: 16);
  static const _stallsPerWindow = 3;
  static const _refreshIntervals = [
    1000 / 240,
    1000 / 144,
    1000 / 120,
    1000 / 90,
    1000 / 60,
  ];

  final DateTime Function() _now;
  FxLevel level;
  double? _cadence;
  int _bad = 0, _good = 0;
  bool _probing = true, _retried = false;
  DateTime? _changed;
  Duration _retryGap = _retryBase;

  static bool holds(List<FrameSample> frames, double cadence) {
    if (frames.isEmpty) return true;
    var missed = 0, refreshes = 0, stalls = 0;
    for (final f in frames) {
      final slots = math.max(1, (f.intervalMs / cadence).round());
      refreshes += slots;
      missed += slots - 1;
      if (slots > 2) stalls++;
    }
    final raster = frames.map((f) => f.rasterMs).toList()..sort();
    final p95 = raster[((raster.length - 1) * .95).round()];
    return stalls <= _stallsPerWindow &&
        missed <= refreshes * .02 &&
        p95 <= cadence * .5;
  }

  Duration? get retryIn {
    if (level != FxLevel.off) return null;
    final since = _changed == null ? _retryGap : _now().difference(_changed!);
    final left = _retryGap - since;
    return left.isNegative ? Duration.zero : left;
  }

  FxLevel retry() {
    if (retryIn != Duration.zero) return level;
    level = FxLevel.lite;
    _probing = false;
    _bad = _good = 0;
    _changed = _now();
    _retried = true;
    return level;
  }

  static double cadenceOf(List<FrameSample> frames) {
    final intervals = frames.map((f) => f.intervalMs).toList()..sort();
    final median = intervals[intervals.length ~/ 2];
    return _refreshIntervals.lastWhere(
      (r) => r <= median * 1.1,
      orElse: () => _refreshIntervals.first,
    );
  }

  FxLevel addWindow(List<FrameSample> frames) {
    if (frames.length < 10 || level == FxLevel.off) return level;
    final snapped = cadenceOf(frames);
    _cadence = math.min(_cadence ?? snapped, snapped);
    final ok = holds(frames, _cadence!);
    if (_probing) {
      if (ok || level == FxLevel.off) {
        _probing = false;
      } else {
        _step(-1);
      }
      return level;
    }
    if (ok) {
      _bad = 0;
      _good++;
      final since = _changed == null ? null : _now().difference(_changed!);
      if (_good >= 3 && (since == null || since >= _upgradeGap)) _step(1);
    } else {
      _good = 0;
      if (++_bad >= 2) _step(-1);
    }
    return level;
  }

  void _step(int by) {
    final i = (level.index + by).clamp(0, FxLevel.values.length - 1);
    if (i == level.index) return;
    level = FxLevel.values[i];
    _bad = _good = 0;
    _changed = _now();
    if (level == FxLevel.full) {
      _retryGap = _retryBase;
      _retried = false;
    } else if (level == FxLevel.off && _retried) {
      final doubled = _retryGap * 2;
      _retryGap = doubled > _retryCap ? _retryCap : doubled;
    }
  }
}

FxLevel? parseFxLevel(String? s) =>
    FxLevel.values.where((l) => l.name == s).firstOrNull;

class FxOverride extends Notifier<FxLevel?> {
  @override
  FxLevel? build() => parseFxLevel(Uri.base.queryParameters['fx']);

  void set(FxLevel? level) => state = level;
}

final fxOverrideProvider = NotifierProvider<FxOverride, FxLevel?>(
  FxOverride.new,
);

class FxAuto extends Notifier<FxLevel> with WidgetsBindingObserver {
  static const _idleGapMicros = 1000000;
  static const _warmUpMicros = 2000000;

  final _governor = FxGovernor();
  final _frames = <FrameSample>[];
  Duration? _windowStart;
  int? _lastVsync, _firstVsync;
  Timer? _retry;

  @override
  FxLevel build() {
    final binding = WidgetsBinding.instance;
    binding
      ..addTimingsCallback(_onTimings)
      ..addObserver(this);
    ref.onDispose(() {
      binding
        ..removeTimingsCallback(_onTimings)
        ..removeObserver(this);
      _retry?.cancel();
    });
    return _governor.level;
  }

  void _set(FxLevel level) {
    state = level;
    final wait = _governor.retryIn;
    if (wait == null || (_retry?.isActive ?? false)) return;
    _retry = Timer(wait, () {
      _resetSampling();
      _set(_governor.retry());
    });
  }

  void _resetSampling() {
    _frames.clear();
    _windowStart = null;
    _lastVsync = _firstVsync = null;
  }

  @override
  void didChangeMetrics() => _resetSampling();

  void _onTimings(List<FrameTiming> timings) {
    for (final t in timings) {
      final vsync = t.timestampInMicroseconds(FramePhase.vsyncStart);
      _firstVsync ??= vsync;
      if (vsync - _firstVsync! < _warmUpMicros) continue;
      final last = _lastVsync;
      _lastVsync = vsync;
      if (last == null || vsync - last > _idleGapMicros) continue;
      final at = Duration(microseconds: vsync);
      _windowStart ??= at;
      _frames.add(
        FrameSample(
          (vsync - last) / 1000,
          t.rasterDuration.inMicroseconds / 1000,
        ),
      );
      if (at - _windowStart! >= FxGovernor.window) {
        _set(_governor.addWindow(List.of(_frames)));
        _frames.clear();
        _windowStart = at;
      }
    }
  }
}

final fxAutoProvider = NotifierProvider<FxAuto, FxLevel>(FxAuto.new);

final fxLevelProvider = Provider<FxLevel>(
  (ref) => ref.watch(fxOverrideProvider) ?? ref.watch(fxAutoProvider),
);
