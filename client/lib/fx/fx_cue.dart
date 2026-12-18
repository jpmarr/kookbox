import 'dart:ui';

import '../motion/fx_level.dart';

class FxPalette {
  const FxPalette({
    required this.ink,
    required this.accent,
    required this.accentAlt,
    required this.keep,
    required this.danger,
    required this.balloon,
  });

  final Color ink, accent, accentAlt, keep, danger, balloon;

  List<Color> get confetti => [keep, accent, accentAlt, balloon, ink];
}

/// Positions are global; [scale] is the emitter's on-screen scale.
sealed class FxCue {
  const FxCue({this.scale = 1});

  final double scale;
}

class WinBurst extends FxCue {
  const WinBurst(this.at, this.colour, {super.scale});

  final Offset at;
  final Color colour;
}

class Confetti extends FxCue {
  const Confetti(this.at, {super.scale});

  final Offset at;
}

class Comet extends FxCue {
  const Comet({
    required this.from,
    required this.target,
    this.onArrive,
    super.scale,
  });

  final Offset from;

  /// Re-read every frame; null fades the comet out where it is.
  final Offset? Function() target;
  final void Function(Offset at)? onArrive;
}

class Hearts extends FxCue {
  const Hearts(this.at, {super.scale});

  final Offset at;
}

class Tears extends FxCue {
  const Tears(this.rect, {super.scale});

  final Rect rect;
}

abstract final class FxCounts {
  static int _pick(FxLevel l, int lite, int full) => switch (l) {
    FxLevel.off => 0,
    FxLevel.lite => lite,
    FxLevel.full => full,
  };

  static int burst(FxLevel l) => _pick(l, 40, 120);
  static int confetti(FxLevel l) => _pick(l, 50, 160);
  static int sparkle(FxLevel l) => _pick(l, 10, 24);
  static int hearts(FxLevel l) => _pick(l, 5, 12);
  static int tears(FxLevel l) => _pick(l, 6, 14);
  static int snow(FxLevel l) => _pick(l, 150, 600);
  static int petals(FxLevel l) => _pick(l, 60, 200);
  static int rockets(FxLevel l) => _pick(l, 1, 3);
  static int sparks(FxLevel l) => _pick(l, 40, 90);

  static int cap(FxLevel l) => _pick(l, 400, 1200);
}

/// Weather draws from [reserve]; one-shots share what is left of [cap].
class FxBudget {
  FxBudget(this.cap);

  final int cap;
  int _reserve = 0, _weather = 0, _shots = 0;

  int get live => _weather + _shots;

  set reserve(int n) => _reserve = n.clamp(0, cap);

  int take(int want, {bool weather = false}) {
    final room = weather ? _reserve - _weather : cap - _reserve - _shots;
    final granted = want.clamp(0, room < 0 ? 0 : room);
    if (weather) {
      _weather += granted;
    } else {
      _shots += granted;
    }
    return granted;
  }

  void release(int n, {bool weather = false}) {
    if (weather) {
      _weather = (_weather - n).clamp(0, cap);
    } else {
      _shots = (_shots - n).clamp(0, cap);
    }
  }
}
