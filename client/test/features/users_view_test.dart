import 'package:clock/clock.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/platform/browser.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/state/toast_prefs.dart';
import 'package:flutter/foundation.dart';
import 'package:kookbox_client/ui/picture_crop.dart';
import 'package:material_ui/material_ui.dart'
    show CheckboxListTile, SegmentedButton;

import '../ui/picture_crop_test.dart' show onePixelPng;

import '../support/app.dart';
import '../support/fakes.dart';

const _members = ApiResponse(200, {
  'members': [
    {'userId': 'u_jo', 'name': 'jo', 'role': 'moderator', 'permissions': []},
    {
      'userId': 'u_al',
      'name': 'Alice',
      'avatar': 'star:pink',
      'role': 'dj',
      'description': 'Mostly 80s synth\nsorry not sorry',
      'permissions': [],
      'overrides': {'vote': false},
      'manage': {
        'ban': true,
        'edit': true,
        'roles': ['listener', 'dj'],
        'grantable': ['skip', 'vote'],
      },
    },
    {
      'userId': 'u_bo',
      'name': 'Bob',
      'avatar': 'pic:0123456789abcdef:mic:pink',
      'role': 'listener',
      'permissions': [],
      'overrides': {'vote': false},
      'manage': {
        'ban': true,
        'edit': true,
        'roles': ['listener', 'dj'],
        'grantable': ['skip'],
      },
    },
    {'userId': 'u_tv', 'name': 'Telly', 'role': 'listener', 'display': true},
  ],
});

Event at(int seq, void Function(Event) set) {
  final e = Event(roomId: 'main', seq: Int64(seq));
  set(e);
  return e;
}

Event online(int seq, String id, String name) => at(
  seq,
  (e) => e.presenceChanged = PresenceChanged(
    user: PresentUser(userId: id, name: name),
    online: true,
  ),
);

Future<(FakeBrowser, FakeTransport)> openUsers(
  WidgetTester tester, {
  void Function(FakeBrowser)? also,
}) async {
  final browser = await pumpApp(
    tester,
    setUp: (b) {
      also?.call(b);
      b.handlers['GET /api/rooms/main/members'] = (_) => _members;
      for (final u in ['u_bo', 'u_al']) {
        b.handlers['PUT /api/rooms/main/members/$u'] = (_) =>
            const ApiResponse(204);
      }
      b.handlers['PUT /api/me/profile'] = (_) =>
          const ApiResponse(200, {'name': 'jo', 'description': 'hello'});
    },
  );
  await tester.pumpAndSettle();
  final t = browser.transports.single;
  await goLive(tester, t);
  t.pushEvent(online(2, 'u_jo', 'jo'));
  t.pushEvent(online(3, 'u_al', 'Alice'));
  t.pushEvent(online(4, 'dev:owner', 'Olive'));
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(seconds: 3));
  }
  await tester.tap(find.byTooltip('Users'));
  await tester.pumpAndSettle();
  return (browser, t);
}

List<String> rowsIn(WidgetTester tester) => [
  for (final e in tester.widgetList<KeyedSubtree>(find.byType(KeyedSubtree)))
    if (e.key case ValueKey<String>(:final value)
        when value.startsWith('member-u') || value.startsWith('member-dev'))
      value.substring('member-'.length),
];

Future<void> settleReal(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

Future<void> openMember(WidgetTester tester, String id) async {
  await tester.tap(find.byKey(Key('member-$id')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('groups people by presence and leaves out displays', (
    tester,
  ) async {
    await openUsers(tester);
    expect(rowsIn(tester), ['u_al', 'u_jo', 'dev:owner', 'u_bo']);
    expect(find.text('CONNECTED'), findsOneWidget);
    expect(find.text('OFFLINE'), findsOneWidget);
    expect(find.text('Mostly 80s synth'), findsOneWidget);
    expect(find.text('Telly'), findsNothing);
    expect(find.text('you'), findsOneWidget);
  });

  testWidgets('a user going offline moves to the offline group', (
    tester,
  ) async {
    final (_, t) = await openUsers(tester);
    t.pushEvent(
      at(
        5,
        (e) => e.presenceChanged = PresenceChanged(
          user: PresentUser(userId: 'u_al'),
          online: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(rowsIn(tester), ['u_jo', 'dev:owner', 'u_al', 'u_bo']);
  });

  testWidgets('a moderator bans someone for the rest of the day', (
    tester,
  ) async {
    final (browser, t) = await openUsers(tester);
    final fetches = browser.count('GET /api/rooms/main/members');
    await openMember(tester, 'u_bo');
    expect(find.byKey(const Key('member-unban')), findsNothing);
    expect(
      find.ancestor(
        of: find.byKey(const Key('member-ban')),
        matching: find.byType(SingleChildScrollView),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('member-ban')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ban-rest-of-day')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('ban-confirm')));
    await tester.pumpAndSettle();
    final ban = t.sent.last.ban;
    expect(ban.target.userId, 'u_bo');
    expect(ban.untilRoomMidnight, isTrue);
    expect(ban.hasUntilUnixMs(), isFalse);
    t.pushResult(Result(commandId: t.sent.last.id, ban: BanResult()));
    t.pushEvent(
      at(
        5,
        (e) => e.banned = Banned(
          ban: BanInfo(target: BanTarget(userId: 'u_bo')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Banned until further notice'), findsOneWidget);
    expect(browser.count('GET /api/rooms/main/members'), fetches + 1);
    await openMember(tester, 'u_bo');
    await tester.tap(find.byKey(const Key('member-unban')));
    await tester.pumpAndSettle();
    expect(t.sent.last.unban.target.userId, 'u_bo');
    t.pushResult(Result(commandId: t.sent.last.id, unban: UnbanResult()));
    t.pushEvent(
      at(6, (e) => e.unbanned = Unbanned(target: BanTarget(userId: 'u_bo'))),
    );
    await tester.pumpAndSettle();
    expect(browser.count('GET /api/rooms/main/members'), fetches + 2);
  });

  testWidgets('a minutes ban sends an expiry', (tester) async {
    final (_, t) = await openUsers(tester);
    await openMember(tester, 'u_al');
    await tester.tap(find.byKey(const Key('member-ban')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('ban-minutes-field')), '5');
    await tester.tap(find.byKey(const Key('ban-confirm')));
    await tester.pumpAndSettle();
    final ban = t.sent.last.ban;
    expect(ban.untilRoomMidnight, isFalse);
    final ms = ban.untilUnixMs.toInt() - clock.now().millisecondsSinceEpoch;
    expect(ms, inInclusiveRange(4 * 60000, 5 * 60000));
    t.pushResult(Result(commandId: t.sent.last.id, ban: BanResult()));
    await tester.pumpAndSettle();
  });

  testWidgets(
    'role changes send only what changed and refetch on MemberChanged',
    (tester) async {
      final (browser, t) = await openUsers(tester);
      await openMember(tester, 'u_bo');
      await tester.tap(find.byKey(const Key('member-roles')));
      await tester.pumpAndSettle();
      final picker = find.byKey(const Key('role-picker'));
      expect(tester.widget<SegmentedButton<String>>(picker).selected, {
        'listener',
      });
      await tester.tap(find.descendant(of: picker, matching: find.text('dj')));
      await tester.pump();
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('override-skip')),
          matching: find.text('Allow'),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('role-save')));
      await tester.pumpAndSettle();
      expect(browser.bodies['PUT /api/rooms/main/members/u_bo']!.single, {
        'role': 'dj',
        'overrides': {'skip': true},
      });

      final before = browser.count('GET /api/rooms/main/members');
      t.pushEvent(
        Event(
          roomId: 'main',
          memberChanged: MemberChanged(userId: 'u_bo'),
        ),
      );
      await tester.pumpAndSettle();
      expect(browser.count('GET /api/rooms/main/members'), before + 1);
    },
  );

  testWidgets('demoting resets overrides to the new role', (tester) async {
    final (browser, _) = await openUsers(tester);
    await openMember(tester, 'u_al');
    await tester.tap(find.byKey(const Key('member-roles')));
    await tester.pumpAndSettle();
    final vote = find.byKey(const Key('override-vote'));
    expect(
      tester.widget<SegmentedButton<Object>>(vote).selected.single.toString(),
      contains('deny'),
    );
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('role-picker')),
        matching: find.text('listener'),
      ),
    );
    await tester.pump();
    expect(
      tester.widget<SegmentedButton<Object>>(vote).selected.single.toString(),
      contains('inherit'),
    );
    await tester.tap(find.descendant(of: vote, matching: find.text('Deny')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('role-save')));
    await tester.pumpAndSettle();
    expect(browser.bodies['PUT /api/rooms/main/members/u_al']!.single, {
      'role': 'listener',
      'overrides': {'vote': false},
    });
  });

  testWidgets('promoting keeps pending override edits', (tester) async {
    final (browser, _) = await openUsers(tester);
    await openMember(tester, 'u_bo');
    await tester.tap(find.byKey(const Key('member-roles')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('override-skip')),
        matching: find.text('Deny'),
      ),
    );
    await tester.pump();
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('role-picker')),
        matching: find.text('dj'),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('role-save')));
    await tester.pumpAndSettle();
    expect(browser.bodies['PUT /api/rooms/main/members/u_bo']!.single, {
      'role': 'dj',
      'overrides': {'skip': false},
    });
  });

  testWidgets('a forbidden roster is not retried', (tester) async {
    final (browser, t) = await openUsers(tester);
    browser.handlers['GET /api/rooms/main/members'] = (_) =>
        const ApiResponse(403, {'error': 'banned'});
    final before = browser.count('GET /api/rooms/main/members');
    t.pushEvent(
      at(
        5,
        (e) => e.banned = Banned(
          ban: BanInfo(target: BanTarget(userId: 'u_jo')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 30));
    expect(browser.count('GET /api/rooms/main/members'), before + 1);
    expect(find.byKey(const Key('member-u_bo')), findsNothing);
    expect(find.byKey(const Key('member-u_al')), findsOneWidget);
  });

  testWidgets('a MemberChanged for yourself refreshes your permissions', (
    tester,
  ) async {
    final (browser, t) = await openUsers(tester);
    final before = browser.count('GET /api/me');
    t.pushEvent(
      Event(
        roomId: 'main',
        memberChanged: MemberChanged(userId: 'u_jo'),
      ),
    );
    await tester.pumpAndSettle();
    expect(browser.count('GET /api/me'), greaterThan(before));
  });

  testWidgets('you can edit your own profile but not manage yourself', (
    tester,
  ) async {
    final (browser, _) = await openUsers(tester);
    await openMember(tester, 'u_jo');
    expect(find.byKey(const Key('member-ban')), findsNothing);
    expect(find.byKey(const Key('member-roles')), findsNothing);
    await tester.tap(find.byKey(const Key('member-editProfile')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('profile-description')),
      '  hello  ',
    );
    await tester.ensureVisible(find.byKey(const Key('profile-save')));
    await tester.tap(find.byKey(const Key('profile-save')));
    await tester.pumpAndSettle();
    final body = browser.bodies['PUT /api/me/profile']!.single!;
    expect(body, {'description': 'hello'});
  });

  testWidgets('people without a membership have no actions', (tester) async {
    await openUsers(tester);
    await openMember(tester, 'dev:owner');
    expect(find.text('Olive'), findsWidgets);
    for (final a in ['ban', 'unban', 'roles', 'editProfile']) {
      expect(find.byKey(Key('member-$a')), findsNothing);
    }
  });

  testWidgets('you can share your ratings from your profile', (tester) async {
    final (browser, _) = await openUsers(tester);
    await openMember(tester, 'u_jo');
    await tester.tap(find.byKey(const Key('member-editProfile')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('profile-public-ratings')));
    await tester.tap(find.byKey(const Key('profile-public-ratings')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('profile-save')));
    await tester.tap(find.byKey(const Key('profile-save')));
    await tester.pumpAndSettle();
    final body = browser.bodies['PUT /api/me/profile']!.single!;
    expect(body, {'publicRatings': true});
  });

  testWidgets('toast preferences save on this device without Save', (
    tester,
  ) async {
    final (browser, _) = await openUsers(tester);
    await openMember(tester, 'u_jo');
    await tester.tap(find.byKey(const Key('member-editProfile')));
    await tester.pumpAndSettle();
    final presence = find.byKey(const Key('toast-pref-presence'));
    await tester.ensureVisible(presence);
    expect(tester.widget<CheckboxListTile>(presence).value, isTrue);
    await tester.tap(presence);
    await tester.pumpAndSettle();
    expect(tester.widget<CheckboxListTile>(presence).value, isFalse);
    expect(browser.settings[toastPrefsSetting], 'presence');
    await tester.tap(find.byKey(const Key('toast-pref-skip')));
    await tester.pumpAndSettle();
    expect(browser.settings[toastPrefsSetting], 'skip,presence');
    await tester.tap(presence);
    await tester.tap(find.byKey(const Key('toast-pref-skip')));
    await tester.pumpAndSettle();
    expect(browser.settings.containsKey(toastPrefsSetting), isFalse);
    expect(browser.bodies['PUT /api/me/profile'], isNull);
  });

  testWidgets('a moderator can remove a member\'s picture', (tester) async {
    final (browser, _) = await openUsers(
      tester,
      also: (b) =>
          b.handlers['DELETE /api/rooms/main/members/u_bo/picture'] = (_) =>
              const ApiResponse(200, {'avatar': 'mic:pink'}),
    );
    await openMember(tester, 'u_al');
    expect(find.byKey(const Key('member-removePicture')), findsNothing);
    Navigator.of(tester.element(find.text('Alice').last)).pop();
    await tester.pumpAndSettle();
    await openMember(tester, 'u_bo');
    await tester.tap(find.byKey(const Key('member-removePicture')));
    await tester.pumpAndSettle();
    expect(find.text("Remove Bob's picture?"), findsOneWidget);
    await tester.tap(find.byKey(const Key('remove-picture-confirm')));
    await tester.pumpAndSettle();
    expect(browser.count('DELETE /api/rooms/main/members/u_bo/picture'), 1);
  });

  testWidgets('you can choose, frame and save a picture', (tester) async {
    final (browser, _) = await openUsers(
      tester,
      also: (b) {
        b.avatar = 'bolt:teal';
        b.nextPick = PickedFile('me.png', 'image/png', onePixelPng);
        b.handlers['POST /api/me/picture'] = (_) => const ApiResponse(200, {
          'avatar': 'pic:0123456789abcdef:bolt:teal',
        });
      },
    );
    await openMember(tester, 'u_jo');
    await tester.tap(find.byKey(const Key('member-editProfile')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('avatar-drop-zone')), findsNothing);
    await tester.tap(find.byKey(const Key('avatar-choose')));
    await settleReal(tester);
    expect(browser.picks, [false]);
    expect(find.byType(PictureCropper), findsOneWidget);
    await tester.drag(
      find.byKey(const Key('avatar-zoom')),
      const Offset(60, 0),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('profile-save')));
    await tester.tap(find.byKey(const Key('profile-save')));
    await settleReal(tester);
    final body = browser.bodies['POST /api/me/picture']!.single!;
    expect(body['data'], isA<String>());
    expect(browser.count('PUT /api/me/profile'), 0);
  });

  testWidgets('an unreadable file shows an inline error', (tester) async {
    await openUsers(
      tester,
      also: (b) => b.nextPick = PickedFile(
        'holiday.heic',
        'image/heic',
        Uint8List.fromList(List.filled(64, 7)),
      ),
    );
    await openMember(tester, 'u_jo');
    await tester.tap(find.byKey(const Key('member-editProfile')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('avatar-camera')));
    await settleReal(tester);
    expect(find.byKey(const Key('avatar-error')), findsOneWidget);
    expect(find.byType(PictureCropper), findsNothing);
  });

  testWidgets('a file over 10 MB is refused before it is read', (tester) async {
    await openUsers(
      tester,
      also: (b) => b.nextPick = PickedFile(
        'huge.jpg',
        'image/jpeg',
        Uint8List(0),
        size: maxPictureBytes + 1,
      ),
    );
    await openMember(tester, 'u_jo');
    await tester.tap(find.byKey(const Key('member-editProfile')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('avatar-choose')));
    await settleReal(tester);
    expect(
      find.text('huge.jpg is over 10 MB. Try a smaller image.'),
      findsOneWidget,
    );
  });

  testWidgets('you can remove your picture and keep your icon', (tester) async {
    final (browser, _) = await openUsers(
      tester,
      also: (b) {
        b.avatar = 'pic:0123456789abcdef:bolt:teal';
        b.handlers['DELETE /api/me/picture'] = (_) =>
            const ApiResponse(200, {'avatar': 'bolt:teal'});
      },
    );
    await openMember(tester, 'u_jo');
    await tester.tap(find.byKey(const Key('member-editProfile')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('avatar-remove')));
    await tester.pumpAndSettle();
    expect(find.text('Keep picture'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('profile-save')));
    await tester.tap(find.byKey(const Key('profile-save')));
    await tester.pumpAndSettle();
    expect(browser.count('DELETE /api/me/picture'), 1);
    expect(browser.count('PUT /api/me/profile'), 0);
  });

  testWidgets('on a PC you can drop or paste a picture', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final (browser, _) = await openUsers(tester);
    await openMember(tester, 'u_jo');
    await tester.tap(find.byKey(const Key('member-editProfile')));
    await tester.pumpAndSettle();
    expect(find.text('Drop an image here'), findsOneWidget);
    browser.dragging.add(true);
    await settleReal(tester);
    expect(find.text('Drop to use it'), findsOneWidget);
    browser.dragging.add(false);
    browser.drops.add(PickedFile('pasted.png', 'image/png', onePixelPng));
    await settleReal(tester);
    expect(find.byType(PictureCropper), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });
}
