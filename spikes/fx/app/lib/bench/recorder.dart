import 'dart:ui';

import 'stats.dart';

class Recorder {
  final List<FrameSample> _samples = [];
  final List<double> _tickerDeltas = [];
  double? _lastTickMs;
  bool tickerRecording = false;

  void onTimings(List<FrameTiming> timings) {
    for (final t in timings) {
      _samples.add(
        FrameSample(
          frameNumber: t.frameNumber,
          vsyncMs: t.timestampInMicroseconds(FramePhase.vsyncStart) / 1000,
          rasterFinishMs: t.timestampInMicroseconds(FramePhase.rasterFinish) / 1000,
          buildMs: t.buildDuration.inMicroseconds / 1000,
          rasterMs: t.rasterDuration.inMicroseconds / 1000,
        ),
      );
    }
    if (_samples.length > 4000) _samples.removeRange(0, _samples.length - 3000);
  }

  void onTick(Duration elapsed) {
    final ms = elapsed.inMicroseconds / 1000;
    if (tickerRecording && _lastTickMs != null) _tickerDeltas.add(ms - _lastTickMs!);
    _lastTickMs = ms;
  }

  void startTicker() {
    _tickerDeltas.clear();
    _lastTickMs = null;
    tickerRecording = true;
  }

  List<double> stopTicker() {
    tickerRecording = false;
    return List.of(_tickerDeltas);
  }

  List<FrameSample> between(double fromMs, double toMs) => [
    for (final s in _samples)
      if (s.rasterFinishMs >= fromMs && s.rasterFinishMs <= toMs) s,
  ];
}
