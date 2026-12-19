import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/platform/browser.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app.dart';
import '../support/fakes.dart';

const _manage = {
  'ban': true,
  'edit': true,
  'roles': ['listener', 'dj'],
  'grantable': ['skip', 'vote'],
};

const _members = ApiResponse(200, {
  'members': [
    {'userId': 'u_jo', 'name': 'jo', 'role': 'moderator', 'permissions': []},
    {
      'userId': 'u_al',
      'name': 'Alice',
      'role': 'dj',
      'description': 'Mostly 80s synth',
      'permissions': [],
      'overrides': {'vote': false},
      'manage': _manage,
    },
    {
      'userId': 'u_bo',
      'name': 'Bob',
      'avatar': 'pic:0123456789abcdef:mic:pink',
      'role': 'listener',
      'permissions': [],
      'manage': {
        'ban': true,
        'edit': true,
        'roles': ['listener', 'dj'],
        'grantable': ['skip'],
      },
    },
    {
      'userId': 'u_ex',
      'name': 'Exie',
      'former': true,
      'permissions': [],
      'manage': {'ban': true},
    },
    {'userId': 'u_tv', 'name': 'Telly', 'role': 'listener', 'display': true},
  ],
});

void main() {
  void wide(WidgetTester tester) {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  void narrow(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<(FakeBrowser, FakeTransport)> openMembers(
    WidgetTester tester, {
    String query = '',
    void Function(FakeBrowser)? setUp,
  }) async {
    final browser = await pumpApp(
      tester,
      at: '/admin/main?section=members$query',
      setUp: (b) {
        b.serverOwner = true;
        b.handlers['GET /api/rooms/main/members'] = (_) => _members;
        for (final u in ['u_al', 'u_bo']) {
          b.handlers['PUT /api/rooms/main/members/$u'] = (_) =>
              const ApiResponse(204);
          b.handlers['DELETE /api/rooms/main/members/$u'] = (_) =>
              const ApiResponse(204);
        }
        setUp?.call(b);
      },
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final t = browser.transports.single;
    await goLive(tester, t);
    await tester.pumpAndSettle();
    return (browser, t);
  }

  List<String> rows(WidgetTester tester) => [
    for (final e in tester.widgetList<ListTile>(find.byType(ListTile)))
      if (e.key case ValueKey<String>(:final value)
          when value.startsWith('admin-member-u_'))
        value.substring('admin-member-'.length),
  ];

  Future<void> pick(WidgetTester tester, String user) async {
    await tester.tap(find.byKey(Key('admin-member-$user')));
    await tester.pumpAndSettle();
  }

  Future<void> tapIn(WidgetTester tester, String key, String label) async {
    await tester.tap(
      find.descendant(of: find.byKey(Key(key)), matching: find.text(label)),
    );
    await tester.pump();
  }

  testWidgets('People sections follow the permissions', (tester) async {
    wide(tester);
    final browser = await pumpApp(
      tester,
      at: '/admin/main',
      setUp: (b) => b.member('main', ['manage_members']),
    );
    await tester.pumpAndSettle();
    await goLive(tester, browser.transports.single);
    expect(find.byKey(const Key('admin-section-members')), findsOneWidget);
    expect(find.byKey(const Key('admin-section-joinRequests')), findsNothing);
    expect(find.byKey(const Key('admin-section-theme')), findsNothing);
  });

  testWidgets('an inviter gets only Join requests', (tester) async {
    wide(tester);
    final browser = await pumpApp(
      tester,
      at: '/admin/main',
      setUp: (b) {
        b.member('main', ['invite']);
        b.handlers['GET /api/rooms/main/join-requests'] = (_) =>
            const ApiResponse(200, {
              'requests': [
                {'userId': 'u_new', 'name': 'Newbie', 'id': 7},
              ],
            });
        b.handlers['POST /api/rooms/main/join-requests/u_new'] = (_) =>
            const ApiResponse(204);
      },
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('admin-section-joinRequests')), findsOneWidget);
    expect(find.byKey(const Key('admin-section-members')), findsNothing);
    expect(find.text('Newbie'), findsOneWidget);
    expect(find.text('Waiting to join'), findsNothing);
    await tester.tap(find.byKey(const Key('approve-u_new')));
    await tester.pumpAndSettle();
    expect(browser.count('POST /api/rooms/main/join-requests/u_new'), 1);
    await goLive(tester, browser.transports.single);
  });

  testWidgets('the room menu offers Admin to inviters', (tester) async {
    final browser = await pumpApp(
      tester,
      setUp: (b) => b.member('main', ['invite']),
    );
    await tester.pumpAndSettle();
    await goLive(tester, browser.transports.single);
    await tester.tap(find.byKey(const Key('room-menu')));
    await tester.pumpAndSettle();
    expect(find.text('Admin ↗'), findsOneWidget);
  });

  testWidgets('lists members, searches and filters by role', (tester) async {
    wide(tester);
    final (_, t) = await openMembers(tester);
    expect(rows(tester), ['u_al', 'u_bo', 'u_ex', 'u_jo']);
    expect(find.text('Telly'), findsNothing);

    await tester.tap(find.byKey(const Key('admin-members-filter-dj')));
    await tester.pumpAndSettle();
    expect(rows(tester), ['u_al']);

    t.pushEvent(
      Event(
        roomId: 'main',
        seq: Int64(2),
        banned: Banned(
          ban: BanInfo(target: BanTarget(userId: 'u_bo')),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('admin-members-filter-banned')));
    await tester.pumpAndSettle();
    expect(rows(tester), ['u_bo']);

    await tester.tap(find.byKey(const Key('admin-members-filter-all')));
    await tester.enterText(
      find.byKey(const Key('admin-members-search')),
      'ALI',
    );
    await tester.pumpAndSettle();
    expect(rows(tester), ['u_al']);
  });

  testWidgets('the deep link opens that member beside the list', (
    tester,
  ) async {
    wide(tester);
    await openMembers(tester, query: '&user=u_al');
    expect(find.byKey(const Key('admin-member-detail-u_al')), findsOneWidget);
    expect(find.text('Mostly 80s synth'), findsOneWidget);
    expect(rows(tester), hasLength(4));
    await pick(tester, 'u_bo');
    expect(find.byKey(const Key('admin-member-detail-u_bo')), findsOneWidget);
  });

  testWidgets('a phone shows the member as a page with a way back', (
    tester,
  ) async {
    narrow(tester);
    await openMembers(tester, query: '&user=u_bo');
    expect(find.byKey(const Key('admin-member-detail-u_bo')), findsOneWidget);
    expect(rows(tester), isEmpty);
    await tester.tap(find.byKey(const Key('admin-member-back')));
    await tester.pumpAndSettle();
    expect(rows(tester), hasLength(4));
  });

  testWidgets('someone who left shows as not a member', (tester) async {
    wide(tester);
    await openMembers(tester, query: '&user=u_gone');
    expect(find.byKey(const Key('admin-member-missing')), findsOneWidget);
  });

  testWidgets('role changes send only what changed', (tester) async {
    wide(tester);
    final (browser, _) = await openMembers(tester, query: '&user=u_bo');
    await tapIn(tester, 'role-picker', 'dj');
    await tapIn(tester, 'override-skip', 'Allow');
    await tester.tap(find.byKey(const Key('role-save')));
    await tester.pumpAndSettle();
    expect(browser.bodies['PUT /api/rooms/main/members/u_bo']!.single, {
      'role': 'dj',
      'overrides': {'skip': true},
    });
  });

  testWidgets('demoting resets overrides to the new role', (tester) async {
    wide(tester);
    final (browser, _) = await openMembers(tester, query: '&user=u_al');
    final vote = find.byKey(const Key('override-vote'));
    expect(
      tester.widget<SegmentedButton<Object>>(vote).selected.single.toString(),
      contains('deny'),
    );
    await tapIn(tester, 'role-picker', 'listener');
    expect(
      tester.widget<SegmentedButton<Object>>(vote).selected.single.toString(),
      contains('inherit'),
    );
    await tapIn(tester, 'override-vote', 'Deny');
    await tester.tap(find.byKey(const Key('role-save')));
    await tester.pumpAndSettle();
    expect(browser.bodies['PUT /api/rooms/main/members/u_al']!.single, {
      'role': 'listener',
      'overrides': {'vote': false},
    });
  });

  testWidgets('pending edits survive another member changing', (tester) async {
    wide(tester);
    final (browser, t) = await openMembers(tester, query: '&user=u_bo');
    await tapIn(tester, 'override-skip', 'Deny');
    t.pushEvent(
      Event(
        roomId: 'main',
        memberChanged: MemberChanged(userId: 'u_al'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('role-save')));
    await tester.pumpAndSettle();
    expect(browser.bodies['PUT /api/rooms/main/members/u_bo']!.single, {
      'overrides': {'skip': false},
    });
  });

  testWidgets('ban and lift ban go over the room connection', (tester) async {
    wide(tester);
    final (_, t) = await openMembers(tester, query: '&user=u_bo');
    await tester.tap(find.byKey(const Key('admin-member-ban')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ban-indefinitely')));
    await tester.tap(find.byKey(const Key('ban-confirm')));
    await tester.pumpAndSettle();
    expect(t.sent.last.ban.target.userId, 'u_bo');
    t.pushResult(Result(commandId: t.sent.last.id, ban: BanResult()));
    t.pushEvent(
      Event(
        roomId: 'main',
        seq: Int64(2),
        banned: Banned(ban: t.sent.last.ban.toBanInfo()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('admin-member-unban')));
    await tester.pumpAndSettle();
    expect(t.sent.last.unban.target.userId, 'u_bo');
    t.pushResult(Result(commandId: t.sent.last.id, unban: UnbanResult()));
    await tester.pumpAndSettle();
  });

  testWidgets('remove from room confirms, calls the server, then deselects', (
    tester,
  ) async {
    wide(tester);
    final (browser, _) = await openMembers(tester, query: '&user=u_bo');
    await tester.tap(find.byKey(const Key('admin-member-remove')));
    await tester.pumpAndSettle();
    expect(find.text('Remove Bob from the room?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('remove-member-confirm')));
    await tester.pumpAndSettle();
    expect(browser.count('DELETE /api/rooms/main/members/u_bo'), 1);
    expect(find.byKey(const Key('admin-member-detail-u_bo')), findsNothing);
  });

  testWidgets('former members and yourself cannot be removed', (tester) async {
    wide(tester);
    await openMembers(tester, query: '&user=u_ex');
    expect(find.byKey(const Key('admin-member-remove')), findsNothing);
    expect(find.byKey(const Key('role-picker')), findsNothing);
    expect(find.byKey(const Key('admin-member-ban')), findsOneWidget);
    await pick(tester, 'u_jo');
    expect(find.byKey(const Key('admin-member-remove')), findsNothing);
    expect(find.byKey(const Key('admin-member-unmanageable')), findsNothing);
  });

  testWidgets('remove picture is offered for uploaded pictures', (
    tester,
  ) async {
    wide(tester);
    final (browser, _) = await openMembers(
      tester,
      query: '&user=u_bo',
      setUp: (b) =>
          b.handlers['DELETE /api/rooms/main/members/u_bo/picture'] = (_) =>
              const ApiResponse(200, {'avatar': null}),
    );
    await tester.tap(find.byKey(const Key('admin-member-remove-picture')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('remove-picture-confirm')));
    await tester.pumpAndSettle();
    expect(browser.count('DELETE /api/rooms/main/members/u_bo/picture'), 1);
  });
}

extension on Ban {
  BanInfo toBanInfo() => BanInfo(target: target);
}
