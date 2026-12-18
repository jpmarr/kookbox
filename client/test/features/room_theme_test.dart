import 'package:fixnum/fixnum.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/protocol/protocol.dart' as pb;
import 'package:kookbox_client/skin/registry.dart';
import 'package:kookbox_client/skin/skin.dart';
import 'package:kookbox_client/skin/skin_scope.dart';
import 'package:kookbox_client/theme/core_tokens.dart';
import 'package:kookbox_client/theme/resolver.dart';
import 'package:kookbox_client/theme/server_theme.dart';
import 'package:kookbox_client/theme/tokens.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app.dart';
import '../support/fakes.dart';

pb.Event themeEvent(
  int seq, {
  String skin = 'neo-gel',
  Map<String, pb.TokenValue> tokens = const {},
  List<String> fx = const [],
  String event = '',
  String room = '',
}) => pb.Event(
  roomId: 'main',
  seq: Int64(seq),
  themeChanged: pb.ThemeChanged(
    theme: pb.ResolvedTheme(
      skinId: skin,
      tokens: tokens.entries,
      fx: fx,
      activeEventId: event,
      roomTokensJson: room,
    ),
  ),
);

pb.TokenValue number(double n) => pb.TokenValue(number: n);
pb.TokenValue color(String c) => pb.TokenValue(color: c);

ThemeTokens shownTokens(WidgetTester tester) =>
    SkinScope.of(tester.element(find.byType(Scaffold).first)).tokens;

String shownSkin(WidgetTester tester) =>
    SkinScope.of(tester.element(find.byType(Scaffold).first)).skin.id;

void main() {
  final skins = ProviderContainer().read(skinRegistryProvider);

  group('themeFromProto', () {
    test('keeps valid tokens and fills the rest from the skin', () {
      final t = themeFromProto(
        pb.ResolvedTheme(
          skinId: 'minimal',
          tokens: {
            'color.accent': color('#FF112233'),
            'radius.tile': number(99),
            'gone.token': number(1),
          }.entries,
          fx: ['snow', 'confetti'],
          activeEventId: 'xmas',
        ),
        skins,
      );
      final minimal = skins['minimal']!;
      expect(t.skinId, 'minimal');
      expect(t.tokens.color(Tk.accent), const Color(0xFF112233));
      expect(
        t.tokens.number(Tk.radiusTile),
        minimal.schema.defaults.number(Tk.radiusTile),
      );
      expect(t.tokens.keys.toSet(), minimal.schema.defaults.keys.toSet());
      expect(t.fx, isEmpty);
      expect(t.activeEventId, 'xmas');
    });

    test('an unknown skin falls back to the default', () {
      final t = themeFromProto(
        pb.ResolvedTheme(skinId: 'retired', fx: ['snow']),
        skins,
      );
      expect(t.skinId, defaultSkinId);
      expect(t.fx, {FxSlot.snow});
      expect(t.activeEventId, isNull);
    });

    test('overrides are the difference from the skin defaults', () {
      final skin = skins[defaultSkinId]!;
      final tokens = skin.schema.defaults.apply(
        skin.schema.validate({
          'color.accent': '#ABCDEF',
          'radius.tile': 3,
        }).patch,
      );
      expect(themeOverrides(skin, tokens), {
        'color.accent': '#FFABCDEF',
        'radius.tile': 3.0,
      });
    });
  });

  test('a released owner never clears a newer owner\'s theme', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final server = container.read(serverThemeProvider.notifier);
    final a = Object(), b = Object();
    final theme = resolveTheme(skins['minimal']!);
    server.set(resolveTheme(skins[defaultSkinId]!), owner: a);
    server.set(theme, owner: b);
    server.release(a);
    expect(container.read(serverThemeProvider), theme);
    server.release(b);
    expect(container.read(serverThemeProvider), isNull);
  });

  testWidgets('the room page tweens to a ThemeChanged and switches skin', (
    tester,
  ) async {
    final browser = await pumpApp(tester);
    await tester.pumpAndSettle();
    await goLive(tester, browser.transports.single);
    final from = shownTokens(tester).number(Tk.radiusTile);

    browser.transports.single.pushEvent(
      themeEvent(2, tokens: {'radius.tile': number(40)}, fx: ['snow']),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final mid = shownTokens(tester).number(Tk.radiusTile);
    expect(mid, greaterThan(from));
    expect(mid, lessThan(40));
    await tester.pump(const Duration(seconds: 1));
    expect(shownTokens(tester).number(Tk.radiusTile), 40);
    expect(find.byKey(const Key('fx-snow')), findsOneWidget);

    browser.transports.single.pushEvent(themeEvent(3, skin: 'minimal'));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(shownSkin(tester), 'minimal');
    expect(find.byKey(const Key('fx-snow')), findsNothing);
  });

  testWidgets('the display follows the room theme', (tester) async {
    final browser = await pumpApp(
      tester,
      name: 'Display · main',
      displayRoom: 'main',
      at: '/display',
    );
    await tester.pump();
    await goLive(tester, browser.transports.last);
    browser.transports.last.pushEvent(
      themeEvent(
        2,
        skin: 'minimal',
        tokens: {'color.accent': color('#FF00AA00')},
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(shownSkin(tester), 'minimal');
    expect(shownTokens(tester).color(Tk.accent), const Color(0xFF00AA00));
  });

  Future<FakeBrowser> openSheet(WidgetTester tester) async {
    final browser = await pumpApp(tester, setUp: (b) => b.serverOwner = true);
    await tester.pumpAndSettle();
    await goLive(tester, browser.transports.single);
    await tester.tap(find.byKey(const Key('room-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Room theme'));
    await tester.pumpAndSettle();
    return browser;
  }

  FilledButton apply(WidgetTester tester) =>
      tester.widget<FilledButton>(find.byKey(const Key('theme-apply')));

  testWidgets('the owner sheet validates locally and sends the theme', (
    tester,
  ) async {
    final browser = await openSheet(tester);
    final t = browser.transports.single;

    await tester.enterText(
      find.byKey(const Key('theme-json')),
      '{"color.accent": "orange"}',
    );
    await tester.pump();
    expect(find.textContaining('color.accent:'), findsOneWidget);
    expect(apply(tester).onPressed, isNull);

    await tester.tap(find.byKey(const Key('theme-preset-Sunset')));
    await tester.pump();
    expect(find.textContaining('color.accent:'), findsNothing);
    await tester.tap(find.byKey(const Key('theme-apply')));
    await tester.pump();
    final sent = t.sent.last;
    expect(sent.updateRoomTheme.skinId, defaultSkinId);
    expect(sent.updateRoomTheme.tokensJson, contains('#FF7A45'));

    t.pushResult(
      pb.Result(
        commandId: sent.id,
        error: pb.Error(
          code: pb.ErrorCode.ERROR_CODE_INVALID,
          detail: 'radius.tile: must be between 0.0 and 48.0',
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(
      find.text('radius.tile: must be between 0.0 and 48.0'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('theme-apply')));
    await tester.pump();
    t.pushResult(
      pb.Result(
        commandId: t.sent.last.id,
        updateRoomTheme: pb.UpdateRoomThemeResult(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('theme-json')), findsNothing);
  });

  testWidgets('the owner sheet starts from the room\'s current theme', (
    tester,
  ) async {
    final browser = await pumpApp(tester, setUp: (b) => b.serverOwner = true);
    await tester.pumpAndSettle();
    await goLive(tester, browser.transports.single);
    browser.transports.single.pushEvent(
      themeEvent(
        2,
        skin: 'minimal',
        tokens: {'rule.width': number(3), 'color.accent': color('#FF112233')},
        event: 'xmas',
        room: '{"rule.width":3}',
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('room-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Room theme'));
    await tester.pumpAndSettle();
    expect(find.text('Minimal'), findsWidgets);
    final json = tester
        .widget<TextField>(find.byKey(const Key('theme-json')))
        .controller!
        .text;
    expect(json, contains('"rule.width": 3'));
    expect(json, isNot(contains('color.accent')));
  });

  testWidgets('listeners get no theme entry', (tester) async {
    final browser = await pumpApp(tester);
    await tester.pumpAndSettle();
    await goLive(tester, browser.transports.single);
    expect(find.text('Room theme'), findsNothing);
    if (find.byKey(const Key('room-menu')).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(const Key('room-menu')));
      await tester.pumpAndSettle();
      expect(find.text('Room theme'), findsNothing);
    }
  });

  testWidgets('the owner sheet waits for the room before loading', (
    tester,
  ) async {
    final browser = await pumpApp(tester, setUp: (b) => b.serverOwner = true);
    await tester.pumpAndSettle();
    final t = browser.transports.single;
    await tester.tap(find.byKey(const Key('room-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Room theme'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('theme-json')), findsNothing);
    await goLive(tester, t);
    t.pushEvent(
      themeEvent(2, skin: 'minimal', tokens: {'rule.width': number(3)}),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('theme-json')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('theme-json')), '{}');
    await tester.tap(find.byKey(const Key('theme-apply')));
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byKey(const Key('theme-json'))).enabled,
      isFalse,
    );
    Navigator.of(tester.element(find.byKey(const Key('theme-json')))).pop();
    t.pushResult(
      pb.Result(
        commandId: t.sent.last.id,
        updateRoomTheme: pb.UpdateRoomThemeResult(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('room-menu')), findsOneWidget);
  });
}
