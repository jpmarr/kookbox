import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/platform/browser.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app.dart';

const _link = 'https://open.spotify.com/track/4cOdK2wGLETKBW3PvgPWqT';

void main() {
  group('Spotify', () {
    testWidgets('shows a Spotify group with attribution', (tester) async {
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
      await tester.tap(find.byKey(const Key('source-link')));
      expect(browser.opened, [_link]);
    });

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
  });
}
