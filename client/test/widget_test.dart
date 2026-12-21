import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/platform/browser.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/features/signin/join_page.dart';
import 'package:kookbox_client/state/providers.dart';
import 'package:kookbox_client/ui/avatar.dart';

import 'support/app.dart';
import 'support/skinned.dart';
import 'support/fakes.dart';

void main() {
  testWidgets('without a name the app asks to sign in, then opens the room', (
    tester,
  ) async {
    final browser = await pumpApp(tester, name: null);
    await tester.pumpAndSettle();
    expect(find.text('Join'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('name')), 'jo');
    await tester.tap(find.text('Join'));
    await tester.pumpAndSettle();
    expect(browser.posted, contains('jo'));
    expect(roomTitle('main'), findsOneWidget);
    await goLive(tester, browser.transports.single);
  });

  testWidgets('room shows now playing and the queue, then search and request', (
    tester,
  ) async {
    final browser = await pumpApp(tester);
    await tester.pumpAndSettle();
    final t = browser.transports.single;
    await goLive(tester, t);
    expect(find.text('Now Song'), findsOneWidget);
    expect(find.text('Filler One'), findsOneWidget);

    await openMusic(tester, t);
    await tester.enterText(find.byKey(const Key('search')), 'hello');
    await tester.pump(const Duration(milliseconds: 300));
    final search = t.sent.last;
    expect(search.search.query, 'hello');
    t.pushResult(
      Result(
        commandId: search.id,
        search: SearchResult(
          tracks: [
            Track(
              ref: TrackRef(source: 'local', id: '9'),
              title: 'Hello Song',
            ),
          ],
          total: 1,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Hello Song'), findsOneWidget);

    await tester.tap(find.text('Request'));
    await tester.pump();
    final req = t.sent.last;
    expect(req.request.track.id, '9');
    t.pushResult(
      Result(
        commandId: req.id,
        request: RequestResult(entryIds: ['r1']),
      ),
    );
    t.pushEvent(
      queueEvent('main', 2, [
        insertOp(0, entry('r1', title: 'Hello Song', by: 'dev:jo')),
      ]),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Requested Hello Song'), findsOneWidget);
    await tester.tap(find.byTooltip('Playlist'));
    await tester.pump();
    expect(find.byTooltip('requested by jo'), findsOneWidget);
  });

  testWidgets('a device whose session ended is sent to sign in', (
    tester,
  ) async {
    final browser = await pumpApp(tester);
    await tester.pumpAndSettle();
    await goLive(tester, browser.transports.single);
    browser.name = null;
    browser.transports.single.serverClose(1006);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Join'), findsOneWidget);
    expect(browser.posted, isEmpty);
  });

  testWidgets('a revoked device (4003) is told it was signed out', (
    tester,
  ) async {
    final browser = await pumpApp(tester, devAuth: false);
    await tester.pumpAndSettle();
    await goLive(tester, browser.transports.single);
    browser.transports.single.serverClose(4003);
    await tester.pumpAndSettle();
    expect(find.text('This device was signed out.'), findsOneWidget);
    expect(
      find.text('Ask someone in the room for an invite link or QR code.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('name')), findsNothing);
  });

  testWidgets('an invite link signs a new device in and opens its room', (
    tester,
  ) async {
    final browser = await pumpApp(
      tester,
      name: null,
      devAuth: false,
      joinToken: 'tok',
      at: '/join',
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('join-name')), 'Gus');
    await tester.tap(find.byKey(const Key('join-submit')));
    await tester.pumpAndSettle();
    expect(browser.posted, ['join:tok:Gus']);
    expect(roomTitle('main'), findsOneWidget);
    await goLive(tester, browser.transports.single);
  });

  testWidgets('an owner link signs in as the owner, not someone new', (
    tester,
  ) async {
    final browser = await pumpApp(
      tester,
      name: null,
      devAuth: false,
      joinToken: 'tok',
      at: '/join',
      setUp: (b) => b.on(
        'POST /api/join/preview',
        (_) => const ApiResponse(200, {
          'signInAs': {'userId': 'u_Jim', 'name': 'Jim', 'avatar': 'bolt:teal'},
        }),
      ),
    );
    await tester.pumpAndSettle();
    expect(browser.bodies['POST /api/join/preview']!.single, {'token': 'tok'});
    expect(find.byKey(const Key('join-owner')), findsOneWidget);
    expect(find.byKey(const Key('join-name')), findsNothing);
    expect(find.byType(AvatarPicker), findsNothing);
    browser.avatar = 'bolt:teal';
    final me = browser.gates['GET /api/me'] = Completer<void>();
    await tester.tap(find.text('Sign in as owner'));
    await tester.pump();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(JoinPage)),
    );
    expect(container.read(sessionProvider).avatar, 'bolt:teal');
    me.complete();
    browser.gates.remove('GET /api/me');
    await tester.pumpAndSettle();
    expect(browser.posted, ['join:tok:Jim']);
    expect(browser.lastJoin?.containsKey('avatar'), isFalse);
    expect(roomTitle('main'), findsOneWidget);
    await goLive(tester, browser.transports.single);
  });

  testWidgets('a join whose session check fails still opens the room', (
    tester,
  ) async {
    final browser = await pumpApp(
      tester,
      name: null,
      devAuth: false,
      joinToken: 'tok',
      at: '/join',
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('join-name')), 'Gus');
    browser.meFailure = 503;
    await tester.tap(find.byKey(const Key('join-submit')));
    await tester.pumpAndSettle();
    expect(browser.lastJoin?['as'], '');
    expect(browser.posted, ['join:tok:Gus']);
    expect(roomTitle('main'), findsOneWidget);
    browser.meFailure = null;
    for (var i = 0; i < 120 && browser.transports.isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    await goLive(tester, browser.transports.single);
  });

  testWidgets('a malformed invite link says it is incomplete', (tester) async {
    await pumpApp(
      tester,
      name: null,
      devAuth: false,
      joinToken: '',
      at: '/join',
    );
    await tester.pumpAndSettle();
    expect(
      find.text('This invite link is incomplete. Open the whole link again.'),
      findsOneWidget,
    );
  });

  testWidgets('an unreachable server at start offers a retry', (tester) async {
    final browser = await pumpApp(tester, meFailure: 503);
    await tester.pumpAndSettle();
    expect(find.text("Can't reach kookbox right now."), findsOneWidget);
    browser.meFailure = null;
    await tester.tap(find.byKey(const Key('retry')));
    await tester.pumpAndSettle();
    expect(roomTitle('main'), findsOneWidget);
    await goLive(tester, browser.transports.single);
  });

  testWidgets('a failed sign-out keeps the device signed in', (tester) async {
    final browser = await pumpApp(tester);
    await tester.pumpAndSettle();
    await goLive(tester, browser.transports.single);
    browser.signOutStatus = 503;
    await tester.tap(find.byKey(const Key('room-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('room-menu-signOut')));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Sign-out failed'), findsOneWidget);
    expect(roomTitle('main'), findsOneWidget);
    expect(browser.name, 'jo');
  });

  testWidgets('a used-up invite shows the server message', (tester) async {
    final browser =
        await pumpApp(
            tester,
            name: null,
            devAuth: false,
            joinToken: 'tok',
            at: '/join',
          )
          ..joinResponse = const ApiResponse(410, {
            'error': 'this link has expired',
          });
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('join-name')), 'Gus');
    await tester.tap(find.byKey(const Key('join-submit')));
    await tester.pumpAndSettle();
    expect(find.text('this link has expired'), findsOneWidget);
    expect(browser.transports, isEmpty);
  });

  testWidgets('requester names come from the server', (tester) async {
    final browser = await pumpApp(tester);
    await tester.pumpAndSettle();
    final t = browser.transports.single;
    await goLive(tester, t);
    t.pushEvent(
      queueEvent('main', 2, [
        insertOp(
          0,
          entry('r1', title: 'Named', by: 'u_abc')..requestedByName = 'Gus',
        ),
      ]),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byTooltip('requested by Gus'), findsOneWidget);
  });

  testWidgets('display offers no speaker for an unknown room', (tester) async {
    final browser = await pumpApp(
      tester,
      name: 'Display · nope',
      displayRoom: 'nope',
      at: '/display',
    );
    await tester.pumpAndSettle();
    final t = browser.transports.last;
    t.open();
    await tester.pump();
    t.pushResult(
      Result(
        commandId: t.sent.last.id,
        error: Error(code: ErrorCode.ERROR_CODE_INVALID),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('No such room'), findsOneWidget);
    expect(find.byKey(const Key('start-speaker')), findsNothing);
    await tester.pump(const Duration(seconds: 11));
  });

  testWidgets('display starts the speaker by itself', (tester) async {
    final browser = await pumpApp(
      tester,
      name: 'Display · main',
      displayRoom: 'main',
      at: '/display',
    );
    await tester.pump();
    await goLive(tester, browser.transports.last);
    expect(find.text('Now Song'), findsOneWidget);
    expect(browser.audio.played.single, startsWith('/rooms/main/stream.mp3'));
    browser.audio.emit(AudioEvent.playing);
    await tester.pump();
    expect(find.text('Speaker on'), findsOneWidget);

    await revealDisplayBar(tester);
    await tester.tap(find.text('Stop speaker'));
    await tester.pump();
    expect(browser.settings['kookbox.speaker'], 'off');
    expect(find.text('Speaker off'), findsOneWidget);
  });

  testWidgets('Open display opens the room display and keeps the sign-in', (
    tester,
  ) async {
    final browser = await pumpApp(tester);
    await tester.pumpAndSettle();
    await goLive(tester, browser.transports.single);
    await tester.tap(find.byKey(const Key('room-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('room-menu-openDisplay')));
    await tester.pumpAndSettle();
    expect(browser.opened, ['/display?room=main']);
    expect(browser.calls.where((c) => c.startsWith('POST')), isEmpty);
    expect(roomTitle('main'), findsOneWidget);
  });

  testWidgets('a member sees the display of their room with their sign-in', (
    tester,
  ) async {
    final browser = await pumpApp(
      tester,
      at: '/display?room=main',
      setUp: (b) => b.member('main', ['join']),
    );
    await tester.pump();
    await goLive(tester, browser.transports.last);
    expect(find.text('Now Song'), findsOneWidget);
    expect(browser.audio.played.single, startsWith('/rooms/main/stream.mp3'));
    expect(find.byKey(const Key('pair-code')), findsNothing);
    expect(browser.calls.where((c) => c.contains('/api/display')), isEmpty);
  });

  testWidgets('the display of a room you are not in offers pairing', (
    tester,
  ) async {
    final browser = await pumpApp(tester, at: '/display?room=elsewhere');
    await tester.pump();
    expect(browser.transports, isEmpty);
    expect(browser.calls, contains('POST /api/display/pair'));
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('the speaker works without storage', (tester) async {
    final browser = await pumpApp(
      tester,
      name: 'Display · main',
      displayRoom: 'main',
      at: '/display',
    );
    await tester.pump();
    await goLive(tester, browser.transports.last);
    browser.storageFails = true;
    browser.audio.emit(AudioEvent.playing);
    await tester.pump();
    await revealDisplayBar(tester);
    await tester.tap(find.text('Stop speaker'));
    await tester.pump();
    expect(find.text('Speaker off'), findsOneWidget);
    expect(browser.audio.stops, greaterThan(0));
  });

  testWidgets('a speaker stopped earlier waits for a tap', (tester) async {
    final browser = await pumpApp(
      tester,
      name: 'Display · main',
      displayRoom: 'main',
      at: '/display',
      setUp: (b) => b.settings['kookbox.speaker'] = 'off',
    );
    await tester.pump();
    await goLive(tester, browser.transports.last);
    expect(browser.audio.played, isEmpty);
    await tester.tap(find.byKey(const Key('start-speaker')));
    await tester.pump();
    expect(browser.audio.played, hasLength(1));
    expect(browser.settings.containsKey('kookbox.speaker'), isFalse);
  });

  testWidgets('a blocked speaker starts on a tap anywhere', (tester) async {
    final browser = await pumpApp(
      tester,
      name: 'Display · main',
      displayRoom: 'main',
      at: '/display',
      setUp: (b) => b.audio.refuse = PlaybackBlocked(),
    );
    await tester.pump();
    await goLive(tester, browser.transports.last);
    expect(find.text('Tap anywhere to start the speaker'), findsOneWidget);
    expect(browser.gestures, hasLength(2), reason: 'speaker and cue primer');

    browser.audio.refuse = null;
    browser.gesture();
    await tester.pump();
    expect(browser.audio.played, hasLength(2));
    expect(browser.gestures, isEmpty);
    expect(find.text('Connecting to the stream…'), findsOneWidget);
  });

  for (final skin in skinIds) {
    testWidgets('$skin: display shows what the speaker is playing out', (
      tester,
    ) async {
      final browser = await pumpApp(
        tester,
        name: 'Display · main',
        displayRoom: 'main',
        at: '/display',
        skin: skin,
      );
      await tester.pump();
      final t = browser.transports.last;
      await goLive(tester, t);
      final song = entry('a', title: 'Heard Song')..track.durationMs = 120000;
      t.pushEvent(
        Event(
          roomId: 'main',
          seq: Int64(1),
          snapshot: Snapshot(
            epoch: 'e2',
            nowPlaying: song,
            nowPlayingStartsAtStreamPosMs: Int64(1000),
          ),
        ),
      );
      await tester.pump();
      t.pushEvent(
        Event(
          roomId: 'main',
          seq: Int64(2),
          trackChanged: TrackChanged(
            entry: entry('b', title: 'Next Song'),
            startsAtStreamPosMs: Int64(91000),
          ),
        ),
      );
      browser.audio
        ..positionSeconds = 31.5
        ..emit(AudioEvent.playing);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(find.text('Heard Song'), findsOneWidget);
      expect(find.text('0:30'), findsOneWidget);
      expect(find.text(skin == 'minimal' ? '2:00' : '−1:30'), findsOneWidget);

      browser.audio.positionSeconds = 91.2;
      await tester.pump(const Duration(milliseconds: 20));
      expect(find.text('Next Song'), findsOneWidget);
      expect(find.byKey(const Key('track-progress')), findsNothing);

      browser.audio.emit(AudioEvent.error);
      await tester.pump();
      expect(find.text('Next Song'), findsOneWidget);
      await tester.pump(const Duration(minutes: 1));
    });
  }
}

Future<void> revealDisplayBar(WidgetTester tester) async {
  await tester.tapAt(const Offset(400, 300));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}
