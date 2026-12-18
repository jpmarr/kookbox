import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/skin/neo_gel/background.dart';
import 'package:kookbox_client/skin/neo_gel/materials.dart';
import 'package:kookbox_client/skin/neo_gel/neo_gel_skin.dart';
import 'package:kookbox_client/theme/art_palette.dart';
import 'package:kookbox_client/theme/tokens.dart';
import 'package:material_ui/material_ui.dart';

Uint8List pixels(List<(Color, int)> runs) => Uint8List.fromList([
  for (final (c, n) in runs)
    for (var i = 0; i < n; i++) ...[
      (c.r * 255).round(),
      (c.g * 255).round(),
      (c.b * 255).round(),
      (c.a * 255).round(),
    ],
]);

double hue(Color c) => HSVColor.fromColor(c).hue;

void main() {
  const red = Color(0xFFE53935),
      blue = Color(0xFF1E66F5),
      yellow = Color(0xFFFFD600),
      grey = Color(0xFF808080),
      dark = Color(0xFF2D1B46),
      clear = Color(0x00E53935);

  test('the most prominent vivid colours come first', () {
    final got = dominantColours(pixels([(blue, 40), (red, 100), (yellow, 10)]));
    expect(got.map(hue), [
      closeTo(hue(red), 3),
      closeTo(hue(blue), 3),
      closeTo(hue(yellow), 3),
    ]);
  });

  test('greys, dark and transparent pixels are ignored', () {
    final got = dominantColours(
      pixels([(grey, 500), (dark, 500), (clear, 500), (blue, 5)]),
    );
    expect(got, hasLength(1));
    expect(hue(got.single), closeTo(hue(blue), 3));
  });

  test('near-identical hues collapse into one pick', () {
    final got = dominantColours(
      pixels([(red, 50), (const Color(0xFFD32F2F), 50), (blue, 10)]),
    );
    expect(got, hasLength(2));
  });

  test('no vivid pixels gives no colours', () {
    expect(dominantColours(pixels([(grey, 50)])), isEmpty);
    expect(dominantColours(Uint8List(0)), isEmpty);
  });

  group('blob colours', () {
    final t = const NeoGelSkin().schema.defaults;
    final theme = [
      t.color(NgTk.blob1),
      t.color(NgTk.blob2),
      t.color(NgTk.blob3),
    ];

    test('use the art with the theme alphas', () {
      final got = blobColours(t, const [red, blue]);
      expect(got.map((c) => c.a), theme.map((c) => c.a));
      expect(got[0].withValues(alpha: 1), red);
      expect(got[1].withValues(alpha: 1), blue);
      expect(got[2].withValues(alpha: 1), red);
    });

    test('fall back to the theme without art or with tinting off', () {
      expect(blobColours(t, const []), theme);
      final off = t.apply(TokenPatch({NgTk.artTint: false}));
      expect(blobColours(off, const [red]), theme);
    });
  });

  group('ambient art', () {
    test('only the last publisher can clear it', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final art = c.read(ambientArtProvider.notifier);
      final a = Object(), b = Object();
      art.set('a.png', owner: a);
      art.set('b.png', owner: b);
      art.release(a);
      expect(c.read(ambientArtProvider), 'b.png');
      art.release(b);
      expect(c.read(ambientArtProvider), isNull);
    });

    test('an empty url means no art', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      c.read(ambientArtProvider.notifier).set('');
      expect(c.read(ambientArtProvider), isNull);
      expect(c.read(ambientPaletteProvider), isEmpty);
    });
  });
}
