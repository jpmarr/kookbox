import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/skin/minimal/minimal_skin.dart';
import 'package:kookbox_client/skin/neo_gel/neo_gel_skin.dart';
import 'package:kookbox_client/skin/registry.dart';
import 'package:kookbox_client/theme/core_tokens.dart';
import 'package:kookbox_client/ui/avatar.dart';
import 'package:material_ui/material_ui.dart';

import '../support/skinned.dart';

const contractIcons = [
  'music_note',
  'headphones',
  'album',
  'piano',
  'mic',
  'radio',
  'speaker',
  'queue_music',
  'star',
  'favorite',
  'bolt',
  'local_fire_department',
  'pets',
  'rocket_launch',
  'nightlife',
  'celebration',
];

const contractColours = [
  'red',
  'orange',
  'amber',
  'green',
  'teal',
  'blue',
  'indigo',
  'pink',
];

const sharedGolden = '../testdata/avatars.json';

void main() {
  test('avatar keys match the API contract', () {
    expect(avatarIcons.keys.toList(), contractIcons);
    expect(avatarColours, contractColours);
  });

  test('avatar keys match the shared server golden', () {
    final golden = jsonDecode(
      File(sharedGolden).readAsStringSync(),
    ) as Map<String, Object?>;
    expect(avatarIcons.keys.toList(), golden['icons']);
    expect(avatarColours, golden['colours']);
  }, skip: File(sharedGolden).existsSync() ? false : 'no $sharedGolden yet');

  test('parse accepts only known keys', () {
    expect(Avatar.parse('bolt:teal'), const Avatar('bolt', 'teal'));
    expect(Avatar.parse('bolt:teal')!.key, 'bolt:teal');
    expect(Avatar.parse('bolt:mauve'), isNull);
    expect(Avatar.parse('cat:teal'), isNull);
    expect(Avatar.parse('bolt'), isNull);
    expect(Avatar.parse(null), isNull);
  });

  for (final skin in skinIds) {
    testWidgets('$skin: the picker changes icon and colour', (tester) async {
      var value = const Avatar('music_note', 'red');
      final container = await pumpSkinned(
        tester,
        StatefulBuilder(
          builder: (context, setState) => Column(
            children: [
              AvatarPicker(
                value: value,
                onChanged: (a) => setState(() => value = a),
              ),
              AvatarBadge(avatar: value.key, name: 'Gus'),
            ],
          ),
        ),
        skin: skin,
      );
      for (final icon in contractIcons) {
        expect(find.byKey(Key('avatar-icon-$icon')), findsOneWidget);
      }
      await tester.tap(find.byKey(const Key('avatar-icon-pets')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('avatar-colour-indigo')));
      await tester.pump();
      expect(value, const Avatar('pets', 'indigo'));
      final indigo = container
          .read(resolvedThemeProvider)
          .tokens
          .color(Tk.avatar('indigo'));
      expect(
        find.descendant(
          of: find.byType(AvatarBadge),
          matching: find.byWidgetPredicate(
            (w) =>
                w is Icon && w.color == indigo ||
                w is Container &&
                    w.decoration is BoxDecoration &&
                    (w.decoration as BoxDecoration).color == indigo,
          ),
        ),
        findsWidgets,
      );
      expect(
        find.descendant(
          of: find.byType(AvatarBadge),
          matching: find.byIcon(Icons.pets),
        ),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Gus'), findsOneWidget);
    });

    testWidgets('$skin: a badge without an avatar shows an initial', (
      tester,
    ) async {
      await pumpSkinned(
        tester,
        const Column(
          children: [
            AvatarBadge(avatar: null, name: 'gus'),
            AvatarBadge(avatar: null, name: '👩‍👩‍👧 crew'),
            AvatarBadge(avatar: null, name: ' émile'),
          ],
        ),
        skin: skin,
      );
      expect(find.text('G'), findsOneWidget);
      expect(find.text('👩‍👩‍👧'), findsOneWidget);
      expect(find.text('É'), findsOneWidget);
    });
  }

  test('every skin defines every avatar colour', () {
    for (final skin in const [NeoGelSkin(), MinimalSkin()]) {
      for (final name in contractColours) {
        expect(skin.schema.defaults[Tk.avatar(name)], isA<Color>());
      }
    }
  });
}
