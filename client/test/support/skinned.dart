import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/motion/frame_clock.dart';
import 'package:kookbox_client/motion/motion_scope.dart';
import 'package:kookbox_client/skin/registry.dart';
import 'package:kookbox_client/skin/skin_scope.dart';
import 'package:material_ui/material_ui.dart';

const skinIds = ['neo-gel', 'minimal'];

Future<ProviderContainer> pumpSkinned(
  WidgetTester tester,
  Widget child, {
  String skin = 'neo-gel',
  FrameClock? clock,
  bool reduced = false,
}) async {
  final container = ProviderContainer();
  addTearDown(container.dispose);
  container.read(skinOverrideProvider.notifier).set(skin);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
          child: MotionScope(
            clock: clock,
            child: SkinScope(child: child!),
          ),
        ),
        home: Scaffold(body: child),
      ),
    ),
  );
  return container;
}
