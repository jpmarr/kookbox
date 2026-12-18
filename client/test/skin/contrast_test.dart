import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/skin/neo_gel/neo_gel_skin.dart';
import 'package:kookbox_client/skin/registry.dart';
import 'package:kookbox_client/theme/core_tokens.dart';
import 'package:kookbox_client/theme/resolver.dart';
import 'package:material_ui/material_ui.dart';

double contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + .05) / (math.min(la, lb) + .05);
}

void main() {
  const pairs = [
    (Tk.onAccent, Tk.accent),
    (Tk.onSurface, Tk.surface),
    (Tk.onSurface, Tk.background),
    (Tk.muted, Tk.surface),
  ];
  const filledBalloon = {NeoGelSkin.skinId};

  final skins = ProviderContainer().read(skinRegistryProvider).values;
  for (final skin in skins) {
    for (final (fg, bg) in [
      ...pairs,
      filledBalloon.contains(skin.id)
          ? (Tk.onBalloon, Tk.balloon)
          : (Tk.onBalloon, Tk.background),
    ]) {
      test('${skin.id}: $fg on $bg is at least 4.5:1', () {
        final t = skin.schema.defaults;
        expect(contrast(t.color(fg), t.color(bg)), greaterThanOrEqualTo(4.5));
      });
      for (final pack in packs) {
        final variant =
            (pack['skins'] as Map<String, Object?>)[skin.id]
                as Map<String, Object?>?;
        if (variant == null) continue;
        test('${pack['id']} on ${skin.id}: $fg on $bg is at least 4.5:1', () {
          final v = skin.schema.validate(
            variant['patch']! as Map<String, Object?>,
          );
          expect(v.errors, isEmpty);
          for (final room in <Map<String, Object?>>[{}, lightRoom]) {
            final t = resolveTheme(
              skin,
              room: skin.schema.validate(room).patch,
              events: [
                EventOverlay(id: '${pack['id']}', priority: 0, patch: v.patch),
              ],
            ).tokens;
            expect(
              contrast(t.color(fg), t.color(bg)),
              greaterThanOrEqualTo(4.5),
              reason: 'room $room',
            );
          }
        });
      }
    }
  }
}

const lightRoom = {
  'brightness': 'light',
  'color.background': '#FFFFFF',
  'color.backgroundAlt': '#FFFFFF',
  'color.surface': '#FFFFFF',
  'color.surfaceAlt': '#F0F0F0',
  'color.onSurface': '#111111',
  'color.muted': '#555555',
  'color.accent': '#FFD000',
  'color.onAccent': '#000000',
  'color.balloon': '#FFFFFF',
  'color.onBalloon': '#000000',
};

final packs = [
  for (final f in Directory('../internal/theme/packs').listSync())
    if (f is File && f.path.endsWith('.json'))
      jsonDecode(f.readAsStringSync()) as Map<String, Object?>,
];
