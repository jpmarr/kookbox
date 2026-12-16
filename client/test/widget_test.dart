import 'package:fixnum/fixnum.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/app/router.dart';
import 'package:kookbox_client/main.dart';
import 'package:kookbox_client/platform/browser.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/state/providers.dart';

import 'support/fakes.dart';

Future<FakeBrowser> pumpApp(WidgetTester tester, {String? name = 'jo'}) async {
  final browser = FakeBrowser();
  if (name != null) browser.settings[devNameKey] = name;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [browserProvider.overrideWithValue(browser)],
      child: const KookboxApp(),
    ),
  );
  await tester.pump();
  return browser;
}

Future<void> goLive(WidgetTester tester, FakeTransport t) async {
  t.open();
  await tester.pump();
  t.pushResult(
    Result(
      commandId: t.sent.last.id,
      joinRoom: JoinRoomResult(epoch: 'e1', seq: Int64(1)),
    ),
  );
  t.pushEvent(
    snapshotEvent(
      'main',
      1,
      now: entry('np', title: 'Now Song'),
      queue: [entry('f1', title: 'Filler One')],
    ),
  );
  await tester.pump();
  await tester.pump();
}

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
    expect(browser.settings[devNameKey], 'jo');
    expect(find.text('kookbox · main'), findsOneWidget);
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
    expect(find.text('Artist — requested by jo'), findsOneWidget);
  });

  testWidgets('a tab whose stored identity changed is sent to sign in', (
    tester,
  ) async {
    final browser = await pumpApp(tester);
    await tester.pumpAndSettle();
    await goLive(tester, browser.transports.single);
    browser.settings[devNameKey] = 'someone-else';
    browser.transports.single.serverClose(1006);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Join'), findsOneWidget);
    expect(browser.posted, ['jo']);
  });

  testWidgets('display offers no speaker for an unknown room', (tester) async {
    final browser = await pumpApp(tester);
    ProviderScope.containerOf(tester.element(find.byType(KookboxApp)))
        .read(routerProvider)
        .go('/display?room=nope');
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

  testWidgets('display starts the speaker on a tap', (tester) async {
    final browser = await pumpApp(tester);
    final router = ProviderScope.containerOf(
      tester.element(find.byType(KookboxApp)),
    ).read(routerProvider);
    router.go('/display');
    await tester.pumpAndSettle();
    await goLive(tester, browser.transports.last);
    expect(find.text('Now Song'), findsOneWidget);
    await tester.tap(find.byKey(const Key('start-speaker')));
    await tester.pump();
    expect(browser.audio.played.single, startsWith('/rooms/main/stream.mp3'));
    browser.audio.emit(AudioEvent.playing);
    await tester.pump();
    expect(find.text('Speaker on'), findsOneWidget);
  });
}
