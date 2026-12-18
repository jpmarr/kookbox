import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/skin/minimal/minimal_skin.dart';
import 'package:kookbox_client/skin/neo_gel/neo_gel_skin.dart';
import 'package:kookbox_client/skin/skin.dart';
import 'package:kookbox_client/theme/core_tokens.dart';
import 'package:kookbox_client/theme/resolver.dart';
import 'package:kookbox_client/theme/tokens.dart';
import 'package:material_ui/material_ui.dart';

const skin = NeoGelSkin();

TokenPatch accent(int argb) => TokenPatch({Tk.accent: Color(argb)});

void main() {
  test('with no layers the skin defaults win', () {
    final r = resolveTheme(skin);
    expect(r.tokens, skin.schema.defaults);
    expect(r.skinId, 'neo-gel');
    expect(r.activeEventId, isNull);
    expect(r.fx, isEmpty);
  });

  test('room overrides skin, events override room, by priority', () {
    final room = TokenPatch({
      Tk.accent: const Color(0xFF111111),
      Tk.radiusTile: 4.0,
    });
    final r = resolveTheme(
      skin,
      room: room,
      events: [
        EventOverlay(id: 'party', priority: 5, patch: accent(0xFF222222)),
        EventOverlay(id: 'xmas', priority: 10, patch: accent(0xFF333333)),
      ],
    );
    expect(r.tokens.color(Tk.accent), const Color(0xFF333333));
    expect(r.tokens.number(Tk.radiusTile), 4.0);
    expect(r.activeEventId, 'xmas');
  });

  test('order of the event list does not matter', () {
    final a = EventOverlay(id: 'a', priority: 1, patch: accent(0xFF0000AA));
    final b = EventOverlay(id: 'b', priority: 1, patch: accent(0xFF0000BB));
    expect(
      resolveTheme(skin, events: [a, b]),
      resolveTheme(skin, events: [b, a]),
    );
  });

  test('removing either overlapping event reverts just that layer', () {
    final room = accent(0xFF101010);
    final xmas = EventOverlay(
      id: 'xmas',
      priority: 10,
      patch: TokenPatch({Tk.balloon: const Color(0xFFFFFFFF)}),
      fx: const {FxSlot.snow},
    );
    final party = EventOverlay(
      id: 'party',
      priority: 5,
      patch: accent(0xFFAA00AA),
    );
    final both = resolveTheme(skin, room: room, events: [xmas, party]);
    expect(both.tokens.color(Tk.accent), const Color(0xFFAA00AA));
    expect(both.tokens.color(Tk.balloon), const Color(0xFFFFFFFF));

    final noParty = resolveTheme(skin, room: room, events: [xmas]);
    expect(noParty.tokens.color(Tk.accent), const Color(0xFF101010));
    expect(noParty.tokens.color(Tk.balloon), const Color(0xFFFFFFFF));
    expect(noParty.fx, {FxSlot.snow});

    final noXmas = resolveTheme(skin, room: room, events: [party]);
    expect(
      noXmas.tokens.color(Tk.balloon),
      skin.schema.defaults.color(Tk.balloon),
    );
    expect(noXmas.fx, isEmpty);
  });

  test('FX are limited to what the skin supports', () {
    const e = EventOverlay(
      id: 'xmas',
      priority: 1,
      fx: {FxSlot.snow, FxSlot.sparkle},
    );
    expect(resolveTheme(skin, events: [e]).fx, {FxSlot.snow});
    expect(resolveTheme(const MinimalSkin(), events: [e]).fx, isEmpty);
  });

  test('high contrast applies over everything else', () {
    final r = resolveTheme(
      skin,
      room: TokenPatch({Tk.surface: const Color(0xFF444444)}),
      events: [
        EventOverlay(
          id: 'e',
          priority: 99,
          patch: TokenPatch({Tk.surface: const Color(0xFF555555)}),
        ),
      ],
      a11y: const A11yPrefs(highContrast: true),
    );
    expect(r.tokens.color(Tk.surface), skin.highContrast.values[Tk.surface]);
  });
}
