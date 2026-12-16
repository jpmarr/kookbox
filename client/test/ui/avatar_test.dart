import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/ui/avatar.dart';
import 'package:material_ui/material_ui.dart';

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
    expect(avatarColours.keys.toList(), contractColours);
  });

  test('avatar keys match the shared server golden', () {
    final golden = jsonDecode(
      File(sharedGolden).readAsStringSync(),
    ) as Map<String, Object?>;
    expect(avatarIcons.keys.toList(), golden['icons']);
    expect(avatarColours.keys.toList(), golden['colours']);
  }, skip: File(sharedGolden).existsSync() ? false : 'no $sharedGolden yet');

  test('parse accepts only known keys', () {
    expect(Avatar.parse('bolt:teal'), const Avatar('bolt', 'teal'));
    expect(Avatar.parse('bolt:teal')!.key, 'bolt:teal');
    expect(Avatar.parse('bolt:mauve'), isNull);
    expect(Avatar.parse('cat:teal'), isNull);
    expect(Avatar.parse('bolt'), isNull);
    expect(Avatar.parse(null), isNull);
  });

  testWidgets('the picker changes icon and colour', (tester) async {
    var value = const Avatar('music_note', 'red');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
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
        ),
      ),
    );
    for (final icon in contractIcons) {
      expect(find.byKey(Key('avatar-icon-$icon')), findsOneWidget);
    }
    await tester.tap(find.byKey(const Key('avatar-icon-pets')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('avatar-colour-indigo')));
    await tester.pump();
    expect(value, const Avatar('pets', 'indigo'));
    final badge = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
    expect(badge.backgroundColor, Colors.indigo);
    expect(
      find.descendant(
        of: find.byType(AvatarBadge),
        matching: find.byIcon(Icons.pets),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a badge without an avatar shows an initial', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: AvatarBadge(avatar: null, name: 'gus')),
    );
    expect(find.text('G'), findsOneWidget);
  });

  testWidgets('the initial is the first grapheme', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Column(
          children: [
            AvatarBadge(avatar: null, name: '👩‍👩‍👧 crew'),
            AvatarBadge(avatar: null, name: ' émile'),
          ],
        ),
      ),
    );
    expect(find.text('👩‍👩‍👧'), findsOneWidget);
    expect(find.text('É'), findsOneWidget);
  });
}
