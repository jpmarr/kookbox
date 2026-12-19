import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/features/room/member_sheet.dart';
import 'package:kookbox_client/features/room/room_menu.dart';
import 'package:kookbox_client/protocol/protocol.dart' show Result;
import 'package:material_ui/material_ui.dart';

import '../support/app.dart';
import '../support/fakes.dart';
import '../support/skinned.dart';

void main() {
  void size(WidgetTester tester, Size s) {
    tester.view.physicalSize = s;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<FakeBrowser> room(
    WidgetTester tester, {
    String? skin,
    void Function(FakeBrowser)? setUp,
  }) async {
    final browser = await pumpApp(tester, skin: skin, setUp: setUp);
    await tester.pumpAndSettle();
    await goLive(tester, browser.transports.single);
    await tester.pump(const Duration(seconds: 1));
    return browser;
  }

  for (final skin in skinIds) {
    testWidgets('$skin: wide, the view tabs sit centred in the header row', (
      tester,
    ) async {
      size(tester, const Size(1280, 800));
      await room(tester, skin: skin);
      final tabs = tester.getRect(find.byKey(const Key('view-tabs')));
      expect(tabs.center.dx, closeTo(640, 1));
      expect(
        tabs.center.dy,
        closeTo(tester.getCenter(find.byKey(const Key('room-menu'))).dy, 4),
        reason: 'one row with the menu',
      );
      final menu = tester.getRect(find.byKey(const Key('room-menu')));
      final avatar = tester.getRect(find.byKey(const Key('profile-button')));
      expect(menu.right, lessThanOrEqualTo(avatar.left + .5));
      expect(avatar.right, greaterThan(1280 - 20), reason: 'right-aligned');
    });

    testWidgets('$skin: narrow, the view tabs take a second row', (
      tester,
    ) async {
      size(tester, const Size(390, 844));
      await room(tester, skin: skin);
      expect(tester.takeException(), isNull);
      final tabs = tester.getRect(find.byKey(const Key('view-tabs')));
      final menu = tester.getRect(find.byKey(const Key('room-menu')));
      expect(tabs.top, greaterThan(menu.bottom - 2));
      expect(tabs.center.dx, closeTo(195, 1));
      expect(tabs.width, lessThanOrEqualTo(390));
      final dock = tester.getRect(find.byKey(const Key('request')));
      expect(dock.bottom, lessThanOrEqualTo(844));
    });
  }

  for (final skin in skinIds) {
    testWidgets('$skin: a listener\'s lone Request sits at the foot', (
      tester,
    ) async {
      size(tester, const Size(390, 844));
      await room(tester, skin: skin);
      expect(find.byKey(const Key('transport-bar')), findsNothing);
      final request = tester.getRect(find.byKey(const Key('request')));
      expect(request.bottom, greaterThan(844 - 120));
      expect(request.right, greaterThan(390 - 90));
    });
  }

  testWidgets('a short landscape screen keeps the tabs on one row', (
    tester,
  ) async {
    size(tester, const Size(640, 360));
    await room(tester);
    expect(tester.takeException(), isNull);
    final tabs = tester.getRect(find.byKey(const Key('view-tabs')));
    final menu = tester.getRect(find.byKey(const Key('room-menu')));
    expect(tabs.center.dy, closeTo(menu.center.dy, 6));
    expect(tabs.center.dx, closeTo(320, 1));
  });

  testWidgets('the menu keeps its state across the header breakpoint', (
    tester,
  ) async {
    size(tester, const Size(1280, 800));
    await room(tester);
    final before = tester.state(find.byType(RoomMenu));
    tester.view.physicalSize = const Size(390, 844);
    await tester.pump();
    expect(identical(tester.state(find.byType(RoomMenu)), before), isTrue);
  });

  testWidgets('the avatar opens the profile settings', (tester) async {
    size(tester, const Size(1280, 800));
    await room(tester);
    await tester.tap(find.byKey(const Key('profile-button')));
    await tester.pumpAndSettle();
    expect(find.byType(ProfileSheet), findsOneWidget);
  });

  testWidgets('the overflow holds every header action for a manager', (
    tester,
  ) async {
    size(tester, const Size(1280, 800));
    await room(
      tester,
      setUp: (b) => b.member('main', ['join', 'invite', 'manage_room']),
    );
    expect(find.byTooltip('Display'), findsNothing);
    await tester.tap(find.byKey(const Key('room-menu')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('join-requests')), findsOneWidget);
    expect(find.byKey(const Key('self-pair')), findsOneWidget);
    expect(
      [
        for (final item in RoomMenuItem.values)
          if (find.byKey(Key('room-menu-${item.name}')).evaluate().isNotEmpty)
            item,
      ],
      [
        RoomMenuItem.handoff,
        RoomMenuItem.devices,
        RoomMenuItem.joinSettings,
        RoomMenuItem.theme,
        RoomMenuItem.signOut,
      ],
    );
  });

  testWidgets('the dock shows Request on every view', (tester) async {
    size(tester, const Size(1280, 800));
    final browser = await room(tester);
    browser.transports.single.answer = (c) => Result();
    for (final label in ['Music', 'Users', 'Charts', 'Playlist']) {
      await tester.tap(find.byTooltip(label).first);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('request')), findsOneWidget, reason: label);
    }
  });
}
