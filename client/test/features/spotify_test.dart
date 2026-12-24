import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/platform/browser.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app.dart';
import '../support/fakes.dart';

const _link = 'https://open.spotify.com/track/4cOdK2wGLETKBW3PvgPWqT';

Result? _answerEvents(Command c) => c.hasListRoomEvents()
    ? Result(listRoomEvents: ListRoomEventsResult())
    : c.hasPing()
    ? Result(ping: PingResult())
    : null;

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

void main() {
  group('Spotify', () {
    testWidgets('badges Spotify results and links them', (tester) async {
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
        at: '/admin/main?section=spotifyAccount',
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

    testWidgets('elsewhere, Spotify account says where to connect', (
      tester,
    ) async {
      final browser = await pumpApp(
        tester,
        at: '/admin/main?section=spotifyAccount',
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
        at: '/admin/main?section=spotifyRoom',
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
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      browser.transports.single.answer = _answerEvents;
      await goLive(tester, browser.transports.single);
      expect(find.byKey(const Key('spotify-link')), findsNothing);
      await tester.tap(find.byKey(const Key('spotify-venue')));
      await settle(tester);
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
      expect(find.byKey(const Key('admin-menu')), findsOneWidget);
      expect(
        tester
            .widget<ListTile>(
              find.byKey(
                const Key('admin-section-spotifyAccount'),
                skipOffstage: false,
              ),
            )
            .selected,
        isTrue,
      );
    });

    testWidgets('the owner sets Spotify up from the app', (tester) async {
      var clientId = '';
      final browser = await pumpApp(
        tester,
        at: '/admin/main?section=spotifyAccount',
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
        at: '/admin/main?section=spotifyAccount',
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
      expect(find.byKey(const Key('spotify-client-env')), findsOneWidget);
      expect(find.byKey(const Key('spotify-client-change')), findsNothing);
      expect(find.byKey(const Key('spotify-client-remove')), findsNothing);
    });

    testWidgets('removing the app of a linked account asks first', (
      tester,
    ) async {
      final browser = await pumpApp(
        tester,
        at: '/admin/main?section=spotifyAccount',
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

    testWidgets('the room menu has no Spotify item', (tester) async {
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
            (_) =>
                const ApiResponse(200, {'configured': true, 'canManage': true}),
          ),
      );
      await tester.pumpAndSettle();
      await goLive(tester, browser.transports.single);
      await tester.tap(find.byKey(const Key('room-menu')));
      await tester.pumpAndSettle();
      expect(find.text('Admin ↗'), findsOneWidget);
      expect(find.text('Spotify'), findsNothing);
    });

    for (final (who, owner, configured, room, account) in [
      ('a manager, Spotify not set up', false, false, false, false),
      ('a manager, Spotify set up', false, true, true, false),
      ('the owner, Spotify not set up', true, false, false, true),
      ('the owner, Spotify set up', true, true, true, true),
    ]) {
      testWidgets('console Spotify sections for $who', (tester) async {
        final browser = await pumpApp(
          tester,
          at: '/admin/main',
          setUp: (b) => b
            ..serverOwner = owner
            ..member('main', ['join', 'manage_room'])
            ..on(
              'GET /api/rooms/main/spotify',
              (_) => ApiResponse(200, {
                'configured': configured,
                'canManage': true,
              }),
            ),
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        browser.transports.single.answer = _answerEvents;
        await goLive(tester, browser.transports.single);
        await settle(tester);
        expect(
          find.byKey(
            const Key('admin-section-spotifyRoom'),
            skipOffstage: false,
          ),
          room ? findsOneWidget : findsNothing,
        );
        expect(
          find.byKey(
            const Key('admin-section-spotifyAccount'),
            skipOffstage: false,
          ),
          account ? findsOneWidget : findsNothing,
        );
      });
    }

    testWidgets('the owner is told to link before choosing a device', (
      tester,
    ) async {
      final browser = await pumpApp(
        tester,
        at: '/admin/main?section=spotifyRoom',
        setUp: (b) => b
          ..serverOwner = true
          ..on(
            'GET /api/rooms/main/spotify',
            (_) =>
                const ApiResponse(200, {'configured': true, 'canManage': true}),
          )
          ..on(
            'GET /api/spotify',
            (_) =>
                const ApiResponse(200, {'configured': true, 'linked': false}),
          ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      browser.transports.single.answer = _answerEvents;
      await goLive(tester, browser.transports.single);
      expect(find.byKey(const Key('spotify-link-first')), findsOneWidget);
      expect(find.byKey(const Key('spotify-device')), findsNothing);
      expect(find.byKey(const Key('spotify-venue')), findsOneWidget);
    });

    testWidgets('the room section reloads after unlinking', (tester) async {
      var linked = true;
      final browser = await pumpApp(
        tester,
        at: '/admin/main?section=spotifyRoom',
        setUp: (b) => b
          ..serverOwner = true
          ..on(
            'GET /api/rooms/main/spotify',
            (_) =>
                const ApiResponse(200, {'configured': true, 'canManage': true}),
          )
          ..on(
            'GET /api/spotify',
            (_) => ApiResponse(200, {
              'configured': true,
              'clientId': '0123456789abcdef0123456789abcdef',
              'linked': linked,
              'termsAcked': true,
              'linkHere': true,
            }),
          )
          ..on(
            'GET /api/rooms/main/spotify/devices',
            (_) => const ApiResponse(200, {'devices': []}),
          )
          ..on('DELETE /api/spotify', (_) {
            linked = false;
            return const ApiResponse(204);
          }),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      browser.transports.single.answer = _answerEvents;
      await goLive(tester, browser.transports.single);
      await settle(tester);
      expect(find.byKey(const Key('spotify-device')), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(
          const Key('admin-section-spotifyAccount'),
          skipOffstage: false,
        ),
      );
      await settle(tester);
      await tester.tap(
        find.byKey(
          const Key('admin-section-spotifyAccount'),
          skipOffstage: false,
        ),
      );
      await settle(tester);
      await tester.tap(find.byKey(const Key('spotify-unlink')));
      await settle(tester);
      await tester.ensureVisible(
        find.byKey(const Key('admin-section-spotifyRoom'), skipOffstage: false),
      );
      await settle(tester);
      await tester.tap(
        find.byKey(const Key('admin-section-spotifyRoom'), skipOffstage: false),
      );
      await settle(tester);
      expect(find.byKey(const Key('spotify-device')), findsNothing);
      expect(find.byKey(const Key('spotify-link-first')), findsOneWidget);
    });

    Future<FakeBrowser> pumpLinked(
      WidgetTester tester, {
      required bool playlists,
      void Function(FakeBrowser b)? more,
    }) async {
      final browser = await pumpApp(
        tester,
        at: '/admin/main?section=spotifyAccount',
        setUp: (b) {
          b
            ..serverOwner = true
            ..on(
              'GET /api/rooms/main/spotify',
              (_) => const ApiResponse(200, {'configured': true}),
            )
            ..on(
              'GET /api/spotify',
              (_) => ApiResponse(200, {
                'configured': true,
                'clientId': '0123456789abcdef0123456789abcdef',
                'linked': true,
                'termsAcked': true,
                'linkHere': true,
                'playlistsGranted': playlists,
              }),
            )
            ..on(
              'GET /api/rooms/main/spotify/devices',
              (_) => const ApiResponse(200, {'devices': []}),
            );
          more?.call(b);
        },
      );
      await settle(tester);
      await goLive(tester, browser.transports.single);
      return browser;
    }

    testWidgets('a link without playlist access asks to link again', (
      tester,
    ) async {
      await pumpLinked(tester, playlists: false);
      expect(find.byKey(const Key('spotify-playlists-relink')), findsOneWidget);
      expect(find.byKey(const Key('spotify-import')), findsNothing);
    });

    testWidgets('the owner imports an own playlist with tags', (tester) async {
      var state = <String, Object?>{'state': 'idle'};
      final browser = await pumpLinked(
        tester,
        playlists: true,
        more: (b) => b
          ..on(
            'GET /api/spotify/imports/current',
            (_) => ApiResponse(200, state),
          )
          ..on(
            'GET /api/spotify/playlists?offset=0',
            (_) => const ApiResponse(200, {
              'playlists': [
                {
                  'id': 'mine',
                  'name': 'Party',
                  'owner': 'Me',
                  'tracks': 150,
                  'importable': true,
                },
                {
                  'id': 'theirs',
                  'name': 'Hits',
                  'owner': 'Friend',
                  'tracks': 20,
                  'importable': false,
                },
              ],
              'more': false,
            }),
          )
          ..on('POST /api/spotify/imports', (_) {
            state = {
              'id': 1,
              'state': 'running',
              'playlist': 'Party',
              'tags': ['party', 'summer'],
              'total': 150,
              'done': 0,
            };
            return ApiResponse(202, state);
          }),
      );
      final t = browser.transports.single;
      t.answer = (c) => c.hasListTags()
          ? Result(
              listTags: ListTagsResult(
                tags: [LibraryTag(name: 'party', tracks: 5)],
              ),
            )
          : null;
      await tester.tap(find.byKey(const Key('spotify-import')));
      await tester.pumpAndSettle();

      ButtonStyleButton start() => tester.widget<ButtonStyleButton>(
        find.byKey(const Key('spotify-import-start')),
      );
      expect(start().onPressed, isNull);
      expect(
        tester
            .widget<ListTile>(find.byKey(const Key('spotify-playlist-theirs')))
            .enabled,
        isFalse,
      );
      expect(find.textContaining("Spotify won't share it"), findsOneWidget);
      await tester.tap(find.byKey(const Key('spotify-playlist-open-theirs')));
      expect(browser.opened, ['https://open.spotify.com/playlist/theirs']);
      await tester.tap(find.byKey(const Key('spotify-playlist-mine')));
      await tester.tap(find.byKey(const Key('spotify-import-tag-party')));
      await tester.enterText(
        find.byKey(const Key('spotify-import-new-tag')),
        'Summer!',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('spotify-import-tag-summer')),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const Key('spotify-import-new-tag')),
        'Christmas',
      );
      await tester.ensureVisible(find.byKey(const Key('spotify-import-start')));
      await tester.tap(find.byKey(const Key('spotify-import-start')));
      await tester.pumpAndSettle();
      expect(browser.bodies['POST /api/spotify/imports'], [
        {
          'playlist': 'mine',
          'tags': ['christmas', 'party', 'summer'],
        },
      ]);
      expect(find.text('Read 0 of 150 tracks'), findsOneWidget);

      state = {
        'id': 1,
        'state': 'done',
        'playlist': 'Party',
        'tags': ['party', 'summer'],
        'total': 150,
        'done': 150,
        'added': 147,
        'existing': 1,
        'skipped': 2,
      };
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(
        find.text('Imported. Added 147, 1 already in the library, 2 skipped.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('spotify-import-cancel')), findsNothing);
    });

    testWidgets('a pasted link the server refuses shows why', (tester) async {
      await pumpLinked(
        tester,
        playlists: true,
        more: (b) => b
          ..on(
            'GET /api/spotify/imports/current',
            (_) => const ApiResponse(200, {'state': 'idle'}),
          )
          ..on(
            'GET /api/spotify/playlists?offset=0',
            (_) => const ApiResponse(200, {'playlists': [], 'more': false}),
          )
          ..on(
            'POST /api/spotify/imports',
            (_) => const ApiResponse(422, {
              'error': 'Spotify only lets Kookbox read playlists this account owns or collaborates on.',
            }),
          ),
      );
      await tester.tap(find.byKey(const Key('spotify-import')));
      await tester.pumpAndSettle();
      expect(find.text('This account has no playlists.'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('spotify-import-link')),
        'https://open.spotify.com/playlist/37i9dQZF1DXcBWIGoYBM5M',
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('spotify-import-start')));
      await tester.tap(find.byKey(const Key('spotify-import-start')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Spotify only lets Kookbox read playlists this account owns or collaborates on.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('reopening shows a running import, which can be stopped', (
      tester,
    ) async {
      var state = <String, Object?>{
        'id': 4,
        'state': 'running',
        'playlist': 'Party',
        'total': 300,
        'done': 100,
        'added': 90,
      };
      final browser = await pumpLinked(
        tester,
        playlists: true,
        more: (b) => b
          ..on(
            'GET /api/spotify/imports/current',
            (_) => ApiResponse(200, state),
          )
          ..on(
            'GET /api/spotify/playlists?offset=0',
            (_) => const ApiResponse(200, {'playlists': [], 'more': false}),
          )
          ..on('DELETE /api/spotify/imports/current?id=4', (_) {
            state = {...state, 'state': 'cancelled'};
            return const ApiResponse(204);
          }),
      );
      await tester.tap(find.byKey(const Key('spotify-import')));
      await tester.pumpAndSettle();
      expect(find.text('Read 100 of 300 tracks'), findsOneWidget);
      await tester.tap(find.byKey(const Key('spotify-import-cancel')));
      await tester.pumpAndSettle();
      expect(
        browser.calls,
        contains('DELETE /api/spotify/imports/current?id=4'),
      );
      expect(find.text('Stopped. Added 90.'), findsOneWidget);
    });
  });
}
