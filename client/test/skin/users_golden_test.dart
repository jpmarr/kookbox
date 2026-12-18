@Tags(['golden'])
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/features/room/users_view.dart';
import 'package:kookbox_client/skin/skin.dart';
import 'package:kookbox_client/skin/skin_scope.dart';
import 'package:kookbox_client/ui/avatar.dart';
import 'package:material_ui/material_ui.dart';

import '../support/skinned.dart';

class _Roster extends StatelessWidget {
  const _Roster();

  Widget _row(
    BuildContext context,
    String name,
    String avatar, {
    bool online = true,
    String role = 'listener',
    bool self = false,
    String detail = '',
    String? ban,
  }) => context.skin.memberRow(
    context,
    MemberRowData(
      avatar: AvatarBadge(avatar: avatar, name: name),
      name: name,
      online: online,
      role: role,
      self: self,
      detail: detail,
      banLine: ban,
    ),
  );

  @override
  Widget build(BuildContext context) => ListView(
    children: [
      const UsersSection('Connected', count: 4, live: true),
      _row(context, 'Jim', 'music_note:indigo', role: 'owner', self: true),
      _row(
        context,
        'Alice',
        'star:pink',
        role: 'dj',
        detail: 'Mostly 80s synth, sorry not sorry',
      ),
      _row(context, 'Bob', 'headphones:teal', ban: 'Banned until 15:42'),
      _row(
        context,
        'Carla',
        'bolt:orange',
        role: 'moderator',
        detail: 'Ask me before you skip my tracks',
      ),
      const UsersSection('Offline', count: 2),
      _row(
        context,
        'Dave',
        'rocket_launch:green',
        online: false,
        detail: 'On holiday till January',
      ),
      _row(context, 'Erin', 'mic:amber', online: false, role: 'dj'),
    ],
  );
}

void main() {
  setUpAll(() async {
    final font = File('assets/fonts/Figtree-Variable.ttf').readAsBytesSync();
    await (FontLoader(
      'Figtree',
    )..addFont(Future.value(ByteData.sublistView(font)))).load();
  });

  for (final skin in ['neo-gel']) {
    testWidgets('$skin users roster', (tester) async {
      tester.view
        ..physicalSize = const Size(390, 600)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await loadNeoGelShaders(tester);
      await pumpSkinned(tester, const _Roster(), skin: skin);
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/${skin.replaceAll('-', '_')}_users.png'),
      );
    }, skip: !Platform.isMacOS);
  }
}
