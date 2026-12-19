import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/platform/browser.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app.dart';
import '../support/fakes.dart';

ApiResponse ceremony(String id) => ApiResponse(200, {
  'ceremony': id,
  'options': {'challenge': 'Y2hhbGxlbmdl', 'id': id},
  'expiresAt': clock.now().add(const Duration(minutes: 5)).toIso8601String(),
  'serverNow': clock.now().toIso8601String(),
});

void serveSignIn(FakeBrowser b) {
  var n = 0;
  b.on('POST /api/passkey/begin', (_) => ceremony('in${++n}'));
}

void main() {
  group('passkey sign-in', () {
    testWidgets('signs in with a prefetched ceremony', (tester) async {
      final browser = await pumpApp(
        tester,
        name: null,
        devAuth: false,
        at: '/signin',
        setUp: (b) {
          serveSignIn(b);
          b.on('POST /api/passkey/finish', (body) {
            b.name = 'Lee';
            b.member('main', ['join']);
            return const ApiResponse(200, {'userId': 'u_Lee', 'name': 'Lee'});
          });
        },
      );
      await tester.pump();
      expect(browser.count('POST /api/passkey/begin'), 1);
      await tester.tap(find.byKey(const Key('passkey-signin')));
      await tester.pumpAndSettle();
      expect(browser.passkeyOptions.single['id'], 'in1');
      final sent = browser.bodies['POST /api/passkey/finish']!.single!;
      expect(sent['ceremony'], 'in1');
      expect(sent['credential'], {'id': 'cred', 'used': true});
      expect(sent['label'], 'Test');
      expect(sent['replace'], false);
      expect(roomTitle('main'), findsOneWidget);
      expect(browser.count('POST /api/passkey/begin'), 1);
      await goLive(tester, browser.transports.single);
    });

    testWidgets('is hidden when the server has passkeys off', (tester) async {
      final browser = await pumpApp(
        tester,
        name: null,
        devAuth: false,
        at: '/signin',
      );
      await tester.pump();
      expect(browser.count('POST /api/passkey/begin'), 1);
      expect(find.byKey(const Key('passkey-signin')), findsNothing);
      await tester.pump(const Duration(seconds: 12));
      expect(browser.count('POST /api/passkey/begin'), 1);
    });

    testWidgets('reports a session the browser did not keep', (tester) async {
      await pumpApp(
        tester,
        name: null,
        devAuth: false,
        at: '/signin',
        setUp: (b) {
          serveSignIn(b);
          b.on(
            'POST /api/passkey/finish',
            (_) => const ApiResponse(200, {'userId': 'u_Lee', 'name': 'Lee'}),
          );
        },
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('passkey-signin')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining("this browser didn't keep the session"),
        findsOneWidget,
      );
    });

    testWidgets('is hidden when the browser cannot use passkeys', (
      tester,
    ) async {
      final browser = await pumpApp(
        tester,
        name: null,
        devAuth: false,
        at: '/signin',
        setUp: (b) {
          serveSignIn(b);
          b.passkeysSupported = false;
        },
      );
      await tester.pump();
      expect(browser.count('POST /api/passkey/begin'), 0);
      expect(find.byKey(const Key('passkey-signin')), findsNothing);
    });

    testWidgets('a cancelled prompt says nothing and fetches a new ceremony', (
      tester,
    ) async {
      final browser = await pumpApp(
        tester,
        name: null,
        devAuth: false,
        at: '/signin',
        setUp: (b) {
          serveSignIn(b);
          b.passkeyError = const PasskeyException(PasskeyFailure.cancelled);
        },
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('passkey-signin')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('passkey-error')), findsNothing);
      expect(browser.count('POST /api/passkey/finish'), 0);
      expect(browser.count('POST /api/passkey/begin'), 2);
      browser.passkeyError = null;
      await tester.tap(find.byKey(const Key('passkey-signin')));
      await tester.pumpAndSettle();
      expect(browser.passkeyOptions.last['id'], 'in2');
    });

    testWidgets('an unknown passkey is reported', (tester) async {
      await pumpApp(
        tester,
        name: null,
        devAuth: false,
        at: '/signin',
        setUp: (b) {
          serveSignIn(b);
          b.on(
            'POST /api/passkey/finish',
            (_) => const ApiResponse(400, {'error': 'passkey not recognised'}),
          );
        },
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('passkey-signin')));
      await tester.pumpAndSettle();
      expect(
        find.text("That passkey didn't work here. Try again."),
        findsOneWidget,
      );
      expect(find.byKey(const Key('passkey-signin')), findsOneWidget);
    });

    testWidgets('asks before replacing a signed-in session', (tester) async {
      final browser = await pumpApp(
        tester,
        name: 'Olive',
        devAuth: false,
        at: '/signin',
        setUp: (b) {
          serveSignIn(b);
          b.on('POST /api/passkey/finish', (_) {
            b.name = 'Lee';
            return const ApiResponse(200, {'userId': 'u_Lee', 'name': 'Lee'});
          });
        },
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('passkey-signin')));
      await tester.pumpAndSettle();
      expect(find.text('Switch account?'), findsOneWidget);
      expect(browser.passkeyOptions, isEmpty);
      await tester.tap(find.byKey(const Key('replace-session')));
      await tester.pumpAndSettle();
      final sent = browser.bodies['POST /api/passkey/finish']!.single!;
      expect(sent['replace'], true);
      expect(sent['as'], 'u_Olive');
      await goLive(tester, browser.transports.last);
    });
  });

  group('my devices', () {
    Future<FakeBrowser> openSheet(
      WidgetTester tester, {
      void Function(FakeBrowser)? setUp,
    }) async {
      final browser = await pumpApp(
        tester,
        setUp: (b) {
          b
            ..passkeys = true
            ..member('main', ['join']);
          var n = 0;
          b.on(
            'POST /api/me/passkeys/register/begin',
            (_) => ceremony('reg${++n}'),
          );
          b.on(
            'GET /api/me/devices',
            (_) => ApiResponse(200, {
              'devices': [
                {'id': 'd1', 'label': 'Mac', 'current': true},
                {
                  'id': 'd2',
                  'label': 'iPhone',
                  'lastSeenAt': clock
                      .now()
                      .subtract(const Duration(hours: 3))
                      .toIso8601String(),
                },
              ],
            }),
          );
          b.on(
            'GET /api/me/passkeys',
            (_) => const ApiResponse(200, {
              'passkeys': [
                {'id': 'pk1', 'name': 'iCloud Keychain'},
                {
                  'id': 'pk9',
                  'name': 'Old laptop',
                  'otherAddress': 'localhost',
                },
              ],
            }),
          );
          setUp?.call(b);
        },
      );
      await tester.pumpAndSettle();
      await goLive(tester, browser.transports.single);
      await tester.tap(find.byKey(const Key('room-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('My devices & passkeys'));
      await tester.pumpAndSettle();
      return browser;
    }

    testWidgets('lists devices and passkeys', (tester) async {
      await openSheet(tester);
      expect(find.text('This device'), findsOneWidget);
      expect(find.text('Last seen 3 h ago'), findsOneWidget);
      expect(find.byKey(const Key('revoke-d1')), findsNothing);
      expect(find.byKey(const Key('revoke-d2')), findsOneWidget);
      expect(find.text('iCloud Keychain'), findsOneWidget);
      expect(
        find.text("Made for localhost · can't sign in here"),
        findsOneWidget,
      );
    });

    testWidgets('adds a passkey with a prefetched ceremony', (tester) async {
      final browser = await openSheet(
        tester,
        setUp: (b) => b.on(
          'POST /api/me/passkeys/register/finish',
          (_) => const ApiResponse(201, {'id': 'pk2', 'name': 'Test'}),
        ),
      );
      expect(browser.count('POST /api/me/passkeys/register/begin'), 1);
      await tester.tap(find.byKey(const Key('add-passkey')));
      await tester.pumpAndSettle();
      expect(browser.passkeyOptions.single['id'], 'reg1');
      final sent =
          browser.bodies['POST /api/me/passkeys/register/finish']!.single!;
      expect(sent, {
        'ceremony': 'reg1',
        'credential': {'id': 'cred', 'made': true},
        'name': 'Test',
      });
      expect(browser.count('GET /api/me/passkeys'), 2);
    });

    testWidgets('reports a passkey this device already has', (tester) async {
      await openSheet(
        tester,
        setUp: (b) => b.passkeyError = const PasskeyException(
          PasskeyFailure.alreadyRegistered,
        ),
      );
      await tester.tap(find.byKey(const Key('add-passkey')));
      await tester.pumpAndSettle();
      expect(
        find.text('This device already has a passkey for you.'),
        findsOneWidget,
      );
    });

    testWidgets('explains the passkey limit and stops asking', (tester) async {
      final browser = await openSheet(
        tester,
        setUp: (b) => b.on(
          'POST /api/me/passkeys/register/begin',
          (_) => const ApiResponse(409, {'error': 'conflict'}),
        ),
      );
      expect(find.byKey(const Key('passkey-limit')), findsOneWidget);
      expect(find.byKey(const Key('add-passkey')), findsNothing);
      await tester.pump(const Duration(seconds: 12));
      expect(browser.count('POST /api/me/passkeys/register/begin'), 1);
    });

    testWidgets('hides adding when the browser cannot', (tester) async {
      await openSheet(tester, setUp: (b) => b.passkeysSupported = false);
      expect(find.byKey(const Key('add-passkey')), findsNothing);
      expect(
        find.text("This browser can't make passkeys here."),
        findsOneWidget,
      );
    });

    testWidgets('renames and removes a passkey', (tester) async {
      final browser = await openSheet(
        tester,
        setUp: (b) {
          b.on('PUT /api/me/passkeys/pk1', (_) => const ApiResponse(204));
          b.on('DELETE /api/me/passkeys/pk1', (_) => const ApiResponse(204));
        },
      );
      await tester.tap(find.byKey(const Key('passkey-menu-pk1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rename'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('passkey-name')), 'Phone');
      await tester.tap(find.byKey(const Key('confirm')));
      await tester.pumpAndSettle();
      expect(browser.bodies['PUT /api/me/passkeys/pk1']!.single, {
        'name': 'Phone',
      });

      await tester.tap(find.byKey(const Key('passkey-menu-pk1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm')));
      await tester.pumpAndSettle();
      expect(browser.count('DELETE /api/me/passkeys/pk1'), 1);
    });

    testWidgets('signs out another device after confirming', (tester) async {
      final browser = await openSheet(
        tester,
        setUp: (b) =>
            b.on('DELETE /api/me/devices/d2', (_) => const ApiResponse(204)),
      );
      await tester.tap(find.byKey(const Key('revoke-d2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm')));
      await tester.pumpAndSettle();
      expect(browser.count('DELETE /api/me/devices/d2'), 1);
    });
  });
}
