import 'dart:math' as math;
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/scheduler.dart';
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
  bool _probing = true;
  DateTime? _changed;

  static bool holds(List<FrameSample> frames, double cadence) {
    if (frames.isEmpty) return true;
    var missed = 0, refreshes = 0;
    var doubleMiss = false;
    for (final f in frames) {
      final slots = math.max(1, (f.intervalMs / cadence).round());
      refreshes += slots;
      missed += slots - 1;
      if (slots > 2) doubleMiss = true;
    }
    final raster = frames.map((f) => f.rasterMs).toList()..sort();
    final p95 = raster[((raster.length - 1) * .95).round()];
    return !doubleMiss && missed <= refreshes * .02 && p95 <= cadence * .5;
  }

  /// The refresh interval the median frame interval snaps to.
  static double cadenceOf(List<FrameSample> frames) {
    final intervals = frames.map((f) => f.intervalMs).toList()..sort();
    final median = intervals[intervals.length ~/ 2];
    return _refreshIntervals.lastWhere(
      (r) => r <= median * 1.1,
      orElse: () => _refreshIntervals.first,
    );
  }

  FxLevel addWindow(List<FrameSample> frames) {
    if (frames.length < 10) return level;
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

class FxAuto extends Notifier<FxLevel> {
  static const _idleGapMicros = 1000000;

  final _governor = FxGovernor();
  final _frames = <FrameSample>[];
  Duration? _windowStart;
  int? _lastVsync;

  @override
  FxLevel build() {
    final binding = SchedulerBinding.instance;
    binding.addTimingsCallback(_onTimings);
    ref.onDispose(() => binding.removeTimingsCallback(_onTimings));
    return _governor.level;
  }

  void _onTimings(List<FrameTiming> timings) {
    for (final t in timings) {
      final vsync = t.timestampInMicroseconds(FramePhase.vsyncStart);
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
        state = _governor.addWindow(List.of(_frames));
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
