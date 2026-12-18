import 'package:flutter/foundation.dart';

import '../motion/frame_clock.dart';
import '../motion/motion_profile.dart';
import '../motion/retarget.dart';
import 'core_tokens.dart';
import 'tokens.dart';

class TokenTween extends ChangeNotifier
    implements ValueListenable<ThemeTokens> {
  TokenTween(ThemeTokens initial, {required FrameClock clock})
    : _from = initial,
      _to = initial,
      _value = initial,
      _progress = Retarget(1.0, clock: clock, codec: const DoubleVector()) {
    _progress.addListener(_update);
  }

  final Retarget<double> _progress;
  ThemeTokens _from, _to, _value;
  bool _snapPalette = false;

  @override
  ThemeTokens get value => _value;

  ThemeTokens get target => _to;

  bool get isAnimating => _progress.isAnimating;

  void retarget(ThemeTokens to, MotionProfile profile) {
    if (to == _to) {
      if (profile.reduced && _progress.isAnimating) {
        _progress.jumpTo(1, completed: true);
      }
      return;
    }
    _from = _value;
    _to = to;
    _snapPalette = _brightness(_from) != _brightness(to);
    _progress.jumpTo(0);
    if (profile.reduced) {
      _progress.jumpTo(1, completed: true);
    } else {
      _progress.animateTo(
        1,
        duration: profile.themeTween,
        curve: profile.fadeCurve,
      );
    }
    _update();
  }

  static Object? _brightness(ThemeTokens t) => t[Tk.brightness];

  void _update() {
    final p = _progress.value;
    final next = p >= 1
        ? _to
        : ThemeTokens.lerp(_from, _to, p, snapPalette: _snapPalette);
    if (next == _value) return;
    _value = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _progress
      ..removeListener(_update)
      ..dispose();
    super.dispose();
  }
}
