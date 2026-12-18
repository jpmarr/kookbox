import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

import 'features/skins_demo/samples.dart';
import 'features/visual/visual_browser.dart';
import 'features/visual/visual_scene.dart';
import 'fx/fx_game.dart';
import 'motion/frame_clock.dart';
import 'motion/motion_scope.dart';
import 'platform/browser.dart';
import 'skin/neo_gel/materials.dart';
import 'skin/neo_gel/neo_gel_skin.dart';
import 'skin/registry.dart';
import 'skin/skin_scope.dart';
import 'state/providers.dart';
import 'theme/art_palette.dart';
import 'ui/toast_host.dart';

const _frame = Duration(milliseconds: 16);
const _settleFrames = 150;

Future<void> main() async {
  FxGame.manualTime = true;
  final query = Uri.base.queryParameters;
  final scene = VisualScene.parse(query['scene']);
  final container = ProviderContainer(
    overrides: [
      browserProvider.overrideWithValue(VisualBrowser(createBrowser())),
    ],
  );
  final skin = container.read(activeSkinProvider).id;
  final event = christmas[skin];
  if (query['event'] == 'christmas' && event != null) {
    container
        .read(localThemeInputProvider.notifier)
        .set(ThemeInput(events: [event]));
  }
  final body = web.document.body!;
  void fail(Object error) {
    if (!body.hasAttribute('data-visual-error')) {
      body.setAttribute('data-visual-error', '$error');
    }
  }

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    fail(details.exceptionAsString());
  };
  final clock = ManualFrameClock();
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: false),
          child: MotionScope(
            clock: clock,
            child: SkinScope(child: ToastHost(child: child!)),
          ),
        ),
        home: scene == null
            ? const SizedBox.shrink()
            : VisualSceneView(scene: scene),
      ),
    ),
  );
  try {
    if (scene == null) throw StateError('unknown scene ${query['scene']}');
    await _settle(container, clock, neoGel: skin == NeoGelSkin.skinId);
    body.setAttribute('data-visual-ready', '1');
  } catch (e) {
    fail(e);
  }
}

Future<void> _settle(
  ProviderContainer container,
  ManualFrameClock clock, {
  required bool neoGel,
}) async {
  if (neoGel) {
    await _until(
      'neo-gel shaders',
      () => NeoGelShaders.bg.value != null && NeoGelShaders.gel.value != null,
    );
  }
  await _until(
    'album art palette',
    () =>
        container.read(ambientArtProvider) != null &&
        container.read(ambientPaletteProvider) != null,
  );
  await _until(
    'images',
    () => PaintingBinding.instance.imageCache.pendingImageCount == 0,
  );
  for (var i = 0; i < _settleFrames; i++) {
    clock.advance(_frame);
    await SchedulerBinding.instance.endOfFrame;
  }
  FxGame.stepAll(_frame.inMicroseconds / 1e6, _settleFrames);
  await Future<void>.delayed(const Duration(milliseconds: 1200));
  FxGame.stepAll(_frame.inMicroseconds / 1e6, _settleFrames);
  await _until(
    'images',
    () => PaintingBinding.instance.imageCache.pendingImageCount == 0,
  );
  for (var i = 0; i < 3; i++) {
    SchedulerBinding.instance.scheduleFrame();
    await SchedulerBinding.instance.endOfFrame;
  }
}

Future<void> _until(String what, bool Function() done) async {
  final deadline = DateTime.now().add(const Duration(seconds: 20));
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) {
      throw TimeoutException('waiting for $what');
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}
