import 'package:clock/clock.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/platform/browser.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:material_ui/material_ui.dart' show SegmentedButton;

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

Future<(FakeBrowser, FakeTransport)> openUsers(WidgetTester tester) async {
  final browser = await pumpApp(
    tester,
    setUp: (b) {
      b.handlers['GET /api/rooms/main/members'] = (_) => _members;
      b.handlers['PUT /api/rooms/main/members/u_bo'] = (_) =>
          const ApiResponse(204);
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
  await tester.pump();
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
    final (_, t) = await openUsers(tester);
    await openMember(tester, 'u_bo');
    expect(find.byKey(const Key('member-unban')), findsNothing);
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
    await openMember(tester, 'u_bo');
    await tester.tap(find.byKey(const Key('member-unban')));
    await tester.pumpAndSettle();
    expect(t.sent.last.unban.target.userId, 'u_bo');
    t.pushResult(Result(commandId: t.sent.last.id, unban: UnbanResult()));
    await tester.pumpAndSettle();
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
    await tester.tap(find.byKey(const Key('profile-save')));
    await tester.pumpAndSettle();
    final body = browser.bodies['PUT /api/me/profile']!.single!;
    expect(body['description'], 'hello');
    expect(body['name'], 'jo');
  });

  testWidgets('people without a membership have no actions', (tester) async {
    await openUsers(tester);
    await openMember(tester, 'dev:owner');
    expect(find.text('Olive'), findsWidgets);
    for (final a in ['ban', 'unban', 'roles', 'editProfile']) {
      expect(find.byKey(Key('member-$a')), findsNothing);
    }
  });
}
