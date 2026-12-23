import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/platform/browser.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app.dart';
import '../support/fakes.dart';
import '../support/skinned.dart';

void main() {
  final listen = find.byKey(const Key('listen'));

  Future<FakeBrowser> room(WidgetTester tester, {String? skin}) async {
    final browser = await pumpApp(tester, skin: skin);
    await tester.pumpAndSettle();
    await goLive(tester, browser.transports.single);
    browser.transports.single.answer = (_) => Result();
    return browser;
  }

  Future<void> start(WidgetTester tester, FakeBrowser browser) async {
    await tester.tap(listen);
    await tester.pump();
    browser.audio.emit(AudioEvent.playing);
    await tester.pump();
    expect(find.byTooltip('Stop listening'), findsOneWidget);
  }

  for (final skin in skinIds) {
    testWidgets('$skin: the room is silent until Listen is tapped', (
      tester,
    ) async {
      final browser = await room(tester, skin: skin);
      expect(find.byTooltip('Listen on this device'), findsOneWidget);
      expect(browser.audio.played, isEmpty);

      await start(tester, browser);
      expect(browser.audio.played.single, startsWith('/rooms/main/stream.mp3'));

      await tester.tap(listen);
      await tester.pump(const Duration(minutes: 1));
      expect(find.byTooltip('Listen on this device'), findsOneWidget);
      expect(browser.audio.played, hasLength(1));
      expect(browser.audio.stops, 1);
    });
  }

  testWidgets('listening carries on across the tabs', (tester) async {
    final browser = await room(tester);
    await start(tester, browser);
    for (final tab in ['Music', 'Users', 'Charts', 'Playlist']) {
      await tester.tap(find.byTooltip(tab).first);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byTooltip('Stop listening'), findsOneWidget, reason: tab);
    }
    expect(browser.audio.played, hasLength(1));
    expect(browser.audio.stops, 0);
    expect(browser.audio.disposed, isFalse);
    await tester.tap(listen);
    await tester.pump();
  });

  testWidgets('Open display hands the sound over', (tester) async {
    final browser = await room(tester);
    await start(tester, browser);
    await tester.tap(find.byKey(const Key('room-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('room-menu-openDisplay')));
    await tester.pumpAndSettle();
    expect(browser.opened, ['/display?room=main']);
    expect(find.byTooltip('Listen on this device'), findsOneWidget);
    expect(browser.audio.stops, 1);
  });

  testWidgets('a lock-screen pause stops listening', (tester) async {
    final browser = await room(tester);
    await start(tester, browser);
    browser.audio.emit(AudioEvent.paused);
    await tester.pump(const Duration(minutes: 1));
    expect(find.byTooltip('Listen on this device'), findsOneWidget);
    expect(browser.audio.played, hasLength(1));
  });

  testWidgets('losing the room stops listening', (tester) async {
    final browser = await room(tester);
    await start(tester, browser);
    browser.transports.last.serverClose(1006);
    await tester.pump(const Duration(seconds: 3));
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
    expect(browser.audio.stops, 1);
    expect(tester.widget<IconButton>(listen).onPressed, isNull);
    await tester.pump(const Duration(seconds: 11));
  });

  testWidgets('leaving the room ends the sound', (tester) async {
    final browser = await room(tester);
    await start(tester, browser);
    await tester.pumpWidget(const SizedBox());
    expect(browser.audio.disposed, isTrue);
  });
}
