import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/features/display/display_page.dart';
import 'package:kookbox_client/features/signin/signin_page.dart';
import 'package:kookbox_client/platform/browser.dart';
import 'package:kookbox_client/state/providers.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app.dart';
import '../support/fakes.dart';

const _self = 'POST /api/display/pair/self';

void _becomesDisplay(FakeBrowser b) {
  b
    ..name = 'Display · main'
    ..userId = 'u_display'
    ..displayRoom = 'main'
    ..rooms = [
      {
        'slug': 'main',
        'permissions': ['join'],
      },
    ];
}

Future<FakeBrowser> _room(
  WidgetTester tester, {
  List<String> permissions = const ['join', 'invite'],
  bool canGrantListener = true,
  void Function(FakeBrowser)? setUp,
}) async {
  final browser = await pumpApp(
    tester,
    at: '/room/main',
    setUp: (b) {
      b.member('main', permissions, canGrantListener: canGrantListener);
      setUp?.call(b);
    },
  );
  await goLive(tester, browser.transports.single);
  return browser;
}

Future<void> _openMenu(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('room-menu')));
  await tester.pumpAndSettle();
}

Future<void> _tapSelfPair(WidgetTester tester) async {
  await _openMenu(tester);
  await tester.tap(find.byKey(const Key('self-pair')));
}

Future<void> _confirm(WidgetTester tester) async {
  await _tapSelfPair(tester);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('self-pair-go')));
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('only members who may pair see the self-pair button', (
    tester,
  ) async {
    await _room(tester);
    await _openMenu(tester);
    expect(find.byKey(const Key('self-pair')), findsOneWidget);
    expect(find.byKey(const Key('room-menu-display')), findsNothing);
  });

  for (final (name, permissions, cap) in [
    ('a listener', ['join'], true),
    ('an inviter who may not grant listener', ['join', 'invite'], false),
  ]) {
    testWidgets('$name gets the plain Display button', (tester) async {
      await _room(tester, permissions: permissions, canGrantListener: cap);
      await _openMenu(tester);
      expect(find.byKey(const Key('self-pair')), findsNothing);
      expect(find.byKey(const Key('room-menu-display')), findsOneWidget);
    });
  }

  testWidgets('a menu opened before the permission went does not pair', (
    tester,
  ) async {
    final browser = await _room(tester);
    await _openMenu(tester);
    browser.member('main', ['join', 'invite'], canGrantListener: false);
    await ProviderScope.containerOf(
      tester.element(find.byKey(const Key('room-menu'))),
    ).read(sessionProvider.notifier).refresh();
    await tester.pump();
    await tester.tap(find.byKey(const Key('self-pair')));
    await tester.pumpAndSettle();
    expect(find.textContaining('read-only display for main'), findsNothing);
    expect(browser.count(_self), 0);
  });

  testWidgets('cancel leaves the session alone', (tester) async {
    final browser = await _room(tester);
    await _tapSelfPair(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('read-only display for main'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(browser.count(_self), 0);
  });

  testWidgets('confirm swaps the session and opens the display', (
    tester,
  ) async {
    final browser = await _room(
      tester,
      setUp: (b) => b.on(_self, (_) {
        _becomesDisplay(b);
        return const ApiResponse(200, {'room': 'main'});
      }),
    );
    await _confirm(tester);
    await tester.pump();
    expect(browser.bodies[_self]!.single, {
      'room': 'main',
      'as': 'u_jo',
      'force': false,
    });
    expect(find.byType(DisplayRoomView), findsOneWidget);
    await goLive(tester, browser.transports.last);
  });

  testWidgets('the revoked room connection does not sign the user out', (
    tester,
  ) async {
    final gate = Completer<void>();
    final browser = await _room(
      tester,
      setUp: (b) {
        b.gates[_self] = gate;
        b.on(_self, (_) {
          _becomesDisplay(b);
          return const ApiResponse(200, {'room': 'main'});
        });
      },
    );
    await _confirm(tester);
    browser.transports.first.serverClose(4003);
    await tester.pump();
    await tester.pump();
    expect(find.byType(SignInPage), findsNothing);
    gate.complete();
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(find.byType(SignInPage), findsNothing);
    expect(find.byType(DisplayRoomView), findsOneWidget);
    await goLive(tester, browser.transports.last);
  });

  testWidgets('the last way in needs a second confirm', (tester) async {
    final browser = await _room(
      tester,
      setUp: (b) => b.on(_self, (body) {
        if (body!['force'] != true) {
          return const ApiResponse(409, {
            'error': 'this is the last way to sign in to your account',
            'lastSignIn': true,
          });
        }
        _becomesDisplay(b);
        return const ApiResponse(200, {'room': 'main'});
      }),
    );
    await _confirm(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('self-pair-last-sign-in')), findsOneWidget);
    expect(find.byKey(const Key('self-pair-add-device')), findsOneWidget);
    expect(find.byType(DisplayRoomView), findsNothing);
    expect(find.textContaining('No other device or passkey'), findsOneWidget);
    await tester.tap(find.byKey(const Key('self-pair-anyway')));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(browser.bodies[_self]!.map((b) => (b!['as'], b['force'])), [
      ('u_jo', false),
      ('u_jo', true),
    ]);
    expect(find.byType(DisplayRoomView), findsOneWidget);
    await goLive(tester, browser.transports.last);
  });

  testWidgets('says when passkeys have not signed in here yet', (tester) async {
    await _room(
      tester,
      setUp: (b) => b.on(
        _self,
        (_) => const ApiResponse(409, {
          'error': 'this is the last way to sign in to your account',
          'lastSignIn': true,
          'unconfirmedPasskeys': true,
        }),
      ),
    );
    await _confirm(tester);
    await tester.pumpAndSettle();
    expect(
      find.textContaining("your passkeys haven't signed in at this address"),
      findsOneWidget,
    );
    expect(find.textContaining('No other device or passkey'), findsNothing);
  });

  testWidgets('a refused display cookie keeps the room and says why', (
    tester,
  ) async {
    await _room(
      tester,
      setUp: (b) =>
          b.on(_self, (_) => const ApiResponse(200, {'room': 'main'})),
    );
    await _confirm(tester);
    await tester.pump();
    expect(find.byType(DisplayRoomView), findsNothing);
    expect(
      find.textContaining("didn't keep the display sign-in"),
      findsOneWidget,
    );
  });

  testWidgets('a failed swap after the revocation goes to sign-in', (
    tester,
  ) async {
    final gate = Completer<void>();
    final browser = await _room(
      tester,
      setUp: (b) {
        b.gates[_self] = gate;
        b.on(_self, (_) => const ApiResponse(500, {'error': 'internal error'}));
      },
    );
    await _confirm(tester);
    browser.transports.first.serverClose(4003);
    await tester.pump();
    browser.name = null;
    gate.complete();
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(find.byType(SignInPage), findsOneWidget);
  });

  testWidgets('an unreachable check after the swap asks for a reload', (
    tester,
  ) async {
    await _room(
      tester,
      setUp: (b) => b.on(_self, (_) {
        b.meFailure = 503;
        return const ApiResponse(200, {'room': 'main'});
      }),
    );
    await _confirm(tester);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.textContaining("Couldn't confirm the switch"), findsOneWidget);
    expect(find.byType(DisplayRoomView), findsNothing);
  });

  testWidgets('a second tap while swapping does nothing', (tester) async {
    final gate = Completer<void>();
    final browser = await _room(
      tester,
      setUp: (b) {
        b.gates[_self] = gate;
        b.on(_self, (_) {
          _becomesDisplay(b);
          return const ApiResponse(200, {'room': 'main'});
        });
      },
    );
    await _confirm(tester);
    await _tapSelfPair(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('self-pair-confirm')), findsNothing);
    gate.complete();
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(browser.count(_self), 1);
    expect(find.byType(DisplayRoomView), findsOneWidget);
    await goLive(tester, browser.transports.last);
  });
}
