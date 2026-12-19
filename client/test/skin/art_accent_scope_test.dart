import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/motion/frame_clock.dart';
import 'package:kookbox_client/motion/motion_profile.dart';
import 'package:kookbox_client/skin/registry.dart';
import 'package:kookbox_client/skin/skin_scope.dart';
import 'package:kookbox_client/theme/art_accent.dart';
import 'package:kookbox_client/theme/art_palette.dart';
import 'package:kookbox_client/theme/contrast.dart';
import 'package:kookbox_client/theme/core_tokens.dart';
import 'package:kookbox_client/theme/presets.dart';
import 'package:kookbox_client/theme/resolver.dart';
import 'package:kookbox_client/theme/tokens.dart';
import 'package:material_ui/material_ui.dart';

import '../support/skinned.dart';

class _Palette extends Notifier<List<Color>?> {
  @override
  List<Color>? build() => const [];

  void set(List<Color>? v) => state = v;
}

final _palette = NotifierProvider<_Palette, List<Color>?>(_Palette.new);

const _red = Color(0xFFE53935);
const _blue = Color(0xFF1E88E5);

void main() {
  late ManualFrameClock clock;
  late ProviderContainer container;
  late BuildContext ctx;

  Color accent() => SkinScope.of(ctx).tokens.color(Tk.accent);

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    clock.advance(MotionProfile.neoGel.themeTween * 2);
    await tester.pump();
  }

  Future<void> pump(WidgetTester tester, {required bool flag}) async {
    clock = ManualFrameClock();
    container = await pumpSkinned(
      tester,
      const SizedBox(),
      clock: clock,
      overrides: [
        ambientPaletteProvider.overrideWith((r) => r.watch(_palette)),
      ],
    );
    ctx = tester.element(find.byType(SizedBox).last);
    container
        .read(localThemeInputProvider.notifier)
        .set(ThemeInput(roomJson: '{"art.accent": $flag}'));
    await settle(tester);
  }

  ThemeTokens expected(List<Color> art) {
    final skin = container.read(activeSkinProvider);
    return artAccented(
      container.read(resolvedThemeProvider).tokens,
      art,
      skin.contrastPairs,
    );
  }

  testWidgets('flag off keeps the theme accent whatever the art', (
    tester,
  ) async {
    await pump(tester, flag: false);
    final own = container.read(resolvedThemeProvider).tokens.color(Tk.accent);
    container.read(_palette.notifier).set(const [_red]);
    await settle(tester);
    expect(accent(), own);
  });

  testWidgets(
    'flag on follows the art, keeps it while loading, clears on none',
    (tester) async {
      await pump(tester, flag: true);
      final own = container.read(resolvedThemeProvider).tokens.color(Tk.accent);
      container.read(_palette.notifier).set(const [_red]);
      await settle(tester);
      final red = expected(const [_red]).color(Tk.accent);
      expect(red, isNot(own));
      expect(accent(), red);

      container.read(_palette.notifier).set(null);
      await settle(tester);
      expect(accent(), red);

      container.read(_palette.notifier).set(const []);
      await settle(tester);
      expect(accent(), own);
    },
  );

  testWidgets('every frame of an art change keeps buttons readable', (
    tester,
  ) async {
    await pump(tester, flag: true);
    container.read(_palette.notifier).set(const [_red]);
    await settle(tester);
    container.read(_palette.notifier).set(const [_blue]);
    await tester.pump();
    final step = MotionProfile.neoGel.themeTween ~/ 10;
    for (var i = 0; i < 12; i++) {
      final t = SkinScope.of(ctx).tokens;
      expect(
        compositeRatio(t.color(Tk.accent), const [], (t.color(Tk.onAccent), 1)),
        greaterThanOrEqualTo(textContrast),
      );
      clock.advance(step);
      await tester.pump();
    }
    expect(accent(), expected(const [_blue]).color(Tk.accent));
  });

  testWidgets('an interrupted tween back from the art stays readable', (
    tester,
  ) async {
    await pump(tester, flag: true);
    container.read(_palette.notifier).set(const [Color(0xFF00AA00)]);
    await settle(tester);
    final step = MotionProfile.neoGel.themeTween ~/ 10;
    container
        .read(localThemeInputProvider.notifier)
        .set(
          const ThemeInput(
            roomJson: '{"art.accent": false, "color.accent": "#FF00FF"}',
          ),
        );
    await tester.pump();
    clock.advance(step * 5);
    await tester.pump();
    container
        .read(localThemeInputProvider.notifier)
        .set(
          const ThemeInput(
            roomJson: '{"art.accent": false, "color.accent": "#FF00FF", "radius.tile": 30}',
          ),
        );
    await tester.pump();
    for (var i = 0; i < 12; i++) {
      final t = SkinScope.of(ctx).tokens;
      expect(
        compositeRatio(t.color(Tk.accent), const [], (t.color(Tk.onAccent), 1)),
        greaterThanOrEqualTo(textContrast),
      );
      clock.advance(step);
      await tester.pump();
    }
  });

  testWidgets('a preset change without art keeps accent text readable', (
    tester,
  ) async {
    await pump(tester, flag: false);
    final skin = container.read(activeSkinProvider);
    final pairs = [
      for (final p in skin.contrastPairs)
        if (p.fg.key == Tk.accent) p,
    ];
    container
        .read(localThemeInputProvider.notifier)
        .set(ThemeInput(roomJson: themePresetsFor(skin.id)['Lagoon']));
    await tester.pump();
    final step = MotionProfile.neoGel.themeTween ~/ 10;
    for (var i = 0; i < 12; i++) {
      for (final r in checkContrast(pairs, SkinScope.of(ctx).tokens)) {
        expect(r.passes, isTrue, reason: 'frame $i: $r');
      }
      clock.advance(step);
      await tester.pump();
    }
  });

  testWidgets('high contrast ignores the art', (tester) async {
    await pump(tester, flag: true);
    container
        .read(a11yPrefsProvider.notifier)
        .set(const A11yPrefs(highContrast: true));
    container.read(_palette.notifier).set(const [_red]);
    await settle(tester);
    expect(
      accent(),
      container.read(resolvedThemeProvider).tokens.color(Tk.accent),
    );
  });
}
