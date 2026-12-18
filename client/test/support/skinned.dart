import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/motion/frame_clock.dart';
import 'package:kookbox_client/motion/fx_level.dart';
import 'package:kookbox_client/motion/motion_scope.dart';
import 'package:kookbox_client/skin/neo_gel/materials.dart';
import 'package:kookbox_client/skin/registry.dart';
import 'package:kookbox_client/skin/skin_scope.dart';
import 'package:kookbox_client/ui/toast_host.dart';
import 'package:material_ui/material_ui.dart';

const skinIds = ['neo-gel', 'minimal'];

Future<void> loadNeoGelShaders(WidgetTester tester) =>
    tester.runAsync(() async {
      bool loaded() =>
          NeoGelShaders.bg.value != null && NeoGelShaders.gel.value != null;
      for (var i = 0; i < 100 && !loaded(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(NeoGelShaders.bg.value, isNotNull);
      expect(NeoGelShaders.gel.value, isNotNull);
    });

Future<ProviderContainer> pumpSkinned(
  WidgetTester tester,
  Widget child, {
  String skin = 'neo-gel',
  FrameClock? clock,
  bool reduced = false,
  FxLevel fx = FxLevel.off,
  List<Override> overrides = const [],
}) async {
  final container = ProviderContainer(overrides: overrides);
  addTearDown(container.dispose);
  container.read(skinOverrideProvider.notifier).set(skin);
  container.read(fxOverrideProvider.notifier).set(fx);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
          child: MotionScope(
            clock: clock,
            child: SkinScope(child: ToastHost(child: child!)),
          ),
        ),
        home: Scaffold(body: child),
      ),
    ),
  );
  return container;
}
