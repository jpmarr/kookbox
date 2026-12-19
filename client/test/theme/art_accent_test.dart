import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/skin/registry.dart';
import 'package:kookbox_client/skin/skin.dart';
import 'package:kookbox_client/theme/art_accent.dart';
import 'package:kookbox_client/theme/contrast.dart';
import 'package:kookbox_client/theme/core_tokens.dart';
import 'package:kookbox_client/theme/tokens.dart';
import 'package:material_ui/material_ui.dart';

const _black = Color(0xFF000000);
const _white = Color(0xFFFFFFFF);

const _arts = {
  'light': Color(0xFFFFF59D),
  'dark': Color(0xFF1A237E),
  'greyish': Color(0xFF8A8F99),
  'saturated mid': Color(0xFF00A000),
  'red': Color(0xFFFF0000),
};

double _hue(Color c) => Hsl.from(c).h * 360;

double _buttons(ThemeTokens t) =>
    compositeRatio(t.color(Tk.accent), const [], (t.color(Tk.onAccent), 1));

void main() {
  final skins = ProviderContainer().read(skinRegistryProvider);

  ThemeTokens on(Skin skin) =>
      skin.schema.defaults.apply(TokenPatch({Tk.artAccent: true}));

  for (final skin in skins.values) {
    group(skin.id, () {
      test('flag off leaves the tokens untouched', () {
        final t = skin.schema.defaults;
        expect(t.flag(Tk.artAccent), isFalse);
        expect(artAccented(t, [_arts['red']!], skin.contrastPairs), same(t));
      });

      test('no art leaves the tokens untouched', () {
        final t = on(skin);
        expect(artAccented(t, const [], skin.contrastPairs), same(t));
      });

      for (final MapEntry(key: name, value: art) in _arts.entries) {
        test('$name art keeps every accent pair readable', () {
          final t = on(skin);
          final out = artAccented(t, [art], skin.contrastPairs);
          expect(out, isNot(t));
          expect(_buttons(out), greaterThanOrEqualTo(textContrast));
          for (final r in checkContrast(skin.contrastPairs, out)) {
            if (!r.pair.keys.any((k) => k == Tk.accent || k == Tk.onAccent)) {
              continue;
            }
            final min = r.pair.fg.key == Tk.accent ? textContrast : r.pair.min;
            expect(r.ratio, greaterThanOrEqualTo(min), reason: '$r');
          }
          expect([
            t.color(Tk.onAccent),
            _black,
            _white,
          ], contains(out.color(Tk.onAccent)));
          final dh = (_hue(out.color(Tk.accent)) - _hue(art)).abs();
          expect(dh % 360, anyOf(lessThan(2), greaterThan(358)));
          final rest = {...out.keys}..removeAll([Tk.accent, Tk.onAccent]);
          for (final k in rest) {
            expect(out[k], t[k], reason: k);
          }
        });
      }
    });
  }

  test('the most saturated art colour seeds the accent', () {
    final skin = skins['minimal']!;
    final out = artAccented(on(skin), const [
      Color(0xFF8C7A6B),
      Color(0xFF1E88E5),
      Color(0xFF9E9D24),
    ], skin.contrastPairs);
    expect(
      _hue(out.color(Tk.accent)),
      closeTo(_hue(const Color(0xFF1E88E5)), 1),
    );
  });

  test('an accent that cannot pass keeps the theme palette', () {
    final skin = skins['minimal']!;
    const impossible = ContrastPair(
      'Impossible',
      fg: ContrastLayer(Tk.accent),
      base: Tk.background,
      min: 21,
    );
    final t = on(skin);
    expect(
      artAccented(t, [_arts['red']!], [...skin.contrastPairs, impossible]),
      same(t),
    );
  });

  void expectReadable(Skin skin, ThemeTokens t) {
    expect(_buttons(t), greaterThanOrEqualTo(textContrast));
    for (final r in checkContrast(skin.contrastPairs, t)) {
      if (r.pair.keys.contains(Tk.accent) ||
          r.pair.keys.contains(Tk.onAccent)) {
        expect(r.passes, isTrue, reason: '$r');
      }
    }
  }

  ThemeTokens minimal(Map<String, Object> patch) =>
      on(skins['minimal']!).apply(TokenPatch(patch));

  test('tween frames keep every accent pair readable', () {
    final skin = skins['minimal']!;
    for (final (from, to) in [
      (
        minimal({Tk.accent: const Color(0xFFFF0000), Tk.onAccent: _black}),
        minimal({Tk.accent: const Color(0xFF006000), Tk.onAccent: _white}),
      ),
      (
        minimal({
          Tk.background: _white,
          Tk.accent: const Color(0xFF008800),
          Tk.onAccent: _black,
        }),
        minimal({
          Tk.background: _white,
          Tk.accent: const Color(0xFF0000FF),
          Tk.onAccent: _white,
        }),
      ),
      (
        minimal({
          Tk.accent: const Color(0xFF808080),
          Tk.onAccent: const Color(0xD9000000),
        }),
        minimal({Tk.accent: const Color(0xFF0000FF), Tk.onAccent: _white}),
      ),
    ]) {
      for (var i = 1; i < 20; i++) {
        final frame = ThemeTokens.lerp(from, to, i / 20);
        expectReadable(skin, readableAccent(frame, to, skin.contrastPairs));
      }
    }
  });

  test('frame correction keeps the accent opacity', () {
    final skin = skins['neo-gel']!;
    final from = on(skin).apply(
      const TokenPatch({Tk.accent: Color(0xFFFF00FF), Tk.onAccent: _black}),
    );
    final to = from.apply(const TokenPatch({Tk.accent: Color(0xA000FF00)}));
    for (var i = 1; i < 20; i++) {
      final frame = ThemeTokens.lerp(from, to, i / 20);
      final fixed = readableAccent(frame, to, skin.contrastPairs);
      expect(fixed.color(Tk.accent).a, closeTo(frame.color(Tk.accent).a, 1e-6));
    }
  });

  test('frames towards a failing target are left alone', () {
    final skin = skins['minimal']!;
    final from = on(skin);
    final to = from.apply(const TokenPatch({Tk.accent: Color(0xFFFF6666)}));
    final frame = ThemeTokens.lerp(from, to, .9);
    expect(readableAccent(frame, to, skin.contrastPairs), same(frame));
  });

  test('pairs the target passes stay readable when another fails', () {
    final skin = skins['minimal']!;
    final from = minimal({
      Tk.accent: const Color(0xFF0000FF),
      Tk.onAccent: _white,
    });
    final to = minimal({
      Tk.accent: const Color(0xFFFF0000),
      Tk.onAccent: _black,
    });
    expect(
      checkContrast(skin.contrastPairs, to).where((r) => !r.passes),
      isNotEmpty,
    );
    for (var i = 1; i < 20; i++) {
      final frame = ThemeTokens.lerp(from, to, i / 20);
      final fixed = readableAccent(frame, to, skin.contrastPairs);
      expect(_buttons(fixed), greaterThanOrEqualTo(textContrast), reason: '$i');
    }
  });

  test('the fallback never makes a frame less readable', () {
    final skin = skins['neo-gel']!;
    final from = skin.schema.defaults;
    final to = from.apply(
      const TokenPatch({
        Tk.background: _black,
        Tk.accent: Color(0xFFFF3333),
        Tk.danger: Color(0xFF009900),
      }),
    );
    int failing(ThemeTokens t) => checkContrast(skin.contrastPairs, t)
        .where(
          (r) =>
              !r.passes &&
              r.pair.keys.any((k) => k == Tk.accent || k == Tk.onAccent),
        )
        .length;
    for (var i = 1; i < 20; i++) {
      final frame = ThemeTokens.lerp(from, to, i / 20);
      final fixed = readableAccent(frame, to, skin.contrastPairs);
      expect(failing(fixed), lessThanOrEqualTo(failing(frame)), reason: '$i');
    }
  });

  test('a passing frame is left alone', () {
    final skin = skins['minimal']!;
    final t = on(skin);
    expect(readableAccent(t, t, skin.contrastPairs), same(t));
  });

  test('the search reaches the ends of the lightness range', () {
    final skin = skins['minimal']!;
    final t = minimal({
      Tk.background: const Color(0xFF747474),
      Tk.surface: const Color(0xFF747474),
      Tk.surfaceAlt: const Color(0xFF747474),
    });
    final out = artAccented(t, const [Color(0xFF0000FA)], skin.contrastPairs);
    expect(out, isNot(same(t)));
    expectReadable(skin, out);
  });
}
