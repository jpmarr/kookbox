import 'package:fixnum/fixnum.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/app/router.dart';
import 'package:kookbox_client/main.dart';
import 'package:kookbox_client/motion/fx_level.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/skin/registry.dart';
import 'package:kookbox_client/state/providers.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

Future<FakeBrowser> pumpApp(
  WidgetTester tester, {
  String? name = 'jo',
  bool devAuth = true,
  String? joinToken,
  String? at,
  int? meFailure,
  String? displayRoom,
  void Function(FakeBrowser)? setUp,
  String? skin,
}) async {
  final browser = FakeBrowser(name: name, devAuth: devAuth)
    ..joinToken = joinToken
    ..meFailure = meFailure
    ..displayRoom = displayRoom;
  setUp?.call(browser);
  final container = ProviderContainer(
    overrides: [browserProvider.overrideWithValue(browser)],
  );
  addTearDown(container.dispose);
  container.read(fxOverrideProvider.notifier).set(FxLevel.off);
  if (skin != null) container.read(skinOverrideProvider.notifier).set(skin);
  await tester.runAsync(() => startSession(container));
  if (at != null) container.read(routerProvider).go(at);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const KookboxApp()),
  );
  await tester.pump();
  return browser;
}

Future<void> goLive(
  WidgetTester tester,
  FakeTransport t, {
  String room = 'main',
}) async {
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
      room,
      1,
      now: entry('np', title: 'Now Song'),
      queue: [entry('f1', title: 'Filler One')],
    ),
  );
  await tester.pump();
  await tester.pump();
}

/// Opens the Music tab and answers the library's first window with [artists].
Future<void> openMusic(
  WidgetTester tester,
  FakeTransport t, {
  List<LibraryNode> artists = const [],
}) async {
  await tester.tap(find.byTooltip('Music'));
  await tester.pump();
  await tester.pump();
  final browse = t.sent.lastWhere((c) => c.hasBrowse());
  t.pushResult(
    Result(
      commandId: browse.id,
      browse: BrowseResult(nodes: artists),
    ),
  );
  await tester.pump();
  await tester.pump();
}

Finder roomTitle(String room) => find.byWidgetPredicate(
  (w) => w is Text && w.key == const Key('room-name') && w.data == room,
);
