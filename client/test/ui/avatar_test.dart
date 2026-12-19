import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/skin/minimal/minimal_skin.dart';
import 'package:kookbox_client/skin/neo_gel/tiles.dart';
import 'package:kookbox_client/skin/neo_gel/neo_gel_skin.dart';
import 'package:kookbox_client/skin/registry.dart';
import 'package:kookbox_client/theme/core_tokens.dart';
import 'package:kookbox_client/theme/retrying_image.dart';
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

  test('picture keys carry a hash and their icon fallback', () {
    const key = 'pic:0123456789abcdef:bolt:teal';
    expect(Avatar.pictureHash(key), '0123456789abcdef');
    expect(Avatar.parse(key), const Avatar('bolt', 'teal'));
    expect(Avatar.pictureHash('pic:0123456789abcdef'), '0123456789abcdef');
    expect(Avatar.parse('pic:0123456789abcdef'), isNull);
    expect(Avatar.pictureHash('pic:../../etc:bolt:teal'), isNull);
    expect(Avatar.pictureHash('bolt:teal'), isNull);
    expect(Avatar.pictureHash(null), isNull);
  });

  for (final skin in skinIds) {
    testWidgets('$skin: a picture badge loads /avatar/<hash> over its icon', (
      tester,
    ) async {
      await pumpSkinned(
        tester,
        const AvatarBadge(
          userId: 'u:ali',
          avatar: 'pic:0123456789abcdef:bolt:teal',
          name: 'Ali',
        ),
        skin: skin,
      );
      final image = tester.widget<Image>(find.byType(Image)).image;
      expect(image, const RetryingNetworkImage('/avatar/0123456789abcdef'));
      expect(find.byIcon(Icons.bolt), findsOneWidget);
    });
  }

  testWidgets(
    'a badge draws the chosen avatar, else the initial on a stable colour',
    (tester) async {
      await pumpSkinned(
        tester,
        const Column(
          children: [
            AvatarBadge(userId: 'u:ali', avatar: 'bolt:teal', name: 'Ali'),
            AvatarBadge(userId: 'u:sam', avatar: null, name: 'Sam'),
            AvatarBadge(userId: 'u:sam', avatar: 'nonsense', name: 'Sam'),
            AvatarBadge(avatar: null, name: 'Kim'),
          ],
        ),
      );
      final frames = tester
          .widgetList<NeoGelAvatar>(find.byType(NeoGelAvatar))
          .map((w) => w.d)
          .toList();
      final defaults = const NeoGelSkin().schema.defaults;
      expect(frames[0].icon, Icons.bolt);
      expect(frames[0].colour, defaults[Tk.avatar('teal')]);
      expect(frames[1].icon, isNull);
      expect(frames[1].initial, 'S');
      expect(frames[1].colour, isNot(defaults[Tk.surfaceAlt]));
      expect(frames[2].colour, frames[1].colour);
      expect(frames[3].colour, defaults[Tk.surfaceAlt]);
    },
  );

  testWidgets('queue entries badge the requester and the recipient', (
    tester,
  ) async {
    final e = QueueEntry(
      requestedByUserId: 'u:dee',
      requestedByName: 'Dee',
      requestedByAvatar: 'mic:pink',
      dedication: 'hi',
      dedicatedToUserId: 'u:kim',
    );
    expect(requesterBadge(e, 20).avatar, 'mic:pink');
    expect(requesterBadge(e, 20).name, 'Dee');
    expect(recipientBadge(e, 20)!.avatar, isNull);
    expect(recipientBadge(e, 20)!.name, 'kim');
    expect(recipientBadge(QueueEntry(requestedByUserId: 'u:dee'), 20), isNull);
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
