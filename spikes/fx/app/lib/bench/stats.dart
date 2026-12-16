import 'dart:math' as math;

const double target60Ms = 1000 / 60;

class FrameSample {
  const FrameSample({
    required this.frameNumber,
    required this.vsyncMs,
    required this.rasterFinishMs,
    required this.buildMs,
    required this.rasterMs,
  });

  final int frameNumber;
  final double vsyncMs;
  final double rasterFinishMs;
  final double buildMs;
  final double rasterMs;
}

double percentile(List<double> values, double p) {
  if (values.isEmpty) return double.nan;
  final sorted = [...values]..sort();
  final rank = (p / 100) * (sorted.length - 1);
  final lo = rank.floor();
  final hi = rank.ceil();
  return sorted[lo] + (sorted[hi] - sorted[lo]) * (rank - lo);
}

List<double> intervals(List<double> timestamps) => [
  for (var i = 1; i < timestamps.length; i++) timestamps[i] - timestamps[i - 1],
];

class MissedFrames {
  const MissedFrames({required this.percent, required this.maxRun});
  final double percent;
  final int maxRun;
}

/// An interval spanning k cadences means k - 1 refreshes went by with no new frame.
MissedFrames missedFrames(List<double> intervalsMs, double cadenceMs) {
  if (intervalsMs.isEmpty) return const MissedFrames(percent: 0, maxRun: 0);
  var missed = 0;
  var maxRun = 0;
  for (final ms in intervalsMs) {
    final m = math.max(0, (ms / cadenceMs).round() - 1);
    missed += m;
    maxRun = math.max(maxRun, m);
  }
  return MissedFrames(percent: 100 * missed / (missed + intervalsMs.length), maxRun: maxRun);
}

int frameNumberGaps(List<int> frameNumbers) {
  var gaps = 0;
  for (var i = 1; i < frameNumbers.length; i++) {
    final d = frameNumbers[i] - frameNumbers[i - 1];
    if (d > 1) gaps += d - 1;
  }
  return gaps;
}

class WindowStats {
  WindowStats({
    required this.frames,
    required this.fps,
    required this.p50,
    required this.p95,
    required this.p99,
    required this.buildP95,
    required this.rasterP95,
    required this.missedVsCadence,
    required this.missedVs60,
    required this.frameGaps,
    required this.tickerP95,
  });

  final int frames;
  final double fps;
  final double p50;
  final double p95;
  final double p99;
  final double buildP95;
  final double rasterP95;
  final MissedFrames missedVsCadence;
  final MissedFrames missedVs60;
  final int frameGaps;
  final double tickerP95;

  static const double budgetP95Ms = 18;
  static const double budgetMissedPct = 2;
  static const int budgetMaxRun = 2;

  bool get holdsBudget =>
      p95 <= budgetP95Ms && missedVs60.percent <= budgetMissedPct && missedVs60.maxRun <= budgetMaxRun;

  Map<String, Object> toJson() => {
    'frames': frames,
    'fps': _r(fps),
    'p50': _r(p50),
    'p95': _r(p95),
    'p99': _r(p99),
    'buildP95': _r(buildP95),
    'rasterP95': _r(rasterP95),
    'missedPctVsCadence': _r(missedVsCadence.percent),
    'maxMissedRunVsCadence': missedVsCadence.maxRun,
    'missedPctVs60': _r(missedVs60.percent),
    'maxMissedRunVs60': missedVs60.maxRun,
    'frameGaps': frameGaps,
    'tickerP95': _r(tickerP95),
    'holdsBudget': holdsBudget,
  };

  static double _r(double v) => v.isFinite ? (v * 100).roundToDouble() / 100 : -1;
}

WindowStats summarize(List<FrameSample> samples, List<double> tickerDeltasMs, double cadenceMs) {
  final finish = [for (final s in samples) s.rasterFinishMs];
  final iv = intervals(finish);
  final spanMs = finish.length > 1 ? finish.last - finish.first : 0.0;
  return WindowStats(
    frames: samples.length,
    fps: spanMs > 0 ? 1000 * iv.length / spanMs : 0,
    p50: percentile(iv, 50),
    p95: percentile(iv, 95),
    p99: percentile(iv, 99),
    buildP95: percentile([for (final s in samples) s.buildMs], 95),
    rasterP95: percentile([for (final s in samples) s.rasterMs], 95),
    missedVsCadence: missedFrames(iv, cadenceMs),
    missedVs60: missedFrames(iv, target60Ms),
    frameGaps: frameNumberGaps([for (final s in samples) s.frameNumber]),
    tickerP95: percentile(tickerDeltasMs, 95),
  );
}
