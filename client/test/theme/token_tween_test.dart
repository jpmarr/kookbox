import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/motion/frame_clock.dart';
import 'package:kookbox_client/motion/motion_profile.dart';
import 'package:kookbox_client/skin/minimal/minimal_skin.dart';
import 'package:kookbox_client/skin/neo_gel/neo_gel_skin.dart';
import 'package:kookbox_client/theme/core_tokens.dart';
import 'package:kookbox_client/theme/token_tween.dart';
import 'package:kookbox_client/theme/tokens.dart';
import 'package:material_ui/material_ui.dart';

const profile = MotionProfile.neoGel;
final base = const NeoGelSkin().schema.defaults;

ThemeTokens withRadius(double r) => base.apply(TokenPatch({Tk.radiusTile: r}));

double contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (max(la, lb) + .05) / (min(la, lb) + .05);
}

void main() {
  late ManualFrameClock clock;
  late TokenTween tween;

  setUp(() {
    clock = ManualFrameClock();
    tween = TokenTween(base, clock: clock);
  });
  tearDown(() => tween.dispose());

  test('eases to the target over the profile theme tween', () {
    tween.retarget(withRadius(40), profile);
    expect(tween.value.number(Tk.radiusTile), base.number(Tk.radiusTile));
    clock.advance(profile.themeTween ~/ 2);
    final mid = tween.value.number(Tk.radiusTile);
    expect(mid, greaterThan(base.number(Tk.radiusTile)));
    expect(mid, lessThan(40));
    clock.advance(profile.themeTween);
    expect(tween.value, withRadius(40));
    expect(tween.isAnimating, isFalse);
  });

  test('a retarget mid-tween starts from the shown value', () {
    tween.retarget(withRadius(40), profile);
    clock.advance(profile.themeTween ~/ 2);
    final shown = tween.value.number(Tk.radiusTile);
    tween.retarget(withRadius(0), profile);
    expect(tween.value.number(Tk.radiusTile), closeTo(shown, 1e-9));
    clock.advance(const Duration(milliseconds: 16));
    expect(tween.value.number(Tk.radiusTile), lessThanOrEqualTo(shown));
    tween.retarget(withRadius(30), profile);
    clock.advance(profile.themeTween * 2);
    expect(tween.value, withRadius(30));
  });

  test('reduced motion snaps, even mid-tween', () {
    tween.retarget(withRadius(40), profile);
    clock.advance(profile.themeTween ~/ 3);
    tween.retarget(withRadius(8), profile.asReduced());
    expect(tween.value, withRadius(8));
    expect(tween.isAnimating, isFalse);
  });

  test('a brightness flip never passes through low contrast', () {
    final light = const MinimalSkin().schema.defaults;
    tween.retarget(light, profile);
    for (var i = 0; i < 60; i++) {
      final t = tween.value;
      expect(
        contrast(t.color(Tk.onSurface), t.color(Tk.surface)),
        greaterThan(4.5),
        reason: 'frame $i',
      );
      clock.advance(const Duration(milliseconds: 16));
    }
    expect(tween.value, light);
  });

  test('an interrupted brightness flip still keeps contrast', () {
    final light = const MinimalSkin().schema.defaults;
    tween.retarget(light, profile);
    clock.advance(profile.themeTween ~/ 4);
    tween.retarget(base, profile);
    for (var i = 0; i < 60; i++) {
      final t = tween.value;
      expect(
        contrast(t.color(Tk.onSurface), t.color(Tk.surface)),
        greaterThan(4.5),
        reason: 'frame $i',
      );
      clock.advance(const Duration(milliseconds: 16));
    }
    expect(tween.value, base);
  });

  test('turning on reduced motion settles a tween to the same target', () {
    tween.retarget(withRadius(40), profile);
    clock.advance(profile.themeTween ~/ 4);
    tween.retarget(withRadius(40), profile.asReduced());
    expect(tween.value, withRadius(40));
    expect(tween.isAnimating, isFalse);
  });
}
