import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/features/skins_demo/skins_demo_page.dart';
import 'package:kookbox_client/fx/fx_host.dart';
import 'package:kookbox_client/fx/weather.dart';
import 'package:kookbox_client/motion/fx_level.dart';
import 'package:kookbox_client/motion/motion_scope.dart';
import 'package:kookbox_client/skin/registry.dart';
import 'package:kookbox_client/skin/skin_scope.dart';
import 'package:kookbox_client/theme/art_palette.dart';
import 'package:kookbox_client/theme/core_tokens.dart';
import 'package:material_ui/material_ui.dart';

import '../support/skinned.dart';

Future<ProviderContainer> pumpDemo(WidgetTester tester, Size size) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    overrides: [artPaletteProvider.overrideWith((ref, url) async => const [])],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        builder: (_, child) => MotionScope(child: SkinScope(child: child!)),
        home: const SkinsDemoPage(),
      ),
    ),
  );
  return container;
}

Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  for (final (size, label) in [
    (const Size(390, 844), 'phone'),
    (const Size(1280, 800), 'wide'),
  ]) {
    for (final id in skinIds) {
      testWidgets('$id renders every slot on a $label', (tester) async {
        final container = await pumpDemo(tester, size);
        container.read(skinOverrideProvider.notifier).set(id);
        await settle(tester);
        final scroll = find.byType(Scrollable).first;
        for (final title in [
          'Playing tile',
          'Display hero',
          'Poll',
          'Tab bar',
          'Balloon',
          'Avatars',
          'Chart rows',
          'Quota strip',
          'Toast',
          'Resolved tokens',
        ]) {
          await tester.scrollUntilVisible(
            find.text(title),
            200,
            scrollable: scroll,
          );
          expect(tester.takeException(), isNull, reason: title);
        }
      });
    }
  }

  testWidgets('the skin picker switches skins at runtime', (tester) async {
    final container = await pumpDemo(tester, const Size(1280, 800));
    await tester.tap(find.text('Minimal'));
    await settle(tester);
    expect(container.read(activeSkinProvider).id, 'minimal');
    final ctx = tester.element(find.byType(SkinsDemoPage));
    expect(Theme.of(ctx).brightness, Brightness.light);
    await tester.tap(find.text('Neo-gel'));
    await settle(tester);
    expect(container.read(activeSkinProvider).id, 'neo-gel');
  });

  testWidgets('Christmas snows only where the skin supports it', (
    tester,
  ) async {
    final container = await pumpDemo(tester, const Size(1280, 800));
    container.read(fxOverrideProvider.notifier).set(FxLevel.off);
    await tester.tap(find.byKey(const Key('toggle-Christmas')));
    await settle(tester);
    expect(find.byKey(const Key('fx-snow')), findsOneWidget);
    expect(container.read(resolvedThemeProvider).activeEventId, 'christmas');

    FxHostState host() => tester.state(find.byType(FxHost));
    expect(host().underGame, isNull);
    container.read(fxOverrideProvider.notifier).set(FxLevel.full);
    await tester.pump();
    expect(find.byKey(const Key('fx-snow')), findsNothing);
    expect(host().underGame?.children.whereType<SnowField>(), hasLength(1));
    container.read(fxOverrideProvider.notifier).set(FxLevel.off);
    await settle(tester);

    container.read(skinOverrideProvider.notifier).set('minimal');
    await settle(tester);
    expect(find.byKey(const Key('fx-snow')), findsNothing);

    container.read(skinOverrideProvider.notifier).set('neo-gel');
    await tester.tap(find.byKey(const Key('toggle-Christmas')));
    await settle(tester);
    expect(find.byKey(const Key('fx-snow')), findsNothing);
    expect(container.read(resolvedThemeProvider).activeEventId, isNull);
  });

  test('the Christmas preview matches the built-in pack', () {
    final pack = jsonDecode(
      File('../internal/theme/packs/christmas.json').readAsStringSync(),
    ) as Map<String, Object?>;
    final skins = pack['skins']! as Map<String, Object?>;
    expect(christmas.keys.toSet(), skins.keys.toSet());
    for (final MapEntry(:key, :value) in christmas.entries) {
      final want = skins[key]! as Map<String, Object?>;
      expect(value.patch, want['patch'], reason: key);
      expect(
        value.fx.map((f) => f.name).toSet(),
        (want['fx']! as List).toSet(),
      );
      expect(value.priority, pack['priority']);
    }
  });

  testWidgets('Christmas uses the variant for the picked skin', (tester) async {
    final container = await pumpDemo(tester, const Size(1280, 800));
    container.read(fxOverrideProvider.notifier).set(FxLevel.off);
    await tester.tap(find.byKey(const Key('toggle-Christmas')));
    await settle(tester);
    await tester.tap(find.text('Minimal'));
    await settle(tester);
    final th = container.read(resolvedThemeProvider);
    expect(th.activeEventId, 'christmas');
    expect(th.tokens.color(Tk.accent), const Color(0xFF1B6B35));
    expect(find.textContaining('Theme rejected'), findsNothing);
  });

  testWidgets('an invalid room theme is reported and ignored', (tester) async {
    final container = await pumpDemo(tester, const Size(1280, 800));
    await tester.tap(find.byKey(const Key('room-preset')));
    await settle(tester);
    await tester.tap(find.text('Room: Invalid').last);
    await settle(tester);
    expect(find.textContaining('Theme rejected'), findsOneWidget);
    final skin = container.read(activeSkinProvider);
    expect(container.read(resolvedThemeProvider).tokens, skin.schema.defaults);
  });

  testWidgets('high contrast applies the skin patch', (tester) async {
    final container = await pumpDemo(tester, const Size(1280, 800));
    await tester.tap(find.byKey(const Key('toggle-High contrast')));
    await settle(tester);
    expect(container.read(a11yPrefsProvider).highContrast, isTrue);
    final skin = container.read(activeSkinProvider);
    expect(
      container.read(resolvedThemeProvider).tokens['color.surface'],
      skin.highContrast.values['color.surface'],
    );
  });
}
