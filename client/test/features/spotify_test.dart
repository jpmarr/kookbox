import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/platform/browser.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app.dart';

const _link = 'https://open.spotify.com/track/4cOdK2wGLETKBW3PvgPWqT';

void main() {
  group('Spotify', () {
    testWidgets(
      'shows a Spotify group with a badge and the link in the info popup',
      (tester) async {
        final browser = await pumpApp(
          tester,
          setUp: (b) => b.on(
            'GET /api/rooms/main/spotify',
            (_) => const ApiResponse(200, {'available': true}),
          ),
        );
        await tester.pumpAndSettle();
        final t = browser.transports.single;
        await goLive(tester, t);
        await openMusic(tester, t);
        await tester.enterText(find.byKey(const Key('search')), 'never');
        await tester.pump(const Duration(milliseconds: 300));
        final search = t.sent.last;
        expect(search.search.merged, isTrue);
        t.pushResult(
          Result(
            commandId: search.id,
            search: SearchResult(
              groups: [
                SearchGroup(
                  source: 'library',
                  label: 'Library',
                  status: SearchGroupStatus.SEARCH_GROUP_STATUS_OK,
                ),
                SearchGroup(
                  source: 'spotify',
                  label: 'Spotify',
                  status: SearchGroupStatus.SEARCH_GROUP_STATUS_OK,
                  tracks: [
                    Track(
                      ref: TrackRef(
                        source: 'spotify',
                        id: '4cOdK2wGLETKBW3PvgPWqT',
                      ),
                      title: 'Never',
                      link: _link,
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
        await tester.pump();
        await tester.pump();
        expect(find.byKey(const Key('group-spotify')), findsOneWidget);
        expect(find.byKey(const Key('source-link')), findsNothing);
        await tester.tap(find.byKey(const Key('source-badge')));
        expect(browser.opened, [_link]);
        await tester.longPress(find.text('Never'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('library-action-info')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('track-info')), findsOneWidget);
        expect(find.text('Open Spotify'), findsOneWidget);
        await tester.tap(find.byKey(const Key('source-link')));
        expect(browser.opened, [_link, _link]);
      },
    );

    testWidgets('hides the Spotify search where it cannot play', (
      tester,
    ) async {
      final browser = await pumpApp(
        tester,
        setUp: (b) => b.on(
          'GET /api/rooms/main/spotify',
          (_) => const ApiResponse(200, {
            'available': false,
            'reason': "Spotify isn't set up in this room",
          }),
        ),
      );
      await tester.pumpAndSettle();
      await goLive(tester, browser.transports.single);
      expect(find.byKey(const Key('search-source')), findsNothing);
      expect(find.text('Spotify'), findsNothing);
    });

    testWidgets('the server owner acknowledges the terms, then links', (
      tester,
    ) async {
      var acked = false;
      final browser = await pumpApp(
        tester,
        setUp: (b) => b
          ..serverOwner = true
          ..member('main', ['join', 'manage_room'])
          ..on(
            'GET /api/rooms/main/join-requests',
            (_) => const ApiResponse(200, {'requests': []}),
          )
          ..on(
            'GET /api/rooms/main/spotify',
            (_) => const ApiResponse(200, {
              'available': false,
              'reason': "Spotify isn't set up in this room",
              'canManage': true,
              'enabled': false,
              'deviceId': '',
              'deviceName': '',
            }),
          )
          ..on(
            'GET /api/spotify',
            (_) => ApiResponse(200, {
              'linked': false,
              'termsAcked': acked,
              'termsVersion': '2027-01-07',
              'policyUrl': 'https://developer.spotify.com/policy',
              'redirectUri': 'http://127.0.0.1:8080/api/spotify/callback',
              'linkHere': true,
            }),
          )
          ..on('POST /api/spotify/terms', (_) {
            acked = true;
            return const ApiResponse(204);
          })
          ..on(
            'POST /api/spotify/link',
            (_) => const ApiResponse(200, {
              'url': 'https://accounts.spotify.com/authorize?state=s',
            }),
          ),
      );
      await tester.pumpAndSettle();
      await goLive(tester, browser.transports.single);
      await tester.tap(find.byKey(const Key('room-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spotify'));
      await tester.pumpAndSettle();
      ButtonStyleButton link() => tester.widget<ButtonStyleButton>(
        find.byKey(const Key('spotify-link')),
      );
      expect(find.text('Spotify is not linked'), findsOneWidget);
      expect(link().onPressed, isNull);
      await tester.tap(find.byKey(const Key('spotify-ack')));
      await tester.pumpAndSettle();
      expect(find.text('Acknowledged'), findsOneWidget);
      await tester.tap(find.byKey(const Key('spotify-link')));
      await tester.pumpAndSettle();
      expect(browser.navigations, [
        'https://accounts.spotify.com/authorize?state=s',
      ]);
      await tester.tap(find.text('Read the policy'));
      expect(browser.opened, ['https://developer.spotify.com/policy']);
    });

    testWidgets('elsewhere, the sheet says where to connect Spotify', (
      tester,
    ) async {
      final browser = await pumpApp(
        tester,
        setUp: (b) => b
          ..serverOwner = true
          ..member('main', ['join', 'manage_room'])
          ..on(
            'GET /api/rooms/main/join-requests',
            (_) => const ApiResponse(200, {'requests': []}),
          )
          ..on(
            'GET /api/rooms/main/spotify',
            (_) => const ApiResponse(200, {
              'available': false,
              'reason': "Spotify isn't set up in this room",
              'canManage': true,
            }),
          )
          ..on(
            'GET /api/spotify',
            (_) => const ApiResponse(200, {
              'linked': false,
              'termsAcked': true,
              'linkHere': false,
              'linkFrom': 'http://localhost:8080',
            }),
          ),
      );
      await tester.pumpAndSettle();
      await goLive(tester, browser.transports.single);
      await tester.tap(find.byKey(const Key('room-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spotify'));
      await tester.pumpAndSettle();
      expect(
        find.text('Open Kookbox at http://localhost:8080 to connect Spotify.'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<ButtonStyleButton>(find.byKey(const Key('spotify-link')))
            .onPressed,
        isNull,
      );
    });

    testWidgets('a room manager marks the room for venue use', (tester) async {
      var venue = false;
      final browser = await pumpApp(
        tester,
        setUp: (b) => b
          ..member('main', ['join', 'manage_room'])
          ..on(
            'GET /api/rooms/main/join-requests',
            (_) => const ApiResponse(200, {'requests': []}),
          )
          ..on(
            'GET /api/rooms/main/spotify',
            (_) => ApiResponse(200, {
              'available': !venue,
              'reason': venue ? 'Spotify is off in this room' : '',
              'canManage': true,
              'venueUse': venue,
            }),
          )
          ..on('PUT /api/rooms/main/spotify', (body) {
            venue = body!['venueUse']! as bool;
            return const ApiResponse(204);
          }),
      );
      await tester.pumpAndSettle();
      await goLive(tester, browser.transports.single);
      await tester.tap(find.byKey(const Key('room-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spotify').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('spotify-link')), findsNothing);
      await tester.tap(find.byKey(const Key('spotify-venue')));
      await tester.pumpAndSettle();
      expect(browser.bodies['PUT /api/rooms/main/spotify'], [
        {'venueUse': true},
      ]);
      expect(find.text('Spotify is off'), findsOneWidget);
    });

    testWidgets('shows the link result when Spotify sends the owner back', (
      tester,
    ) async {
      final browser = await pumpApp(
        tester,
        at: '/?spotify=scope',
        setUp: (b) => b.serverOwner = true,
      );
      await tester.pumpAndSettle();
      await goLive(tester, browser.transports.single);
      expect(find.byKey(const Key('spotify-link-result')), findsOneWidget);
      expect(find.textContaining('playback permissions'), findsOneWidget);
    });

    testWidgets('the owner sets Spotify up from the app', (tester) async {
      var clientId = '';
      final browser = await pumpApp(
        tester,
        setUp: (b) => b
          ..serverOwner = true
          ..on(
            'GET /api/rooms/main/spotify',
            (_) => ApiResponse(200, {
              'configured': clientId.isNotEmpty,
              'available': false,
              'reason': "Spotify isn't set up on this server",
              'enabled': false,
              'deviceId': '',
              'deviceName': '',
            }),
          )
          ..on(
            'GET /api/spotify',
            (_) => ApiResponse(200, {
              'configured': clientId.isNotEmpty,
              'clientId': clientId,
              'linked': false,
              'termsVersion': '2027-01-07',
              'redirectUri': 'http://127.0.0.1:8080/api/spotify/callback',
              'linkHere': true,
            }),
          )
          ..on('PUT /api/spotify/client', (body) {
            clientId = body!['clientId']! as String;
            return const ApiResponse(204);
          }),
      );
      await tester.pumpAndSettle();
      await goLive(tester, browser.transports.single);
      await tester.tap(find.byKey(const Key('room-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spotify'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('spotify-setup')), findsOneWidget);
      expect(
        find.text('http://127.0.0.1:8080/api/spotify/callback'),
        findsOneWidget,
      );
      await tester.tap(find.text('Open the dashboard'));
      expect(browser.opened, ['https://developer.spotify.com/dashboard']);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async => call.method == 'Clipboard.setData'
            ? throw PlatformException(code: 'denied')
            : null,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.tap(find.byKey(const Key('spotify-copy-redirect')));
      await tester.pumpAndSettle();
      expect(find.textContaining("won't copy here"), findsOneWidget);
      ButtonStyleButton save() => tester.widget<ButtonStyleButton>(
        find.byKey(const Key('spotify-client-save')),
      );
      await tester.enterText(
        find.byKey(const Key('spotify-client-id')),
        'nope',
      );
      await tester.pump();
      expect(save().onPressed, isNull);
      await tester.enterText(
        find.byKey(const Key('spotify-client-id')),
        '0123456789abcdef0123456789ABCDEF',
      );
      await tester.pump();
      await tester.ensureVisible(find.byKey(const Key('spotify-client-save')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('spotify-client-save')));
      await tester.pumpAndSettle();
      expect(browser.bodies['PUT /api/spotify/client'], [
        {'clientId': '0123456789abcdef0123456789ABCDEF'},
      ]);
      expect(find.byKey(const Key('spotify-setup')), findsNothing);
      expect(find.byKey(const Key('spotify-app')), findsOneWidget);
      expect(find.byKey(const Key('spotify-link')), findsOneWidget);
    });

    testWidgets('a client ID from the server environment is read-only', (
      tester,
    ) async {
      final browser = await pumpApp(
        tester,
        setUp: (b) => b
          ..serverOwner = true
          ..on(
            'GET /api/rooms/main/spotify',
            (_) => const ApiResponse(200, {'configured': true}),
          )
          ..on(
            'GET /api/spotify',
            (_) => const ApiResponse(200, {
              'configured': true,
              'clientId': '0123456789abcdef0123456789abcdef',
              'clientIdFromEnv': true,
              'linkHere': true,
            }),
          ),
      );
      await tester.pumpAndSettle();
      await goLive(tester, browser.transports.single);
      await tester.tap(find.byKey(const Key('room-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spotify'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('spotify-client-env')), findsOneWidget);
      expect(find.byKey(const Key('spotify-client-change')), findsNothing);
      expect(find.byKey(const Key('spotify-client-remove')), findsNothing);
    });

    testWidgets('removing the app of a linked account asks first', (
      tester,
    ) async {
      final browser = await pumpApp(
        tester,
        setUp: (b) => b
          ..serverOwner = true
          ..on(
            'GET /api/rooms/main/spotify',
            (_) => const ApiResponse(200, {'configured': true}),
          )
          ..on(
            'GET /api/spotify',
            (_) => const ApiResponse(200, {
              'configured': true,
              'clientId': '0123456789abcdef0123456789abcdef',
              'linked': true,
              'linkHere': true,
            }),
          )
          ..on(
            'GET /api/rooms/main/spotify/devices',
            (_) => const ApiResponse(200, {'devices': []}),
          )
          ..on('PUT /api/spotify/client', (_) => const ApiResponse(204)),
      );
      await tester.pumpAndSettle();
      await goLive(tester, browser.transports.single);
      await tester.tap(find.byKey(const Key('room-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spotify'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('spotify-client-remove')));
      await tester.pumpAndSettle();
      expect(find.text('Remove the Spotify app?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(browser.bodies['PUT /api/spotify/client'], isNull);
      await tester.tap(find.byKey(const Key('spotify-client-remove')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm')));
      await tester.pumpAndSettle();
      expect(browser.bodies['PUT /api/spotify/client'], [
        {'clientId': ''},
      ]);
    });

    testWidgets('room managers see no Spotify menu until it is set up', (
      tester,
    ) async {
      final browser = await pumpApp(
        tester,
        setUp: (b) => b
          ..member('main', ['join', 'manage_room'])
          ..on(
            'GET /api/rooms/main/join-requests',
            (_) => const ApiResponse(200, {'requests': []}),
          )
          ..on(
            'GET /api/rooms/main/spotify',
            (_) => const ApiResponse(200, {
              'configured': false,
              'canManage': true,
            }),
          ),
      );
      await tester.pumpAndSettle();
      await goLive(tester, browser.transports.single);
      await tester.tap(find.byKey(const Key('room-menu')));
      await tester.pumpAndSettle();
      expect(find.text('Spotify'), findsNothing);
    });
  });
}
