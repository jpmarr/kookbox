import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/features/room/member_sheet.dart';
import 'package:kookbox_client/features/room/room_menu.dart';
import 'package:kookbox_client/features/room/room_shell.dart';
import 'package:kookbox_client/skin/skin.dart';
import 'package:kookbox_client/protocol/protocol.dart' show Result;
import 'package:material_ui/material_ui.dart';

import '../support/app.dart';
import '../support/fakes.dart';
import '../support/skinned.dart';

void main() {
  setUpAll(() async {
    final font = File('assets/fonts/Figtree-Variable.ttf').readAsBytesSync();
    await (FontLoader(
      'Figtree',
    )..addFont(Future.value(ByteData.sublistView(font)))).load();
  });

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

  bool inline(WidgetTester tester) =>
      (tester.getCenter(find.byKey(const Key('view-tabs'))).dy -
              tester.getCenter(find.byKey(const Key('room-menu'))).dy)
          .abs() <
      4;

  Future<double> cutoff(WidgetTester tester) async {
    var w = 1000.0;
    while (true) {
      tester.view.physicalSize = Size(w - 1, 800);
      await tester.pump();
      if (!inline(tester)) break;
      w--;
    }
    tester.view.physicalSize = Size(w, 800);
    await tester.pump();
    return w;
  }

  for (final skin in skinIds) {
    testWidgets('$skin: the tabs drop only when the parts no longer fit', (
      tester,
    ) async {
      size(tester, const Size(1000, 800));
      final browser = await room(tester, skin: skin);
      browser.transports.single.answer = (c) => Result();
      final w = await cutoff(tester);
      if (skin == 'neo-gel') expect(w, lessThan(700));
      expect(inline(tester), isTrue);
      final tabs = tester.getRect(find.byKey(const Key('view-tabs')));
      final room_ = tester.getRect(find.byKey(const Key('room-name')));
      final menu = tester.getRect(find.byKey(const Key('room-menu')));
      expect(tabs.center.dx, closeTo(w / 2, 1));
      expect(room_.right + 12, lessThanOrEqualTo(tabs.left + .5));
      expect(tabs.right + 12, lessThanOrEqualTo(menu.left + .5));
      expect(tester.takeException(), isNull);

      for (final width in [w, w - 1]) {
        tester.view.physicalSize = Size(width, 800);
        await tester.pump();
        final expected = inline(tester);
        expect(expected, width == w);
        for (final tab in [1, 2, 3, 0]) {
          await tester.tap(
            find
                .descendant(
                  of: find.byKey(const Key('view-tabs')),
                  matching: find.byType(InkWell),
                )
                .at(tab),
          );
          await tester.pump(const Duration(milliseconds: 300));
          await tester.pump(const Duration(milliseconds: 300));
          expect(inline(tester), expected, reason: 'tab $tab at $width');
        }
      }
    });

    testWidgets('$skin: a long room name truncates before the tabs', (
      tester,
    ) async {
      size(tester, const Size(1280, 800));
      await pumpSkinned(
        tester,
        skin: skin,
        RoomHeader(
          roomId: 'the-very-long-saturday-night-kitchen-disco-karaoke-room',
          name: 'jo',
          tabs: TabBarData(
            tabs: const [
              (Icons.queue_music, 'Playlist'),
              (Icons.library_music, 'Music'),
              (Icons.people, 'Users'),
              (Icons.bar_chart, 'Charts'),
            ],
            selected: 0,
            onSelect: (_) {},
          ),
          menu: IconButton(
            key: const Key('room-menu'),
            onPressed: () {},
            icon: const Icon(Icons.more_vert),
          ),
        ),
      );
      expect(inline(tester), isTrue);
      final tabs = tester.getRect(find.byKey(const Key('view-tabs')));
      final room_ = tester.getRect(find.byKey(const Key('room-name')));
      expect(tabs.center.dx, closeTo(640, 1));
      expect(room_.right + 12, lessThanOrEqualTo(tabs.left + .5));
      expect(tester.takeException(), isNull);
    });

    testWidgets('$skin: large text still lays the header out', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      size(tester, const Size(1280, 800));
      await room(tester, skin: skin);
      for (final width in [1280.0, 700.0, 390.0]) {
        tester.view.physicalSize = Size(width, 800);
        await tester.pump();
        expect(tester.takeException(), isNull, reason: '$width');
        final tabs = tester.getRect(find.byKey(const Key('view-tabs')));
        expect(tabs.center.dx, closeTo(width / 2, 1), reason: '$width');
        expect(tabs.width, lessThanOrEqualTo(width), reason: '$width');
      }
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

  testWidgets('with Figtree, the tabs stay inline below the old 720 cutoff', (
    tester,
  ) async {
    size(tester, const Size(721, 800));
    await room(tester);
    expect(inline(tester), isTrue);
    tester.view.physicalSize = const Size(700, 800);
    await tester.pump();
    expect(inline(tester), isTrue);
    expect(
      tester.getCenter(find.byKey(const Key('view-tabs'))).dx,
      closeTo(350, 1),
    );
  });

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
    tester.view.physicalSize = const Size(568, 320);
    await tester.pump();
    final name = tester.getRect(find.byKey(const Key('room-name')));
    expect(name.width, greaterThan(20), reason: 'the room name stays visible');
    expect(
      name.right + 12,
      lessThanOrEqualTo(
        tester.getRect(find.byKey(const Key('view-tabs'))).left + .5,
      ),
    );
  });

  testWidgets('a text-scale change on a mounted header moves the cutoff', (
    tester,
  ) async {
    size(tester, const Size(1000, 800));
    await room(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    final changed = await cutoff(tester);
    await tester.pumpWidget(const SizedBox());
    await room(tester);
    await tester.pumpAndSettle();
    expect(await cutoff(tester), changed);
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
    expect(
      [
        for (final item in RoomMenuItem.values)
          if (find.byKey(Key('room-menu-${item.name}')).evaluate().isNotEmpty)
            item,
      ],
      [
        RoomMenuItem.openDisplay,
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
