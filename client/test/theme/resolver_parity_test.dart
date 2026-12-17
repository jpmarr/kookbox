import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Color;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/skin/registry.dart';
import 'package:kookbox_client/skin/skin.dart';
import 'package:kookbox_client/theme/resolver.dart';
import 'package:kookbox_client/theme/tokens.dart';

Object? _plain(Object? v) => v is Color ? formatHexColor(v) : v;

void main() {
  final skins = ProviderContainer().read(skinRegistryProvider);
  final cases = jsonDecode(
    File('../testdata/theme/resolve_cases.json').readAsStringSync(),
  ) as List<Object?>;

  for (final raw in cases.cast<Map<String, Object?>>()) {
    test('parity with the server: ${raw['name']}', () {
      final skin = skins[raw['skin']]!;
      final roomJson = raw['room']! as String;
      final room = roomJson.isEmpty
          ? const TokenValidation(TokenPatch(), [])
          : skin.schema.decode(roomJson);
      expect(
        [for (final e in room.errors) e.key ?? '']..sort(),
        (raw['roomErrors']! as List).cast<String>(),
      );
      final events = [
        for (final e in (raw['events']! as List).cast<Map<String, Object?>>())
          () {
            final v = skin.schema.validate(
              (e['patch']! as Map).cast<String, Object?>(),
            );
            expect(v.errors, isEmpty);
            return EventOverlay(
              id: e['id']! as String,
              priority: e['priority']! as int,
              patch: v.patch,
              fx: {
                for (final f in (e['fx']! as List).cast<String>())
                  ...FxSlot.values.where((s) => s.name == f),
              },
            );
          }(),
      ];
      final got = resolveTheme(skin, room: room.patch, events: events);
      final want = raw['want']! as Map<String, Object?>;
      final tokens = want['tokens']! as Map<String, Object?>;
      for (final key in skin.schema.defaults.keys) {
        expect(
          _plain(got.tokens[key]),
          tokens.containsKey(key)
              ? tokens[key]
              : _plain(skin.schema.defaults[key]),
          reason: key,
        );
      }
      expect([for (final f in got.fx) f.name]..sort(), want['fx']);
      expect(got.activeEventId, want['activeEventId']);
    });
  }
}
