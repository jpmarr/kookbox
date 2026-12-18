import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/fx/fx_host.dart';
import 'package:kookbox_client/fx/weather.dart';
import 'package:kookbox_client/features/room/queue_view.dart';
import 'package:kookbox_client/motion/frame_clock.dart';
import 'package:kookbox_client/motion/fx_level.dart';
import 'package:kookbox_client/motion/motion_profile.dart';
import 'package:kookbox_client/motion/motion_scope.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/skin/neo_gel/materials.dart';
import 'package:kookbox_client/skin/neo_gel/neo_gel_skin.dart';
import 'package:kookbox_client/skin/registry.dart';
import 'package:kookbox_client/skin/skin.dart';
import 'package:kookbox_client/skin/skin_scope.dart';
import 'package:kookbox_client/theme/core_tokens.dart';
import 'package:kookbox_client/theme/resolver.dart';
import 'package:kookbox_client/ui/source_badge.dart';
import 'package:material_ui/material_ui.dart';

import '../support/skinned.dart';

final _entry = QueueEntry(
  id: 'e1',
  track: Track(
    ref: TrackRef(source: 'spotify', id: 't1'),
    title: 'Linked Song',
    artist: 'Someone',
    link: 'https://open.spotify.com/track/t1',
  ),
);

class _Probe extends StatefulWidget {
  const _Probe();

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  final controller = TextEditingController();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      TextField(key: const Key('probe-field'), controller: controller),
      NowPlaying(entry: _entry),
      QueueList(queue: [_entry]),
    ],
  );
}

void main() {
  test('neo-gel frost is off by default and in high contrast', () {
    final skin = ProviderContainer().read(
      skinRegistryProvider,
    )[NeoGelSkin.skinId]!;
    final spec = skin.schema.specs[NgTk.frost]!;
    expect((spec.min, spec.max), (0, 1));
    expect(skin.schema.defaults.number(NgTk.frost), 0);
    expect(skin.highContrast.values[NgTk.frost], 0);
    final frosted = resolveTheme(
      skin,
      events: [
        EventOverlay(
          id: 'christmas',
          priority: 10,
          patch: skin.schema.validate({NgTk.frost: 1.0}).patch,
        ),
      ],
    );
    expect(frosted.tokens.number(NgTk.frost), 1);
    expect(
      resolveTheme(
        skin,
        events: [
          EventOverlay(
            id: 'christmas',
            priority: 10,
            patch: skin.schema.validate({NgTk.frost: 1.0}).patch,
          ),
        ],
        a11y: const A11yPrefs(highContrast: true),
      ).tokens.number(NgTk.frost),
      0,
    );
  });

  for (final id in skinIds) {
    testWidgets('$id badges Spotify tracks on playing and queue tiles', (
      tester,
    ) async {
      await pumpSkinned(tester, const _Probe(), skin: id);
      expect(find.byKey(const Key('source-badge')), findsNWidgets(2));
      expect(find.byType(SpotifyMark), findsNWidgets(2));
      expect(find.byKey(const Key('source-link')), findsNothing);
      expect(find.byKey(const Key('now-playing')), findsOneWidget);
      expect(find.byKey(const Key('entry-e1')), findsOneWidget);
    });
  }

  testWidgets('switching skin swaps slots, theme and motion but keeps state', (
    tester,
  ) async {
    final clock = ManualFrameClock();
    final container = await pumpSkinned(tester, const _Probe(), clock: clock);
    await tester.enterText(find.byKey(const Key('probe-field')), 'half typed');
    final before = tester.state(find.byType(_Probe));
    final ctx = tester.element(find.byType(_Probe));
    expect(MotionScope.of(ctx).profile, same(MotionProfile.neoGel));
    expect(SkinScope.of(ctx).skin.id, 'neo-gel');

    container.read(skinOverrideProvider.notifier).set('minimal');
    await tester.pump();
    clock.advance(const Duration(seconds: 1));
    await tester.pump();

    expect(tester.state(find.byType(_Probe)), same(before));
    expect(find.text('half typed'), findsOneWidget);
    final after = tester.element(find.byType(_Probe));
    expect(SkinScope.of(after).skin.id, 'minimal');
    expect(MotionScope.of(after).profile, same(MotionProfile.minimal));
    expect(Theme.of(after).brightness, Brightness.light);
    expect(
      SkinScope.of(after).tokens,
      container.read(resolvedThemeProvider).tokens,
    );
  });

  testWidgets('a theme change tweens tokens on the motion clock', (
    tester,
  ) async {
    final clock = ManualFrameClock();
    final container = await pumpSkinned(tester, const SizedBox(), clock: clock);
    final ctx = tester.element(find.byType(SizedBox).last);
    final from = SkinScope.of(ctx).tokens.number(Tk.radiusTile);

    container
        .read(localThemeInputProvider.notifier)
        .set(const ThemeInput(roomJson: '{"radius.tile": 40}'));
    await tester.pump();
    clock.advance(MotionProfile.neoGel.themeTween ~/ 2);
    await tester.pump();
    final mid = SkinScope.of(ctx).tokens.number(Tk.radiusTile);
    expect(mid, greaterThan(from));
    expect(mid, lessThan(40));
    clock.advance(MotionProfile.neoGel.themeTween);
    await tester.pump();
    expect(SkinScope.of(ctx).tokens.number(Tk.radiusTile), 40);
  });

  testWidgets('FX sit above content without taking taps', (tester) async {
    var taps = 0;
    final container = await pumpSkinned(
      tester,
      Center(
        child: TextButton(onPressed: () => taps++, child: const Text('tap')),
      ),
    );
    container
        .read(localThemeInputProvider.notifier)
        .set(
          const ThemeInput(
            events: [
              EventInput(id: 'x', priority: 1, fx: {FxSlot.snow}),
            ],
          ),
        );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('fx-snow')), findsOneWidget);
    await tester.tap(find.text('tap'));
    expect(taps, 1);
  });

  testWidgets('a server theme for the active skin is used as sent', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final skin = container.read(activeSkinProvider);
    final sent = resolveTheme(
      skin,
      room: skin.schema.validate({'color.accent': '#123456'}).patch,
    );
    container.read(serverThemeProvider.notifier).set(sent);
    expect(container.read(resolvedThemeProvider), sent);
    container
        .read(a11yPrefsProvider.notifier)
        .set(const A11yPrefs(highContrast: true));
    expect(
      container.read(resolvedThemeProvider).tokens.color(Tk.surface),
      skin.highContrast.values[Tk.surface],
    );
  });

  for (final id in skinIds) {
    testWidgets('$id paints its background across the whole viewport', (
      tester,
    ) async {
      await pumpSkinned(tester, const SizedBox(), skin: id);
      await tester.pump(const Duration(seconds: 1));
      expect(
        tester.getSize(find.byKey(ValueKey('background-$id'))),
        tester.view.physicalSize / tester.view.devicePixelRatio,
      );
    });
  }

  for (final reduced in [false, true]) {
    testWidgets('snow ${reduced ? 'is static' : 'falls on the Flame layer'}'
        '${reduced ? ' under reduced motion' : ''}', (tester) async {
      final clock = ManualFrameClock();
      final container = await pumpSkinned(
        tester,
        const SizedBox(),
        clock: clock,
        reduced: reduced,
        fx: FxLevel.lite,
      );
      container
          .read(localThemeInputProvider.notifier)
          .set(
            const ThemeInput(
              events: [
                EventInput(id: 'x', priority: 1, fx: {FxSlot.snow}),
              ],
            ),
          );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final under = tester.state<FxHostState>(find.byType(FxHost)).underGame;
      expect(
        find.byKey(const Key('fx-snow')),
        reduced ? findsOneWidget : findsNothing,
      );
      expect(
        under?.children.whereType<SnowField>(),
        reduced ? null : hasLength(1),
      );
      if (reduced) expect(clock.hasListeners, isFalse);
    });
  }

  test('invalid event values are reported with the event id', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container
        .read(localThemeInputProvider.notifier)
        .set(
          const ThemeInput(
            events: [
              EventInput(id: 'xmas', priority: 1, patch: {'radius.tile': 99}),
            ],
          ),
        );
    expect(
      container.read(localThemeProvider).errors.single.key,
      'xmas/radius.tile',
    );
  });

  testWidgets('text fields take their cursor colour from the skin', (
    tester,
  ) async {
    final container = await pumpSkinned(tester, const TextField());
    final accent = container
        .read(resolvedThemeProvider)
        .tokens
        .color(Tk.accent);
    final ctx = tester.element(find.byType(TextField));
    expect(DefaultSelectionStyle.of(ctx).cursorColor, accent);
  });
}
