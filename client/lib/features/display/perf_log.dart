import 'dart:async';

import 'package:flutter/scheduler.dart';

/// Frame timings summarised once a period, for soaking a display.
class PerfLog {
  PerfLog({
    this.period = const Duration(minutes: 1),
    void Function(String line)? out,
  }) : _out = out ?? _print {
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
    _timer = Timer.periodic(period, (_) => flush());
  }

  final Duration period;
  final void Function(String line) _out;
  final _build = <int>[], _raster = <int>[], _total = <int>[];
  late final Timer _timer;

  static const budgetUs = 16667;

  static void _print(String line) {
    // ignore: avoid_print
    print(line);
  }

  void _onTimings(List<FrameTiming> timings) {
    for (final t in timings) {
      _build.add(t.buildDuration.inMicroseconds);
      _raster.add(t.rasterDuration.inMicroseconds);
      _total.add(t.totalSpan.inMicroseconds);
    }
  }

  void flush() {
    final n = _total.length;
    if (n == 0) {
      _out('display-perf frames=0');
      return;
    }
    final over = _total.where((us) => us > budgetUs).length;
    _out(
      'display-perf frames=$n '
      'build p50=${_ms(_build, .5)} p95=${_ms(_build, .95)} '
      'raster p50=${_ms(_raster, .5)} p95=${_ms(_raster, .95)} '
      'total p95=${_ms(_total, .95)} max=${_ms(_total, 1)} over=$over',
    );
    _build.clear();
    _raster.clear();
    _total.clear();
  }

  static String _ms(List<int> us, double q) {
    final sorted = [...us]..sort();
    final i = ((sorted.length - 1) * q).round();
    return (sorted[i] / 1000).toStringAsFixed(1);
  }

  void dispose() {
    _timer.cancel();
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
  }
}
