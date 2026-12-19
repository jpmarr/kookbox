import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Color;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/features/skins_demo/samples.dart';
import 'package:kookbox_client/skin/registry.dart';
import 'package:kookbox_client/theme/core_tokens.dart';
import 'package:kookbox_client/theme/contrast.dart';
import 'package:kookbox_client/theme/presets.dart';
import 'package:kookbox_client/theme/resolver.dart';
import 'package:kookbox_client/theme/tokens.dart';

void main() {
  final skins = ProviderContainer().read(skinRegistryProvider);

  group('shared cases', () {
    final cases = jsonDecode(
      File('../testdata/theme/contrast_cases.json').readAsStringSync(),
    ) as List<Object?>;
    for (final raw in cases.cast<Map<String, Object?>>()) {
      test('parity with the server: ${raw['name']}', () {
        (Color, double) layer(Object? l) {
          final m = l! as Map<String, Object?>;
          final c = parseHexColor(m['color']! as String)!;
          final mix = m['mix'] as Map<String, Object?>?;
          return (
            mix == null
                ? c
                : Color.lerp(
                    c,
                    parseHexColor(mix['color']! as String),
                    (mix['t']! as num).toDouble(),
                  )!,
            (m['alpha']! as num).toDouble(),
          );
        }

        final ratio = compositeRatio(parseHexColor(raw['base']! as String)!, [
          for (final l in raw['layers']! as List) layer(l),
        ], layer(raw['fg']));
        expect(ratio, closeTo((raw['ratio']! as num).toDouble(), 1e-4));
      });
    }
  });

  test('a tinted layer is judged, named and exported with its mix', () {
    const pair = ContrastPair(
      'Tinted',
      fg: ContrastLayer(Tk.accent, 1, (Tk.onSurface, .3)),
      base: Tk.background,
    );
    final t = skins['neo-gel']!.schema.defaults;
    final tinted = Color.lerp(t.color(Tk.accent), t.color(Tk.onSurface), .3)!;
    expect(
      pair.ratio(t),
      closeTo(compositeRatio(t.color(Tk.background), [], (tinted, 1)), 1e-9),
    );
    expect(pair.keys, containsAll([Tk.accent, Tk.onSurface, Tk.background]));
    expect(pair.fg.toJson()['mix'], {'key': Tk.onSurface, 't': .3});
  });

  test('ratios are truncated so a fail never shows as a pass', () {
    expect(formatRatio(4.4999), '4.49');
    expect(formatRatio(21), '21.00');
  });

  for (final skin in skins.values) {
    for (final MapEntry(:key, :value) in themePresetsFor(skin.id).entries) {
      test('${skin.id} preset $key passes every pair', () {
        final patch = value == null
            ? const TokenPatch()
            : skin.schema.decode(value).patch;
        final failing = checkContrast(
          skin.contrastPairs,
          resolveTheme(skin, room: patch).tokens,
        ).where((r) => !r.passes);
        expect(failing.map((r) => '$r'), isEmpty);
      });
    }
  }

  for (final skin in skins.values) {
    test('${skin.id} holds accent text to the text threshold', () {
      final accentText = skin.contrastPairs.where((p) => p.fg.key == Tk.accent);
      expect(accentText, isNotEmpty);
      for (final p in accentText) {
        expect(p.min, textContrast, reason: p.label);
      }
    });

    final event = christmas[skin.id];
    if (event != null) {
      test('${skin.id} Christmas pack passes every pair', () {
        final v = skin.schema.validate(event.patch);
        expect(v.errors, isEmpty);
        final failing = checkContrast(
          skin.contrastPairs,
          resolveTheme(
            skin,
            events: [
              EventOverlay(
                id: event.id,
                priority: event.priority,
                patch: v.patch,
              ),
            ],
          ).tokens,
        ).where((r) => !r.passes);
        expect(failing.map((r) => '$r'), isEmpty);
      });
    }
  }

  test('a suggestion passes with a margin', () {
    final skin = skins['neo-gel']!;
    final pair = skin.contrastPairs.firstWhere((p) => p.label == 'Dedications');
    final t = skin.schema.defaults.apply(
      skin.schema.validate({'color.onBalloon': '#B0A040'}).patch,
    );
    expect(pair.ratio(t), lessThan(pair.min));
    final fixed = suggestPassing(pair, t, pair.fg.key)!;
    expect(
      pair.ratio(t.apply(TokenPatch({pair.fg.key: fixed}))),
      greaterThanOrEqualTo(pair.min + .05),
    );
  });
}
