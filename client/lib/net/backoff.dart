import 'dart:math';

/// Exponential backoff with full jitter.
class Backoff {
  Backoff({
    this.initial = const Duration(milliseconds: 500),
    this.max = const Duration(seconds: 30),
    Random? random,
  }) : _random = random ?? Random();

  final Duration initial;
  final Duration max;
  final Random _random;
  int _attempt = 0;

  int get attempt => _attempt;

  Duration next() {
    final ceiling = min(
      initial.inMilliseconds * pow(2, min(_attempt, 20)),
      max.inMilliseconds,
    ).toInt();
    _attempt++;
    return Duration(milliseconds: _random.nextInt(ceiling + 1));
  }

  void reset() => _attempt = 0;
}
