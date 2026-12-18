import 'dart:ui';

import '../motion/fx_level.dart';

/// Colours the FX draw with, taken from the active skin's tokens.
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

/// A one-shot effect. Positions are global (screen) coordinates; [scale] is
/// the emitter's on-screen scale, so a scaled-up `/display` gets bigger bits.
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

  /// Asked every frame, so the comet follows a tile that is still moving.
  /// Null means the target has gone and the comet fades where it is.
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

/// Particle counts per effect at each level; off draws nothing.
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

  /// Live particles across both layers, weather included.
  static int cap(FxLevel l) => _pick(l, 400, 1200);
}

/// Shares one particle allowance between the weather and the one-shots.
class FxBudget {
  FxBudget(this.cap);

  final int cap;
  int _live = 0;

  int get live => _live;

  /// Grants up to [want], fewer when the room is already busy.
  int take(int want) {
    final granted = want.clamp(0, (cap - _live).clamp(0, cap));
    _live += granted;
    return granted;
  }

  void release(int n) => _live = (_live - n).clamp(0, cap);
}
