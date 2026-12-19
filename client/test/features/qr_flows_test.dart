import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/features/room/room_menu.dart';
import 'package:kookbox_client/features/display/display_page.dart';
import 'package:kookbox_client/main.dart';
import 'package:kookbox_client/platform/browser.dart';
import 'package:kookbox_client/state/providers.dart';
import 'package:kookbox_client/ui/avatar.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app.dart';
import '../support/skinned.dart';
import '../support/fakes.dart';

const pairUrl = 'https://kookbox.test/pair#c=7K3MZQ9H';

void servePairing(FakeBrowser b, {Duration ttl = const Duration(minutes: 5)}) {
  var n = 0;
  b.on('POST /api/display/pair', (_) {
    n++;
    return ApiResponse(200, {
      'code': n == 1 ? '7K3MZQ9H' : 'AB12CD34',
      'pollToken': 'poll$n',
      'url': pairUrl,
      'expiresAt': clock.now().add(ttl).toUtc().toIso8601String(),
    });
  });
}

// The fragment watcher subscribed inside runAsync, so its work runs there.
Future<void> arrive(
  WidgetTester tester,
  FakeBrowser browser, {
  String? t,
  String? c,
}) => tester.runAsync(() async {
  browser.arriveFragment(t: t, c: c);
  await Future<void>.delayed(const Duration(milliseconds: 20));
});

void main() {
  group('display pairing', () {
    testWidgets('shows a pairing QR, polls the claim, then becomes a display', (
      tester,
    ) async {
      var approved = false;
      final browser = await pumpApp(
        tester,
        name: null,
        devAuth: false,
        at: '/display',
        setUp: (b) {
          servePairing(b);
          b.on('POST /api/display/pair/claim', (_) {
            if (!approved) return const ApiResponse(202, {'status': 'waiting'});
            b
              ..name = 'Display · main'
              ..displayRoom = 'main'
              ..rooms = [
                {
                  'slug': 'main',
                  'permissions': ['join'],
                },
              ];
            return const ApiResponse(200, {'room': 'main'});
          });
          b.on(
            'POST /api/rooms/main/join-code',
            (_) => ApiResponse(200, {
              'mode': 'rotating',
              'approval': false,
              'url': 'https://kookbox.test/join#t=abc',
              'rotatesAt': clock
                  .now()
                  .add(const Duration(minutes: 2))
                  .toIso8601String(),
            }),
          );
        },
      );
      await tester.pump();
      expect(find.text('7K3M-ZQ9H'), findsOneWidget);
      expect(find.text("Scan with a moderator's phone"), findsOneWidget);
      expect(find.bySemanticsLabel('Pairing QR code'), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 2));
      expect(browser.count('POST /api/display/pair/claim'), 2);
      expect(browser.bodies['POST /api/display/pair/claim']!.last, {
        'pollToken': 'poll1',
        'replace': false,
        'as': '',
      });

      approved = true;
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      await tester.pump();
      expect(find.byType(DisplayRoomView), findsOneWidget);
      expect(find.text('Connecting to the stream…'), findsOneWidget);
      expect(browser.audio.played, hasLength(1));
      expect(find.byKey(const Key('join-qr')), findsOneWidget);
      expect(find.text('Scan to join'), findsOneWidget);
      expect(find.text('New code in 2:00'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('New code in 1:59'), findsOneWidget);
      await goLive(tester, browser.transports.single);
    });

    testWidgets('keeps claiming past expiry and re-pairs only on 410', (
      tester,
    ) async {
      var gone = {'poll1'};
      final browser = await pumpApp(
        tester,
        name: null,
        at: '/display',
        setUp: (b) {
          servePairing(b, ttl: const Duration(seconds: 5));
          b.on(
            'POST /api/display/pair/claim',
            (body) => gone.contains(body!['pollToken'])
                ? const ApiResponse(410, {'error': 'gone'})
                : const ApiResponse(202, {'status': 'waiting'}),
          );
        },
      );
      await tester.pump();
      expect(find.text('7K3M-ZQ9H'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(browser.count('POST /api/display/pair'), 2);
      expect(find.text('AB12-CD34'), findsOneWidget);

      final claims = browser.count('POST /api/display/pair/claim');
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(seconds: 2));
      }
      expect(browser.count('POST /api/display/pair'), 2);
      expect(browser.count('POST /api/display/pair/claim'), claims + 5);

      gone = {'poll1', 'poll2'};
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(browser.count('POST /api/display/pair'), 3);
    });

    void serveConsentClaim(
      FakeBrowser b,
      bool Function() approved, {
      String Function()? serverSees,
    }) {
      servePairing(b);
      b.on('POST /api/display/pair/claim', (body) {
        if (!approved()) return const ApiResponse(202, {'status': 'waiting'});
        final sees = serverSees?.call() ?? body!['as'];
        if (body!['replace'] != true || body['as'] != sees) {
          final name = (sees as String).replaceFirst('u_', '');
          return ApiResponse(409, {
            'error': 'signed in',
            'room': 'main',
            'name': name,
          });
        }
        b
          ..name = 'Display · main'
          ..displayRoom = 'main';
        return const ApiResponse(200, {'room': 'main'});
      });
    }

    Future<void> tapVisible(WidgetTester tester, String key) async {
      await tester.ensureVisible(find.byKey(Key(key)));
      await tester.tap(find.byKey(Key(key)));
      await tester.pump();
      await tester.pump();
    }

    String question(String name) =>
        'Turn this browser into a display for main? '
        '$name will be signed out here.';

    testWidgets('asks before replacing a personal session', (tester) async {
      var approved = false;
      final browser = await pumpApp(
        tester,
        at: '/display',
        setUp: (b) => serveConsentClaim(b, () => approved),
      );
      await tester.pump();
      expect(find.byKey(const Key('pair-personal-note')), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(browser.bodies['POST /api/display/pair/claim']!.last, {
        'pollToken': 'poll1',
        'replace': false,
        'as': 'u_jo',
      });

      approved = true;
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.text(question('jo')), findsOneWidget);
      final claims = browser.count('POST /api/display/pair/claim');
      await tester.pump(const Duration(seconds: 10));
      expect(browser.count('POST /api/display/pair/claim'), claims);
      expect(find.byType(DisplayRoomView), findsNothing);

      await tapVisible(tester, 'pair-replace-confirm');
      expect(browser.bodies['POST /api/display/pair/claim']!.last, {
        'pollToken': 'poll1',
        'replace': true,
        'as': 'u_jo',
      });
      expect(find.byType(DisplayRoomView), findsOneWidget);
      await goLive(tester, browser.transports.single);
    });

    testWidgets('consent is bound to the identity that was confirmed', (
      tester,
    ) async {
      var sees = 'u_jo';
      final browser = await pumpApp(
        tester,
        at: '/display',
        setUp: (b) => serveConsentClaim(b, () => true, serverSees: () => sees),
      );
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.text(question('jo')), findsOneWidget);

      browser.name = 'kim';
      sees = 'u_kim';
      await ProviderScope.containerOf(tester.element(find.byType(KookboxApp)))
          .read(sessionProvider.notifier)
          .refresh();
      await tapVisible(tester, 'pair-replace-confirm');
      expect(browser.bodies['POST /api/display/pair/claim']!.last, {
        'pollToken': 'poll1',
        'replace': false,
        'as': 'u_kim',
      });
      expect(find.text(question('kim')), findsOneWidget);
      expect(find.byType(DisplayRoomView), findsNothing);

      await tapVisible(tester, 'pair-replace-confirm');
      expect(browser.bodies['POST /api/display/pair/claim']!.last, {
        'pollToken': 'poll1',
        'replace': true,
        'as': 'u_kim',
      });
      expect(find.byType(DisplayRoomView), findsOneWidget);
      await goLive(tester, browser.transports.single);
    });

    testWidgets('a 409 rereads the session and names who it found', (
      tester,
    ) async {
      final browser = await pumpApp(
        tester,
        at: '/display',
        setUp: (b) =>
            serveConsentClaim(b, () => true, serverSees: () => 'u_${b.name}'),
      );
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.text(question('jo')), findsOneWidget);

      browser.name = 'kim';
      await tapVisible(tester, 'pair-replace-confirm');
      expect(browser.bodies['POST /api/display/pair/claim']!.last, {
        'pollToken': 'poll1',
        'replace': true,
        'as': 'u_jo',
      });
      expect(find.text(question('kim')), findsOneWidget);
      final claims = browser.count('POST /api/display/pair/claim');
      await tester.pump(const Duration(seconds: 10));
      expect(browser.count('POST /api/display/pair/claim'), claims);

      await tapVisible(tester, 'pair-replace-confirm');
      expect(browser.bodies['POST /api/display/pair/claim']!.last, {
        'pollToken': 'poll1',
        'replace': true,
        'as': 'u_kim',
      });
      expect(find.byType(DisplayRoomView), findsOneWidget);
      await goLive(tester, browser.transports.single);
    });

    testWidgets('a new pairing forgets the earlier consent', (tester) async {
      var expired = false;
      final browser = await pumpApp(
        tester,
        at: '/display',
        setUp: (b) {
          serveConsentClaim(b, () => false);
          b.on('POST /api/display/pair/claim', (body) {
            if (expired && body!['pollToken'] == 'poll1') {
              return const ApiResponse(410, {'error': 'gone'});
            }
            if (body!['pollToken'] == 'poll1' && body['replace'] != true) {
              return const ApiResponse(409, {
                'error': 'signed in',
                'room': 'main',
                'name': 'jo',
              });
            }
            return const ApiResponse(202, {'status': 'waiting'});
          });
        },
      );
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.text(question('jo')), findsOneWidget);
      expired = true;
      await tapVisible(tester, 'pair-replace-confirm');
      await tester.pump();
      expect(browser.count('POST /api/display/pair'), 2);
      expect(find.byKey(const Key('pair-replace-question')), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      expect(browser.bodies['POST /api/display/pair/claim']!.last, {
        'pollToken': 'poll2',
        'replace': false,
        'as': 'u_jo',
      });
    });

    testWidgets('a claim the browser did not keep offers to start again', (
      tester,
    ) async {
      final browser = await pumpApp(
        tester,
        name: null,
        at: '/display',
        setUp: (b) {
          servePairing(b);
          b.on(
            'POST /api/display/pair/claim',
            (_) => const ApiResponse(200, {'room': 'main'}),
          );
        },
      );
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('pair-failure')), findsOneWidget);
      expect(find.textContaining('KOOKBOX_INSECURE_COOKIES=1'), findsOneWidget);
      expect(find.byKey(const Key('pair-code')), findsNothing);
      final claims = browser.count('POST /api/display/pair/claim');
      await tester.pump(const Duration(seconds: 10));
      expect(browser.count('POST /api/display/pair/claim'), claims);

      await tapVisible(tester, 'pair-start-again');
      expect(browser.count('POST /api/display/pair'), 2);
      expect(find.text('AB12-CD34'), findsOneWidget);
    });

    testWidgets('a transient failure after the claim retries', (tester) async {
      final browser = await pumpApp(
        tester,
        name: null,
        at: '/display',
        setUp: (b) {
          servePairing(b);
          b.on('POST /api/display/pair/claim', (_) {
            b
              ..meFailure = 503
              ..name = 'Display · main'
              ..displayRoom = 'main';
            return const ApiResponse(200, {'room': 'main'});
          });
        },
      );
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.byKey(const Key('pair-failure')), findsNothing);
      browser.meFailure = null;
      for (var i = 0; i < 10 && browser.transports.isEmpty; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.byType(DisplayRoomView), findsOneWidget);
      await goLive(tester, browser.transports.single);
    });

    testWidgets('a 401 for the join code falls back to pairing', (
      tester,
    ) async {
      var revoked = false;
      final browser = await pumpApp(
        tester,
        name: 'Display · main',
        displayRoom: 'main',
        at: '/display',
        setUp: (b) {
          servePairing(b);
          b.on('POST /api/rooms/main/join-code', (_) {
            if (!revoked) {
              return const ApiResponse(200, {
                'mode': 'frozen',
                'approval': false,
                'url': 'https://kookbox.test/join#t=abc',
              });
            }
            b
              ..name = null
              ..displayRoom = null;
            return const ApiResponse(401, {'error': 'sign in first'});
          });
        },
      );
      await tester.pump();
      await goLive(tester, browser.transports.single);
      expect(find.byKey(const Key('join-qr')), findsOneWidget);
      revoked = true;
      await tester.pump(const Duration(seconds: 60));
      await tester.pump();
      await tester.pump();
      expect(find.byType(DisplayRoomView), findsNothing);
      expect(find.text('7K3M-ZQ9H'), findsOneWidget);
    });

    for (final skin in skinIds) {
      for (final (size, label) in [
        (const Size(568, 320), 'landscape'),
        (const Size(360, 640), 'portrait'),
      ]) {
        testWidgets(
          '$skin: the join QR leaves the speaker reachable ($label)',
          (tester) async {
            tester.view
              ..physicalSize = size
              ..devicePixelRatio = 1;
            addTearDown(tester.view.reset);
            final browser = await pumpApp(
              tester,
              name: 'Display · main',
              displayRoom: 'main',
              at: '/display',
              skin: skin,
              setUp: (b) => b
                ..settings['kookbox.speaker'] = 'off'
                ..on(
                  'POST /api/rooms/main/join-code',
                  (_) => ApiResponse(200, {
                    'mode': 'frozen',
                    'approval': false,
                    'url': 'https://kookbox.test/join#t=abc',
                    'expiresAt': clock
                        .now()
                        .add(const Duration(minutes: 10))
                        .toIso8601String(),
                  }),
                ),
            );
            await tester.pump();
            await tester.pump();
            await goLive(tester, browser.transports.single);
            final qr = tester.getRect(find.byKey(const Key('join-qr')));
            final speaker = find.byKey(const Key('start-speaker'));
            await tester.ensureVisible(speaker);
            await tester.pump();
            final shown = find.byKey(const Key('join-qr'));
            if (shown.evaluate().isNotEmpty) {
              expect(
                tester.getRect(shown).overlaps(tester.getRect(speaker)),
                isFalse,
              );
            }
            expect(qr.width, lessThanOrEqualTo(size.width));
            await tester.tap(speaker);
            await tester.pump();
            expect(browser.audio.played, hasLength(1));
          },
        );
      }
    }

    testWidgets('an unreachable server retries instead of pairing', (
      tester,
    ) async {
      final browser = await pumpApp(
        tester,
        name: 'Display · main',
        displayRoom: 'main',
        meFailure: 503,
        at: '/display',
      );
      await tester.pump();
      expect(find.byKey(const Key('display-link-down')), findsOneWidget);
      expect(browser.count('POST /api/display/pair'), 0);
      browser.meFailure = null;
      for (var i = 0; i < 10 && browser.transports.isEmpty; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.pump();
      expect(find.byType(DisplayRoomView), findsOneWidget);
      expect(browser.count('POST /api/display/pair'), 0);
      await goLive(tester, browser.transports.single);
    });

    for (final (status, label) in [(410, 'a 410'), (503, 'a 503')]) {
      testWidgets('$label after an unseen claim checks the session first', (
        tester,
      ) async {
        final browser = await pumpApp(
          tester,
          name: null,
          at: '/display',
          setUp: (b) {
            servePairing(b);
            b.on('POST /api/display/pair/claim', (_) {
              b
                ..name = 'Display · main'
                ..displayRoom = 'main';
              return ApiResponse(status, const {'error': 'gone'});
            });
          },
        );
        await tester.pump(const Duration(seconds: 2));
        await tester.pump();
        await tester.pump();
        expect(find.byType(DisplayRoomView), findsOneWidget);
        expect(browser.count('POST /api/display/pair'), 1);
        await goLive(tester, browser.transports.single);
      });
    }

    testWidgets('a 410 with an unreachable session check retries the check', (
      tester,
    ) async {
      final browser = await pumpApp(
        tester,
        name: null,
        at: '/display',
        setUp: (b) {
          servePairing(b);
          b.on('POST /api/display/pair/claim', (_) {
            b
              ..name = 'Display · main'
              ..displayRoom = 'main'
              ..meFailure = 503;
            return const ApiResponse(410, {'error': 'gone'});
          });
        },
      );
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(browser.count('POST /api/display/pair'), 1);
      browser.meFailure = null;
      for (var i = 0; i < 10 && browser.transports.isEmpty; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.pump();
      expect(find.byType(DisplayRoomView), findsOneWidget);
      expect(browser.count('POST /api/display/pair'), 1);
      await goLive(tester, browser.transports.single);
    });

    testWidgets('a 410 for a browser that is still not a display re-pairs', (
      tester,
    ) async {
      final browser = await pumpApp(
        tester,
        name: null,
        at: '/display',
        setUp: (b) {
          servePairing(b);
          b.on(
            'POST /api/display/pair/claim',
            (_) => const ApiResponse(410, {'error': 'gone'}),
          );
        },
      );
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      final claim = browser.calls.lastIndexOf('POST /api/display/pair/claim');
      expect(browser.calls.sublist(claim), [
        'POST /api/display/pair/claim',
        'GET /api/me',
        'POST /api/display/pair',
      ]);
    });

    testWidgets('a signed-in person sees the pairing screen', (tester) async {
      await pumpApp(tester, at: '/display', setUp: servePairing);
      await tester.pump();
      expect(find.text('7K3M-ZQ9H'), findsOneWidget);
    });

    testWidgets('hiding the join QR clears the panel within 10 s', (
      tester,
    ) async {
      var hidden = false;
      final browser = await pumpApp(
        tester,
        name: 'Display · main',
        displayRoom: 'main',
        at: '/display',
        setUp: (b) => b.on(
          'POST /api/rooms/main/join-code',
          (_) => hidden
              ? const ApiResponse(200, {'mode': 'hidden', 'approval': false})
              : ApiResponse(200, {
                  'mode': 'rotating',
                  'approval': false,
                  'url': 'https://kookbox.test/join#t=abc',
                  'rotatesAt': clock
                      .now()
                      .add(const Duration(minutes: 2))
                      .toIso8601String(),
                }),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('join-qr')), findsOneWidget);
      await goLive(tester, browser.transports.single);
      hidden = true;
      await tester.pump(const Duration(seconds: 10));
      await tester.pump();
      expect(find.byKey(const Key('join-qr')), findsNothing);
    });

    testWidgets('a hidden join code shows nothing', (tester) async {
      final browser = await pumpApp(
        tester,
        name: 'Display · main',
        displayRoom: 'main',
        at: '/display',
        setUp: (b) => b.on(
          'POST /api/rooms/main/join-code',
          (_) => const ApiResponse(200, {'mode': 'hidden', 'approval': false}),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(browser.count('POST /api/rooms/main/join-code'), 1);
      expect(find.byKey(const Key('join-qr')), findsNothing);
      await goLive(tester, browser.transports.single);
      await tester.pump(const Duration(seconds: 9));
      expect(browser.count('POST /api/rooms/main/join-code'), 1);
      await tester.pump(const Duration(seconds: 1));
      expect(browser.count('POST /api/rooms/main/join-code'), 2);
      expect(find.byKey(const Key('join-qr')), findsNothing);
    });
  });

  group('/pair', () {
    void servePreview(FakeBrowser b) {
      b
        ..on(
          'POST /api/display/pair/preview',
          (_) => const ApiResponse(200, {'expiresAt': '2030-01-01T00:00:00Z'}),
        )
        ..on('POST /api/display/pair/approve', (_) => const ApiResponse(204));
    }

    testWidgets('approves the screen for a room the user can invite to', (
      tester,
    ) async {
      final browser = await pumpApp(
        tester,
        at: '/pair',
        setUp: (b) {
          b
            ..pairCode = '7K3MZQ9H'
            ..member('main', ['join', 'invite'])
            ..member('quiet', ['join']);
          servePreview(b);
        },
      );
      await tester.pumpAndSettle();
      expect(browser.bodies['POST /api/display/pair/preview']!.single, {
        'code': '7K3MZQ9H',
      });
      expect(find.text('Screen code 7K3M-ZQ9H'), findsOneWidget);
      expect(find.text('Make this screen a display for main?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('pair-approve')));
      await tester.pumpAndSettle();
      expect(browser.bodies['POST /api/display/pair/approve']!.single, {
        'code': '7K3MZQ9H',
        'room': 'main',
      });
      expect(
        find.text(
          'Approved. Check the screen — it may ask to confirm before it '
          'switches.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a new #c= on the same page starts over', (tester) async {
      final browser = await pumpApp(
        tester,
        at: '/pair',
        setUp: (b) {
          b
            ..pairCode = '7K3MZQ9H'
            ..member('main', ['join', 'invite']);
          servePreview(b);
        },
      );
      await tester.pumpAndSettle();
      expect(find.text('Screen code 7K3M-ZQ9H'), findsOneWidget);
      await arrive(tester, browser, c: 'AB12CD34');
      await tester.pumpAndSettle();
      expect(browser.bodies['POST /api/display/pair/preview']!.last, {
        'code': 'AB12CD34',
      });
      expect(find.text('Screen code AB12-CD34'), findsOneWidget);
      await tester.tap(find.byKey(const Key('pair-approve')));
      await tester.pumpAndSettle();
      expect(browser.bodies['POST /api/display/pair/approve']!.single, {
        'code': 'AB12CD34',
        'room': 'main',
      });
    });

    testWidgets('scrolls on a short landscape screen with the keyboard up', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(640, 320)
        ..devicePixelRatio = 1
        ..viewInsets = const FakeViewPadding(bottom: 140);
      addTearDown(tester.view.reset);
      final browser = await pumpApp(
        tester,
        at: '/pair',
        setUp: (b) {
          b.member('main', ['join', 'invite']);
          servePreview(b);
        },
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('pair-input')), '7K3M-ZQ9H');
      final go = find.text('Continue');
      await tester.ensureVisible(go);
      await tester.pumpAndSettle();
      expect(tester.getRect(go).bottom, lessThanOrEqualTo(320 - 140));
      await tester.tap(go);
      await tester.pumpAndSettle();
      expect(browser.bodies['POST /api/display/pair/preview']!.single, {
        'code': '7K3MZQ9H',
      });
    });

    testWidgets('rooms without canGrantListener are not offered', (
      tester,
    ) async {
      await pumpApp(
        tester,
        at: '/pair',
        setUp: (b) {
          b
            ..pairCode = '7K3MZQ9H'
            ..member('main', ['join', 'invite'], canGrantListener: false);
          servePreview(b);
        },
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('pair-no-rooms')), findsOneWidget);
    });

    testWidgets('locks the room while approving and keeps the submitted one', (
      tester,
    ) async {
      final gate = Completer<void>();
      final browser = await pumpApp(
        tester,
        at: '/pair',
        setUp: (b) {
          b
            ..pairCode = '7K3MZQ9H'
            ..member('main', ['join', 'invite'])
            ..member('party', ['join', 'invite'])
            ..gates['POST /api/display/pair/approve'] = gate;
          servePreview(b);
        },
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pair-room')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('party').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pair-approve')));
      await tester.pump();
      expect(
        tester
            .widget<DropdownMenu<String>>(find.byKey(const Key('pair-room')))
            .enabled,
        isFalse,
      );
      gate.complete();
      await tester.pumpAndSettle();
      expect(
        browser.bodies['POST /api/display/pair/approve']!.single?['room'],
        'party',
      );
      expect(find.byKey(const Key('pair-done')), findsOneWidget);
      await tester.tap(find.text('Back to the room'));
      await tester.pumpAndSettle();
      expect(roomTitle('party'), findsOneWidget);
      await goLive(tester, browser.transports.single, room: 'party');
    });

    testWidgets('says so when the user may not invite anywhere', (
      tester,
    ) async {
      await pumpApp(
        tester,
        at: '/pair',
        setUp: (b) {
          b
            ..pairCode = '7K3MZQ9H'
            ..member('main', ['join']);
          servePreview(b);
        },
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('pair-no-rooms')), findsOneWidget);
      expect(find.byKey(const Key('pair-approve')), findsNothing);
    });

    testWidgets('an expired code says so', (tester) async {
      await pumpApp(
        tester,
        at: '/pair',
        setUp: (b) => b
          ..pairCode = '7K3MZQ9H'
          ..on(
            'POST /api/display/pair/preview',
            (_) => const ApiResponse(410, {'error': 'gone'}),
          ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('has expired'), findsOneWidget);
    });

    testWidgets('signed out, it asks to sign in first', (tester) async {
      await pumpApp(tester, name: null, at: '/pair');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('name')), findsOneWidget);
    });
  });

  group('join with approval', () {
    Future<FakeBrowser> joinPending(
      WidgetTester tester, {
      String room = 'main',
    }) async {
      final browser = await pumpApp(
        tester,
        name: null,
        devAuth: false,
        joinToken: 'tok',
        at: '/join',
        setUp: (b) =>
            b.joinResponse = ApiResponse(200, {'room': room, 'pending': true}),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('join-name')), 'Gus');
      for (final key in ['avatar-icon-pets', 'avatar-colour-teal']) {
        await tester.ensureVisible(find.byKey(Key(key)));
        await tester.tap(find.byKey(Key(key)));
        await tester.pump();
      }
      await tester.pump();
      await tester.ensureVisible(find.byKey(const Key('join-submit')));
      await tester.tap(find.byKey(const Key('join-submit')));
      await tester.pump();
      await tester.pump();
      return browser;
    }

    testWidgets('waits, then opens the room once approved', (tester) async {
      final browser = await joinPending(tester);
      expect(browser.lastJoin?['avatar'], 'pets:teal');
      expect(browser.lastJoin?['label'], 'Test');
      expect(find.byKey(const Key('join-waiting')), findsOneWidget);
      expect(browser.transports, isEmpty);

      await tester.pump(const Duration(seconds: 3));
      expect(find.byKey(const Key('join-waiting')), findsOneWidget);

      browser
        ..pending = []
        ..member('main', ['join']);
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(roomTitle('main'), findsOneWidget);
      await goLive(tester, browser.transports.single);
    });

    testWidgets('shows a message when denied', (tester) async {
      final browser = await joinPending(tester);
      browser
        ..pending = []
        ..name = null;
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(find.byKey(const Key('join-denied')), findsOneWidget);
      expect(browser.transports, isEmpty);
    });

    testWidgets('denied but still in another room goes there', (tester) async {
      final browser = await joinPending(tester, room: 'other');
      browser
        ..pending = []
        ..member('main', ['join']);
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(find.byKey(const Key('join-denied')), findsOneWidget);
      await tester.tap(find.byKey(const Key('join-denied-ok')));
      await tester.pumpAndSettle();
      expect(roomTitle('main'), findsOneWidget);
      await goLive(tester, browser.transports.single);
    });

    testWidgets('a successful join forgets its token', (tester) async {
      final browser = await pumpApp(
        tester,
        name: null,
        devAuth: false,
        joinToken: 'tok',
        at: '/join',
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('join-name')), 'Gus');
      await tester.ensureVisible(find.byKey(const Key('join-submit')));
      await tester.tap(find.byKey(const Key('join-submit')));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(find.textContaining('incomplete'), findsNothing);
      }
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(KookboxApp)),
      );
      expect(container.read(joinTokenProvider), isNull);
      await goLive(tester, browser.transports.single);
    });

    testWidgets('a newer token that arrived during the join is kept', (
      tester,
    ) async {
      final gate = Completer<void>();
      final browser = await pumpApp(
        tester,
        name: null,
        devAuth: false,
        joinToken: 'tok',
        at: '/join',
        setUp: (b) => b.gates['POST /api/join'] = gate,
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('join-name')), 'Gus');
      await tester.ensureVisible(find.byKey(const Key('join-submit')));
      await tester.tap(find.byKey(const Key('join-submit')));
      await tester.pump();
      await arrive(tester, browser, t: 'tok2');
      gate.complete();
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(KookboxApp)),
      );
      expect(container.read(joinTokenProvider), 'tok2');
      await goLive(tester, browser.transports.single);
    });

    testWidgets('a denial seen right after joining shows at once', (
      tester,
    ) async {
      final browser = await pumpApp(
        tester,
        name: null,
        devAuth: false,
        joinToken: 'tok',
        at: '/join',
        setUp: (b) => b.on(
          'POST /api/join',
          (_) => const ApiResponse(200, {
            'userId': 'u_Gus',
            'name': 'Gus',
            'room': 'main',
            'pending': true,
          }),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('join-name')), 'Gus');
      await tester.ensureVisible(find.byKey(const Key('join-submit')));
      await tester.tap(find.byKey(const Key('join-submit')));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('join-denied')), findsOneWidget);
      expect(browser.count('GET /api/me'), 2);
    });

    testWidgets('a reload while pending shows the waiting view', (
      tester,
    ) async {
      final browser = await pumpApp(
        tester,
        name: 'Gus',
        at: '/',
        setUp: (b) => b.pending = ['main'],
      );
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('join-waiting')), findsOneWidget);
      expect(browser.transports, isEmpty);
    });

    testWidgets('the join page without a token shows the waiting view', (
      tester,
    ) async {
      await pumpApp(
        tester,
        name: 'Gus',
        at: '/join',
        setUp: (b) => b.pending = ['main'],
      );
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('join-waiting')), findsOneWidget);
    });
  });

  group('handoff', () {
    void serveHandoff(
      FakeBrowser b, {
      bool withRooms = true,
      String userId = 'u_Sam',
    }) {
      b
        ..on(
          'POST /api/handoff/preview',
          (_) => ApiResponse(200, {
            'userId': userId,
            'name': 'Sam',
            'avatar': 'bolt:amber',
          }),
        )
        ..on('POST /api/handoff', (_) {
          b
            ..name = 'Sam'
            ..userId = userId
            ..rooms = [];
          if (withRooms) b.member('main', ['join']);
          return const ApiResponse(200, {'userId': 'u_Sam', 'name': 'Sam'});
        });
    }

    testWidgets('always confirms, then opens the room', (tester) async {
      final browser = await pumpApp(
        tester,
        name: null,
        devAuth: false,
        joinToken: 'h1',
        at: '/handoff',
        setUp: serveHandoff,
      );
      await tester.pumpAndSettle();
      expect(browser.bodies['POST /api/handoff/preview']!.single, {
        'token': 'h1',
      });
      expect(find.text('Sign in as Sam on this device?'), findsOneWidget);
      expect(find.byKey(const Key('handoff-replace-warning')), findsNothing);
      expect(browser.count('POST /api/handoff'), 0);

      await tester.tap(find.byKey(const Key('handoff-confirm')));
      await tester.pumpAndSettle();
      expect(browser.bodies['POST /api/handoff']!.single, {
        'token': 'h1',
        'label': 'Test',
        'as': '',
        'replace': false,
      });
      expect(roomTitle('main'), findsOneWidget);
      await goLive(tester, browser.transports.single);
    });

    testWidgets('warns before replacing another account', (tester) async {
      final browser = await pumpApp(
        tester,
        name: 'jo',
        joinToken: 'h1',
        at: '/handoff',
        setUp: serveHandoff,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('handoff-replace-warning')), findsOneWidget);
      expect(find.textContaining('signed in as jo'), findsOneWidget);
      await tester.tap(find.byKey(const Key('handoff-confirm')));
      await tester.pumpAndSettle();
      expect(browser.bodies['POST /api/handoff']!.single, {
        'token': 'h1',
        'label': 'Test',
        'as': 'u_jo',
        'replace': true,
      });
      await goLive(tester, browser.transports.single);
    });

    testWidgets('compares accounts by id, not name', (tester) async {
      final browser = await pumpApp(
        tester,
        name: 'Sam',
        joinToken: 'h1',
        at: '/handoff',
        setUp: (b) => serveHandoff(b, userId: 'u_other_sam'),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('handoff-replace-warning')), findsOneWidget);
      await tester.tap(find.byKey(const Key('handoff-confirm')));
      await tester.pumpAndSettle();
      expect(browser.bodies['POST /api/handoff']!.single?['replace'], true);
      await goLive(tester, browser.transports.single);
    });

    testWidgets('the same account needs no replace', (tester) async {
      final browser = await pumpApp(
        tester,
        name: 'Sam',
        joinToken: 'h1',
        at: '/handoff',
        setUp: serveHandoff,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('handoff-replace-warning')), findsNothing);
      expect(find.byKey(const Key('handoff-same-user')), findsOneWidget);
      await tester.tap(find.byKey(const Key('handoff-confirm')));
      await tester.pumpAndSettle();
      expect(browser.bodies['POST /api/handoff']!.single, {
        'token': 'h1',
        'label': 'Test',
        'as': 'u_Sam',
        'replace': false,
      });
      await goLive(tester, browser.transports.single);
    });

    testWidgets('a 409 refreshes the session and asks again', (tester) async {
      var conflicts = 1;
      final browser = await pumpApp(
        tester,
        name: null,
        joinToken: 'h1',
        at: '/handoff',
        setUp: (b) {
          serveHandoff(b);
          final redeem = b.handlers['POST /api/handoff']!;
          b.on('POST /api/handoff', (body) {
            if (conflicts-- > 0) {
              b.name = 'kim';
              return const ApiResponse(409, {'error': 'someone else'});
            }
            return redeem(body);
          });
        },
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('handoff-replace-warning')), findsNothing);
      await tester.tap(find.byKey(const Key('handoff-confirm')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('handoff-replace-warning')), findsOneWidget);
      expect(find.textContaining('signed in as kim'), findsOneWidget);
      await tester.tap(find.byKey(const Key('handoff-confirm')));
      await tester.pumpAndSettle();
      expect(browser.bodies['POST /api/handoff']!.last, {
        'token': 'h1',
        'label': 'Test',
        'as': 'u_kim',
        'replace': true,
      });
      expect(roomTitle('main'), findsOneWidget);
      await goLive(tester, browser.transports.single);
    });

    testWidgets('after redeeming it retries the session, never re-asks', (
      tester,
    ) async {
      final browser = await pumpApp(
        tester,
        name: null,
        joinToken: 'h1',
        at: '/handoff',
        setUp: (b) {
          serveHandoff(b);
          final redeem = b.handlers['POST /api/handoff']!;
          b.on('POST /api/handoff', (body) {
            b.meFailure = 503;
            return redeem(body);
          });
        },
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('handoff-confirm')));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('handoff-confirm')), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      expect(find.byKey(const Key('handoff-confirm')), findsNothing);
      browser.meFailure = null;
      for (var i = 0; i < 20 && browser.transports.isEmpty; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      await tester.pumpAndSettle();
      expect(roomTitle('main'), findsOneWidget);
      expect(browser.count('POST /api/handoff'), 1);
      await goLive(tester, browser.transports.single);
    });

    testWidgets('says so when the user has no rooms', (tester) async {
      await pumpApp(
        tester,
        name: null,
        joinToken: 'h1',
        at: '/handoff',
        setUp: (b) => serveHandoff(b, withRooms: false),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('handoff-confirm')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('handoff-no-rooms')), findsOneWidget);
    });

    testWidgets('the confirmation scrolls on a small screen with big text', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(320, 420)
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final browser = await pumpApp(
        tester,
        name: 'jo',
        joinToken: 'h1',
        at: '/handoff',
        setUp: serveHandoff,
      );
      await tester.pumpAndSettle();
      expect(find.byType(SafeArea), findsWidgets);
      final confirm = find.byKey(const Key('handoff-confirm'));
      await tester.ensureVisible(confirm);
      await tester.pumpAndSettle();
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(browser.count('POST /api/handoff'), 1);
      await goLive(tester, browser.transports.single);
    });

    testWidgets('a new #t= on the same page restarts the handoff', (
      tester,
    ) async {
      final browser = await pumpApp(
        tester,
        name: null,
        joinToken: 'h1',
        at: '/handoff',
        setUp: (b) {
          serveHandoff(b);
          b.on(
            'POST /api/handoff/preview',
            (body) => ApiResponse(200, {
              'userId': body!['token'] == 'h1' ? 'u_Sam' : 'u_Ana',
              'name': body['token'] == 'h1' ? 'Sam' : 'Ana',
              'avatar': null,
            }),
          );
        },
      );
      await tester.pumpAndSettle();
      expect(find.text('Sign in as Sam on this device?'), findsOneWidget);
      await arrive(tester, browser, t: 'h2');
      await tester.pumpAndSettle();
      expect(find.text('Sign in as Ana on this device?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('handoff-confirm')));
      await tester.pump();
      expect(browser.bodies['POST /api/handoff']!.single?['token'], 'h2');
      await tester.pumpAndSettle();
    });

    testWidgets('a different account after redeeming is reported', (
      tester,
    ) async {
      final browser = await pumpApp(
        tester,
        name: null,
        joinToken: 'h1',
        at: '/handoff',
        setUp: (b) {
          serveHandoff(b);
          b.on('POST /api/handoff', (_) {
            b
              ..name = 'kim'
              ..member('main', ['join']);
            return const ApiResponse(200, {'userId': 'u_Sam', 'name': 'Sam'});
          });
        },
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('handoff-confirm')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          "This browser is now signed in as kim — the handoff didn't take.",
        ),
        findsOneWidget,
      );
      expect(browser.transports, isEmpty);
    });

    for (final status in [429, 503, 0]) {
      testWidgets('a transient preview failure ($status) offers a retry', (
        tester,
      ) async {
        var fail = true;
        final browser = await pumpApp(
          tester,
          name: null,
          joinToken: 'h1',
          at: '/handoff',
          setUp: (b) {
            serveHandoff(b);
            final ok = b.handlers['POST /api/handoff/preview']!;
            b.on('POST /api/handoff/preview', (body) {
              if (!fail) return ok(body);
              if (status == 0) throw StateError('offline');
              return ApiResponse(status, const {'error': 'busy'});
            });
          },
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('handoff-failed')), findsNothing);
        expect(find.byKey(const Key('handoff-retry-message')), findsOneWidget);
        fail = false;
        await tester.tap(find.byKey(const Key('handoff-retry')));
        await tester.pumpAndSettle();
        expect(find.text('Sign in as Sam on this device?'), findsOneWidget);
        expect(browser.bodies['POST /api/handoff/preview']!.last, {
          'token': 'h1',
        });
      });
    }

    testWidgets('a used code says so', (tester) async {
      final browser = await pumpApp(
        tester,
        name: null,
        joinToken: 'h1',
        at: '/handoff',
        setUp: (b) => b.on(
          'POST /api/handoff/preview',
          (_) => const ApiResponse(410, {'error': 'gone'}),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('handoff-failed')), findsOneWidget);
      expect(browser.count('POST /api/handoff'), 0);
    });
  });

  group('room page', () {
    testWidgets('join requests: badge, sheet polling, approve', (tester) async {
      var waiting = [
        {'id': 7, 'userId': 'u_gus', 'name': 'Gus', 'avatar': 'pets:teal'},
      ];
      final browser = await pumpApp(
        tester,
        setUp: (b) {
          b
            ..member('main', ['join', 'invite'])
            ..on(
              'GET /api/rooms/main/join-requests',
              (_) => ApiResponse(200, {'requests': waiting}),
            )
            ..on('POST /api/rooms/main/join-requests/u_gus', (_) {
              waiting = [];
              return const ApiResponse(204);
            });
        },
      );
      await tester.pumpAndSettle();
      await goLive(tester, browser.transports.single);
      expect(
        find.descendant(
          of: find.byKey(const Key('room-menu-badge')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );

      await openJoinRequests(tester);
      await tester.pumpAndSettle();
      expect(find.text('Gus'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(AvatarBadge),
        ),
        findsOneWidget,
      );
      final before = browser.count('GET /api/rooms/main/join-requests');
      await tester.pump(const Duration(seconds: 10));
      expect(browser.count('GET /api/rooms/main/join-requests'), before + 1);

      await tester.tap(find.byKey(const Key('approve-u_gus')));
      await tester.pumpAndSettle();
      expect(
        browser.bodies['POST /api/rooms/main/join-requests/u_gus']!.single,
        {'approve': true, 'id': 7},
      );
      expect(find.text('Gus is in.'), findsOneWidget);
      expect(find.text('Nobody is waiting.'), findsOneWidget);
    });

    testWidgets('join requests tell a load failure from an empty list', (
      tester,
    ) async {
      var status = 503;
      final browser = await pumpApp(
        tester,
        setUp: (b) => b
          ..member('main', ['join', 'invite'])
          ..on(
            'GET /api/rooms/main/join-requests',
            (_) => status == 200
                ? const ApiResponse(200, {
                    'requests': [
                      {'userId': 'u_gus', 'name': 'Gus', 'avatar': null},
                    ],
                  })
                : ApiResponse(status, const {'error': 'no'}),
          ),
      );
      await tester.pumpAndSettle();
      await goLive(tester, browser.transports.single);
      await openJoinRequests(tester);
      await tester.pumpAndSettle();
      expect(find.text("Couldn't load join requests"), findsOneWidget);
      expect(find.text('Nobody is waiting.'), findsNothing);

      status = 200;
      await tester.tap(find.byKey(const Key('join-requests-retry')));
      await tester.pumpAndSettle();
      expect(find.text("Couldn't load join requests"), findsNothing);
      expect(find.text('Gus'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('room-menu-badge')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );

      status = 403;
      await tester.pump(const Duration(seconds: 30));
      await tester.pump();
      expect(
        find.descendant(
          of: find.byKey(const Key('room-menu-badge')),
          matching: find.text('1'),
        ),
        findsNothing,
      );
    });

    testWidgets('a stale request is dropped and the list refreshed', (
      tester,
    ) async {
      final browser = await pumpApp(
        tester,
        setUp: (b) => b
          ..member('main', ['join', 'invite'])
          ..on(
            'GET /api/rooms/main/join-requests',
            (_) => const ApiResponse(200, {
              'requests': [
                {'id': 3, 'userId': 'u_gus', 'name': 'Gus', 'avatar': null},
              ],
            }),
          )
          ..on(
            'POST /api/rooms/main/join-requests/u_gus',
            (_) => const ApiResponse(409, {'error': 'stale'}),
          ),
      );
      await tester.pumpAndSettle();
      await goLive(tester, browser.transports.single);
      await openJoinRequests(tester);
      await tester.pumpAndSettle();
      final gets = browser.count('GET /api/rooms/main/join-requests');
      final gate = Completer<void>();
      browser.gates['GET /api/rooms/main/join-requests'] = gate;
      await tester.tap(find.byKey(const Key('deny-u_gus')));
      await tester.pump();
      await tester.pump();
      expect(
        browser.bodies['POST /api/rooms/main/join-requests/u_gus']!.single,
        {'approve': false, 'id': 3},
      );
      expect(find.text('Someone already answered Gus.'), findsOneWidget);
      expect(find.byKey(const Key('deny-u_gus')), findsNothing);
      expect(browser.count('GET /api/rooms/main/join-requests'), gets + 1);
      browser.gates.remove('GET /api/rooms/main/join-requests');
      gate.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('a decided request leaves the list before the refresh', (
      tester,
    ) async {
      final browser = await pumpApp(
        tester,
        setUp: (b) => b
          ..member('main', ['join', 'invite'])
          ..on(
            'GET /api/rooms/main/join-requests',
            (_) => const ApiResponse(200, {
              'requests': [
                {'id': 1, 'userId': 'u_gus', 'name': 'Gus', 'avatar': null},
                {'id': 2, 'userId': 'u_ana', 'name': 'Ana', 'avatar': null},
              ],
            }),
          )
          ..on(
            'POST /api/rooms/main/join-requests/u_gus',
            (_) => const ApiResponse(204),
          ),
      );
      await tester.pumpAndSettle();
      await goLive(tester, browser.transports.single);
      await openJoinRequests(tester);
      await tester.pumpAndSettle();
      final gate = Completer<void>();
      browser.gates['GET /api/rooms/main/join-requests'] = gate;
      await tester.tap(find.byKey(const Key('approve-u_gus')));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('approve-u_gus')), findsNothing);
      expect(find.byKey(const Key('approve-u_ana')), findsOneWidget);
      browser.gates.remove('GET /api/rooms/main/join-requests');
      gate.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('no approve or deny without canGrantListener', (tester) async {
      final browser = await pumpApp(
        tester,
        setUp: (b) => b
          ..member('main', ['join', 'invite'], canGrantListener: false)
          ..on(
            'GET /api/rooms/main/join-requests',
            (_) => const ApiResponse(200, {
              'requests': [
                {'id': 3, 'userId': 'u_gus', 'name': 'Gus', 'avatar': null},
              ],
            }),
          ),
      );
      await tester.pumpAndSettle();
      await goLive(tester, browser.transports.single);
      await openJoinRequests(tester);
      await tester.pumpAndSettle();
      expect(find.text('Gus'), findsOneWidget);
      expect(find.byKey(const Key('approve-u_gus')), findsNothing);
      expect(find.byKey(const Key('deny-u_gus')), findsNothing);
    });

    testWidgets('no invite permission, no join requests', (tester) async {
      final browser = await pumpApp(
        tester,
        setUp: (b) => b.member('main', ['join']),
      );
      await tester.pumpAndSettle();
      await goLive(tester, browser.transports.single);
      expect(find.byKey(const Key('join-requests')), findsNothing);
      expect(browser.count('GET /api/rooms/main/join-requests'), 0);
      await tester.tap(find.byKey(const Key('room-menu')));
      await tester.pumpAndSettle();
      expect(find.text('Add another device'), findsOneWidget);
      expect(find.text('Join QR settings'), findsNothing);
    });

    testWidgets('join QR settings save mode and approval', (tester) async {
      final browser = await pumpApp(
        tester,
        setUp: (b) => b
          ..member('main', ['join', 'invite', 'manage_room'])
          ..on(
            'GET /api/rooms/main/join-requests',
            (_) => const ApiResponse(200, {'requests': []}),
          )
          ..on(
            'GET /api/rooms/main/join-settings',
            (_) =>
                const ApiResponse(200, {'mode': 'rotating', 'approval': false}),
          )
          ..on(
            'PUT /api/rooms/main/join-settings',
            (_) => const ApiResponse(204),
          ),
      );
      await tester.pumpAndSettle();
      await goLive(tester, browser.transports.single);
      await tester.tap(find.byKey(const Key('room-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Join QR settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Frozen'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('join-approval')));
      await tester.pumpAndSettle();
      expect(browser.bodies['PUT /api/rooms/main/join-settings'], [
        {'mode': 'frozen'},
        {'approval': true},
      ]);
      expect(
        find.text('The code stays the same for up to a day.'),
        findsOneWidget,
      );
    });

    testWidgets('join QR settings scroll on a short screen', (tester) async {
      tester.view
        ..physicalSize = const Size(640, 360)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final browser = await pumpApp(
        tester,
        setUp: (b) => b
          ..member('main', ['join', 'manage_room'])
          ..on(
            'GET /api/rooms/main/join-settings',
            (_) =>
                const ApiResponse(200, {'mode': 'rotating', 'approval': false}),
          )
          ..on(
            'PUT /api/rooms/main/join-settings',
            (_) => const ApiResponse(500, {'error': 'broken'}),
          ),
      );
      await tester.pumpAndSettle();
      await goLive(tester, browser.transports.single);
      await tester.tap(find.byKey(const Key('room-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Join QR settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('join-approval')));
      await tester.pumpAndSettle();
      final error = find.byKey(const Key('join-settings-error'));
      await tester.ensureVisible(error);
      await tester.pumpAndSettle();
      expect(tester.getRect(error).bottom, lessThanOrEqualTo(360));
      expect(
        find.ancestor(of: error, matching: find.byType(SingleChildScrollView)),
        findsOneWidget,
      );
    });

    testWidgets('no handoff in the menu unless the server allows it', (
      tester,
    ) async {
      final browser = await pumpApp(
        tester,
        setUp: (b) => b
          ..canHandoff = null
          ..member('main', ['join', 'manage_room']),
      );
      await tester.pumpAndSettle();
      await goLive(tester, browser.transports.single);
      await tester.tap(find.byKey(const Key('room-menu')));
      await tester.pumpAndSettle();
      expect(find.text('Add another device'), findsNothing);
      expect(find.text('Join QR settings'), findsOneWidget);
    });

    testWidgets(
      'with nothing else to offer the menu has display and sign out',
      (tester) async {
        final browser = await pumpApp(
          tester,
          setUp: (b) => b
            ..canHandoff = false
            ..member('main', ['join']),
        );
        await tester.pumpAndSettle();
        await goLive(tester, browser.transports.single);
        await tester.tap(find.byKey(const Key('room-menu')));
        await tester.pumpAndSettle();
        expect(
          [
            for (final item in RoomMenuItem.values)
              if (find
                  .byKey(Key('room-menu-${item.name}'))
                  .evaluate()
                  .isNotEmpty)
                item,
          ],
          [RoomMenuItem.openDisplay, RoomMenuItem.signOut],
        );
      },
    );

    testWidgets('a failed settings save reverts', (tester) async {
      final browser = await pumpApp(
        tester,
        setUp: (b) => b
          ..member('main', ['join', 'manage_room'])
          ..on(
            'GET /api/rooms/main/join-settings',
            (_) =>
                const ApiResponse(200, {'mode': 'rotating', 'approval': false}),
          )
          ..on(
            'PUT /api/rooms/main/join-settings',
            (_) => const ApiResponse(403, {'error': 'forbidden'}),
          ),
      );
      await tester.pumpAndSettle();
      await goLive(tester, browser.transports.single);
      await tester.tap(find.byKey(const Key('room-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Join QR settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hidden'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('join-settings-error')), findsOneWidget);
      expect(
        find.text('The code changes every couple of minutes.'),
        findsOneWidget,
      );
    });

    for (final (skew, label) in [
      (const Duration(minutes: 3), 'ahead'),
      (const Duration(minutes: -3), 'behind'),
    ]) {
      testWidgets('the handoff countdown follows the server clock ($label)', (
        tester,
      ) async {
        final browser = await pumpApp(
          tester,
          setUp: (b) => b.on('POST /api/me/handoff', (_) {
            final server = clock.now().subtract(skew);
            return ApiResponse(200, {
              'url': 'https://kookbox.test/handoff#t=hh',
              'serverNow': server.toIso8601String(),
              'expiresAt': server
                  .add(const Duration(seconds: 60))
                  .toIso8601String(),
            });
          }),
        );
        await tester.pumpAndSettle();
        await goLive(tester, browser.transports.single);
        await tester.tap(find.byKey(const Key('room-menu')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add another device'));
        await tester.pump();
        await tester.pump();
        expect(find.text('Works once, for 1:00'), findsOneWidget);
        await tester.pump(const Duration(seconds: 60));
        expect(find.text('This code has expired'), findsOneWidget);
      });
    }

    testWidgets('the handoff expiry is fixed when the code arrives', (
      tester,
    ) async {
      final browser = await pumpApp(
        tester,
        setUp: (b) => b.on('POST /api/me/handoff', (_) {
          final server = clock.now().add(const Duration(minutes: 3));
          return ApiResponse(200, {
            'url': 'https://kookbox.test/handoff#t=hh',
            'serverNow': server.toIso8601String(),
            'expiresAt': server
                .add(const Duration(seconds: 60))
                .toIso8601String(),
          });
        }),
      );
      await tester.pumpAndSettle();
      await goLive(tester, browser.transports.single);
      await tester.tap(find.byKey(const Key('room-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add another device'));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 30));
      tester.view.physicalSize = const Size(900, 700);
      addTearDown(tester.view.reset);
      await tester.pump();
      expect(find.text('Works once, for 0:30'), findsOneWidget);
    });

    testWidgets('new code hides the old QR while it loads', (tester) async {
      var n = 0;
      final browser = await pumpApp(
        tester,
        setUp: (b) => b.on('POST /api/me/handoff', (_) {
          n++;
          return ApiResponse(200, {
            'url': 'https://kookbox.test/handoff#t=h$n',
            'expiresAt': clock
                .now()
                .add(const Duration(seconds: 60))
                .toIso8601String(),
          });
        }),
      );
      await tester.pumpAndSettle();
      await goLive(tester, browser.transports.single);
      await tester.tap(find.byKey(const Key('room-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add another device'));
      await tester.pump();
      await tester.pump();
      expect(find.text('https://kookbox.test/handoff#t=h1'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      final gate = Completer<void>();
      browser.gates['POST /api/me/handoff'] = gate;
      await tester.ensureVisible(find.byKey(const Key('handoff-new')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('handoff-new')));
      await tester.pump();
      expect(find.text('https://kookbox.test/handoff#t=h1'), findsNothing);
      expect(find.bySemanticsLabel('Sign-in QR code'), findsNothing);
      gate.complete();
      await tester.pump();
      await tester.pump();
      expect(find.text('https://kookbox.test/handoff#t=h2'), findsOneWidget);
    });

    testWidgets('add another device shows a 60 s handoff code', (tester) async {
      final browser = await pumpApp(
        tester,
        setUp: (b) => b.on(
          'POST /api/me/handoff',
          (_) => ApiResponse(200, {
            'url': 'https://kookbox.test/handoff#t=hh',
            'expiresAt': clock
                .now()
                .add(const Duration(seconds: 60))
                .toIso8601String(),
          }),
        ),
      );
      await tester.pumpAndSettle();
      await goLive(tester, browser.transports.single);
      await tester.tap(find.byKey(const Key('room-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add another device'));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('https://kookbox.test/handoff#t=hh'), findsOneWidget);
      expect(find.bySemanticsLabel('Sign-in QR code'), findsOneWidget);
      expect(find.byKey(const Key('qr-local-only')), findsNothing);
      expect(find.text('Works once, for 1:00'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Works once, for 0:59'), findsOneWidget);
      await tester.pump(const Duration(seconds: 60));
      expect(find.text('This code has expired'), findsOneWidget);
      await tester.tap(find.byKey(const Key('handoff-new')));
      await tester.pump();
      await tester.pump();
      expect(browser.count('POST /api/me/handoff'), 2);
      expect(find.textContaining('Works once, for'), findsOneWidget);
    });
  });

  testWidgets(
    'a handoff code that names this computer warns that phones cannot open it',
    (tester) async {
      final browser = await pumpApp(
        tester,
        setUp: (b) => b.on(
          'POST /api/me/handoff',
          (_) => ApiResponse(200, {
            'url': 'http://localhost:8080/handoff#t=hh',
            'expiresAt': clock
                .now()
                .add(const Duration(seconds: 60))
                .toIso8601String(),
          }),
        ),
      );
      await tester.pumpAndSettle();
      await goLive(tester, browser.transports.single);
      await tester.tap(find.byKey(const Key('room-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add another device'));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const Key('qr-local-only')), findsOneWidget);
      expect(find.textContaining('KOOKBOX_JOIN_URL'), findsOneWidget);
    },
  );
}

Future<void> openJoinRequests(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('room-menu')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('join-requests')));
}
