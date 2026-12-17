import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/skin/neo_gel/neo_gel_skin.dart';
import 'package:kookbox_client/skin/registry.dart';
import 'package:kookbox_client/theme/core_tokens.dart';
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
    }
  }
}
