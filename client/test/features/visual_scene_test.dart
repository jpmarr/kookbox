import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/features/visual/visual_browser.dart';
import 'package:kookbox_client/features/visual/visual_scene.dart';
import 'package:kookbox_client/motion/fx_level.dart';
import 'package:kookbox_client/state/providers.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fakes.dart';
import '../support/skinned.dart';

void main() {
  for (final scene in VisualScene.values) {
    for (final skin in skinIds) {
      testWidgets('${scene.name} scene builds on $skin', (tester) async {
        tester.view
          ..physicalSize = scene.viewport
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await pumpSkinned(
          tester,
          VisualSceneView(scene: scene),
          skin: skin,
          fx: FxLevel.lite,
          overrides: [
            browserProvider.overrideWithValue(VisualBrowser(FakeBrowser())),
          ],
        );
        for (var i = 0; i < 30; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(tester.takeException(), isNull);
        final text = switch (scene) {
          VisualScene.toasts => 'Teardrop',
          VisualScene.polls => null,
          _ => 'Gel Highlights',
        };
        if (text != null) {
          expect(find.textContaining(text, findRichText: true), findsWidgets);
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(minutes: 1));
      });
    }
  }

  test('the visual browser answers the join code and nothing else', () async {
    final browser = VisualBrowser(FakeBrowser());
    final code = await browser.api('POST', '/api/rooms/main/join-code');
    expect(code.status, 200);
    expect(code.body['url'], VisualBrowser.joinUrl);
    expect((await browser.api('GET', '/api/me')).status, 404);
  });
}
