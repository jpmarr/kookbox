import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/domain/policy.dart';
import 'package:kookbox_client/features/admin/admin_page.dart';
import 'package:kookbox_client/platform/browser.dart';
import 'package:kookbox_client/protocol/protocol.dart' as pb;
import 'package:material_ui/material_ui.dart';

import '../support/app.dart';
import '../support/fakes.dart';

const _members = ApiResponse(200, {
  'members': [
    {'userId': 'u_jo', 'name': 'Jo', 'role': 'owner', 'permissions': []},
    {'userId': 'u_bo', 'name': 'Bob', 'role': 'listener', 'permissions': []},
    {'userId': 'u_cl', 'name': 'Cleo', 'role': 'dj', 'permissions': []},
  ],
});

pb.ScopedPolicy _room(String perm, String legacy) => pb.ScopedPolicy(
  permission: perm,
  roomDefault: true,
  spec: rulesToProto(parseLegacy(legacy)),
);

final _policies = [
  for (final p in quotaPermissions) _room(p, ';;allow'),
  pb.ScopedPolicy(
    permission: 'request_track',
    role: 'listener',
    spec: rulesToProto(
      parseLegacy(
        'Mon-Fri;08:00-17:29;allow,2,60|;;allow|Mon-Fri;00:00-07:59;deny',
      ),
    ),
  ),
  pb.ScopedPolicy(
    permission: 'skip',
    userId: 'u_cl',
    spec: rulesToProto(parseLegacy(';;deny')),
  ),
];

pb.PolicyPreview _preview(String user) => pb.PolicyPreview(
  role: user == 'u_bo' ? 'listener' : 'owner',
  window: pb.PolicyWindow(
    windows: [
      pb.PermissionWindow(
        permission: 'request_track',
        allowed: true,
        limited: user == 'u_bo',
        remaining: 1,
        limit: 2,
        windowMinutes: 60,
      ),
      pb.PermissionWindow(permission: 'request_album', allowed: true),
      pb.PermissionWindow(permission: 'vote', allowed: true),
      pb.PermissionWindow(permission: 'skip'),
    ],
  ),
  sources: user == 'u_bo'
      ? ['role', 'room', 'room', '']
      : ['room', 'room', 'room', 'room'],
);

void main() {
  void wide(WidgetTester tester) {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<(FakeBrowser, FakeTransport)> open(
    WidgetTester tester, {
    List<pb.ScopedPolicy>? policies,
  }) async {
    wide(tester);
    final browser = await pumpApp(
      tester,
      at: '/admin/main?section=quotas',
      setUp: (b) {
        b.serverOwner = true;
        b.userId = 'u_jo';
        b.handlers['GET /api/rooms/main/members'] = (_) => _members;
      },
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final t = browser.transports.single;
    t.answer = (c) => c.hasGetPolicies()
        ? pb.Result(
            getPolicies: pb.GetPoliciesResult(
              policies: policies ?? _policies,
              timeZone: 'Europe/London',
              nowLocal: '2026-12-18T15:12',
              preview: c.getPolicies.previewUserId.isEmpty
                  ? null
                  : _preview(c.getPolicies.previewUserId),
            ),
          )
        : c.hasSetPolicy()
        ? pb.Result(setPolicy: pb.SetPolicyResult())
        : null;
    await goLive(tester, t);
    await tester.pumpAndSettle();
    return (browser, t);
  }

  Future<void> tap(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  String legacy(WidgetTester tester) => tester
      .widget<TextField>(find.byKey(const Key('policy-legacy')))
      .controller!
      .text;

  bool enabled(WidgetTester tester, String key) =>
      tester.widget<ButtonStyleButton>(find.byKey(Key(key))).enabled;

  testWidgets('shows only with manage_room', (tester) async {
    wide(tester);
    final browser = await pumpApp(
      tester,
      at: '/admin/main',
      setUp: (b) => b.member('main', ['manage_members']),
    );
    await tester.pumpAndSettle();
    await goLive(tester, browser.transports.single);
    expect(find.byKey(const Key('admin-section-quotas')), findsNothing);
  });

  testWidgets('loads the room default, roles and people', (tester) async {
    await open(tester);
    expect(find.text('Times in Europe/London'), findsOneWidget);
    expect(find.byKey(const Key('policy-user-u_cl')), findsOneWidget);
    expect(legacy(tester), ';;allow');
    expect(find.byKey(const Key('policy-now')), findsOneWidget);

    await tap(tester, 'policy-role-listener');
    expect(
      legacy(tester),
      'Mon-Fri;08:00-17:29;allow,2,60|;;allow|Mon-Fri;00:00-07:59;disallow',
    );
    expect(find.text('2 / hour'), findsWidgets);
    expect(find.byKey(const Key('policy-rule-2')), findsOneWidget);

    await tap(tester, 'policy-role-dj');
    expect(find.byKey(const Key('policy-inherited')), findsOneWidget);
    expect(legacy(tester), '');
  });

  testWidgets('editing a rule updates the legacy string and saves', (
    tester,
  ) async {
    final (_, t) = await open(tester);
    expect(enabled(tester, 'policy-save'), isFalse);
    await tap(tester, 'policy-perm-skip');
    await tester.tap(find.byKey(const Key('policy-rule-0-effect')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Allow N per').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('policy-rule-0-count')), '3');
    await tester.enterText(find.byKey(const Key('policy-rule-0-window')), '30');
    await tester.pumpAndSettle();
    expect(legacy(tester), ';;allow,3,30');
    expect(find.text('3 / 30 min'), findsWidgets);

    await tap(tester, 'policy-rule-0-day-0');
    expect(legacy(tester), 'Mon,Tue,Wed,Thu,Fri,Sat;;allow,3,30');

    await tap(tester, 'policy-save');
    final c = t.sent.lastWhere((c) => c.hasSetPolicy()).setPolicy;
    expect(c.permission, 'skip');
    expect(c.roomDefault, isTrue);
    expect(
      formatLegacy(rulesFromProto(c.spec)),
      'Mon,Tue,Wed,Thu,Fri,Sat;;allow,3,30',
    );
    expect(enabled(tester, 'policy-save'), isFalse);
  });

  testWidgets('a pasted legacy string replaces the rules', (tester) async {
    await open(tester);
    await tap(tester, 'policy-role-dj');
    await tester.enterText(
      find.byKey(const Key('policy-legacy')),
      'Funday;;allow',
    );
    await tap(tester, 'policy-legacy-apply');
    expect(find.textContaining('unknown day'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('policy-legacy')),
      'Sat,Sun;;allowed|;;disallow',
    );
    await tap(tester, 'policy-legacy-apply');
    expect(find.byKey(const Key('policy-inherited')), findsNothing);
    expect(find.byKey(const Key('policy-rule-1')), findsOneWidget);
    expect(legacy(tester), 'Sun,Sat;;allow|;;disallow');
    expect(find.text('Role: DJ •'), findsOneWidget);
  });

  testWidgets('emptying a role clears it; the room default cannot be emptied', (
    tester,
  ) async {
    final (_, t) = await open(tester);
    await tap(tester, 'policy-role-listener');
    await tap(tester, 'policy-inherit');
    expect(find.byKey(const Key('policy-inherited')), findsOneWidget);
    await tap(tester, 'policy-room');
    await tap(tester, 'policy-rule-0-delete');
    await tap(tester, 'policy-save');
    expect(find.byKey(const Key('policy-error')), findsOneWidget);
    expect(t.sent.where((c) => c.hasSetPolicy()), isEmpty);

    await tap(tester, 'policy-discard');
    await tap(tester, 'policy-role-listener');
    await tap(tester, 'policy-inherit');
    await tap(tester, 'policy-save');
    final c = t.sent.lastWhere((c) => c.hasSetPolicy()).setPolicy;
    expect((c.role, c.clear_22), ('listener', true));
  });

  testWidgets('a person can be given their own rules', (tester) async {
    final (_, t) = await open(tester);
    await tap(tester, 'policy-add-person');
    await tap(tester, 'policy-add-u_bo');
    expect(find.textContaining('follows the Listener role'), findsOneWidget);
    await tap(tester, 'policy-copy-inherited');
    expect(find.byKey(const Key('policy-rule-2')), findsOneWidget);
    await tap(tester, 'policy-save');
    final c = t.sent.lastWhere((c) => c.hasSetPolicy()).setPolicy;
    expect(
      (c.userId, c.permission, c.spec.rules.length),
      ('u_bo', 'request_track', 3),
    );
  });

  testWidgets('previews a person through the chain', (tester) async {
    await open(tester);
    expect(find.byKey(const Key('policy-preview')), findsOneWidget);
    await tester.tap(find.byKey(const Key('policy-preview-person')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bob').last);
    await tester.pumpAndSettle();
    expect(find.text('1 of 2 / hour left'), findsOneWidget);
    expect(find.text('No permission'), findsOneWidget);
    expect(find.text('Listener role'), findsOneWidget);
  });

  testWidgets('a field left invalid blocks Save', (tester) async {
    final (_, t) = await open(tester);
    await tap(tester, 'policy-add-rule');
    await tester.enterText(
      find.byKey(const Key('policy-rule-1-from')),
      '25:00',
    );
    await tester.pump();
    await tap(tester, 'policy-save');
    expect(find.text('Fix the highlighted fields first'), findsOneWidget);
    expect(t.sent.where((c) => c.hasSetPolicy()), isEmpty);

    await tester.enterText(
      find.byKey(const Key('policy-rule-1-from')),
      '22:00',
    );
    await tester.pump();
    await tap(tester, 'policy-save');
    final c = t.sent.lastWhere((c) => c.hasSetPolicy()).setPolicy;
    expect(formatLegacy(rulesFromProto(c.spec)), ';;allow|;22:00-23:59;allow');
  });

  testWidgets('saving refreshes the default preview', (tester) async {
    final (_, t) = await open(tester);
    int previews() => t.sent
        .where(
          (c) => c.hasGetPolicies() && c.getPolicies.previewUserId == 'u_jo',
        )
        .length;
    final before = previews();
    await tap(tester, 'policy-add-rule');
    await tap(tester, 'policy-save');
    expect(previews(), before + 1);
  });

  testWidgets('a limited rule fits a phone', (tester) async {
    await open(tester);
    tester.view.physicalSize = const Size(390, 800);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('policy-rule-0-effect')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('policy-rule-0-effect')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Allow N per').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('policy-rule-0-window')), findsOneWidget);
  });

  testWidgets('leaving with unsaved rules asks first', (tester) async {
    await open(tester);
    await tap(tester, 'policy-add-rule');
    final leaving = confirmLeavingAdmin(
      tester.element(find.byKey(const Key('policy-section'))),
    );
    await tester.pumpAndSettle();
    expect(find.text("The quota rules haven't been saved."), findsOneWidget);
    await tap(tester, 'admin-discard');
    expect(await leaving, isTrue);
  });
}
