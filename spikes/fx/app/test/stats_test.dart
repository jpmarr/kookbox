import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_fx_spike/bench/stats.dart';

void main() {
  test('percentile interpolates between ranks', () {
    expect(percentile([1, 2, 3, 4, 5], 50), 3);
    expect(percentile([10, 20], 50), 15);
    expect(percentile([5, 1, 3], 100), 5);
    expect(percentile([], 50), isNaN);
  });

  test('missedFrames counts refreshes with no new frame', () {
    final m = missedFrames([16.7, 33.4, 16.7, 50.1], 16.7);
    expect(m.percent, closeTo(100 * 3 / 7, 1e-9));
    expect(m.maxRun, 2);
  });

  test('a steady 30 fps run is not jank-free against 60 fps', () {
    final iv = List.filled(30, 33.3);
    expect(missedFrames(iv, 33.3).percent, 0);
    expect(missedFrames(iv, target60Ms).percent, 50);
  });

  test('frameNumberGaps counts skipped frame numbers', () {
    expect(frameNumberGaps([1, 2, 3]), 0);
    expect(frameNumberGaps([1, 3, 6]), 3);
  });

  test('summarize derives fps and budget from raster-finish times', () {
    final samples = [
      for (var i = 0; i < 61; i++)
        FrameSample(frameNumber: i, vsyncMs: i * 16.0, rasterFinishMs: i * 16.0 + 5, buildMs: 2, rasterMs: 3),
    ];
    final s = summarize(samples, [16, 16], 16);
    expect(s.fps, closeTo(62.5, 1e-9));
    expect(s.p95, 16);
    expect(s.frameGaps, 0);
    expect(s.holdsBudget, isTrue);
  });
}
