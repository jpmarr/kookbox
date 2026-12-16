import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/net/backoff.dart';

class MaxRandom implements Random {
  @override
  int nextInt(int max) => max - 1;
  @override
  bool nextBool() => true;
  @override
  double nextDouble() => 1;
}

void main() {
  test('grows exponentially up to the cap, and resets', () {
    final b = Backoff(random: MaxRandom());
    final waits = [for (var i = 0; i < 10; i++) b.next().inMilliseconds];
    expect(waits.take(4), [500, 1000, 2000, 4000]);
    expect(waits.last, 30000);
    b.reset();
    expect(b.next().inMilliseconds, 500);
  });

  test('jitter stays within the ceiling', () {
    final b = Backoff(random: Random(1));
    for (var i = 0; i < 50; i++) {
      final ms = b.next().inMilliseconds;
      expect(ms, inInclusiveRange(0, 30000));
    }
  });
}
