import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/motion/fx_level.dart';
import 'package:material_ui/material_ui.dart';

import '../support/skinned.dart';

String _painter(WidgetTester tester) => tester
    .widget<CustomPaint>(find.byKey(const Key('neo-gel-background')))
    .painter
    .runtimeType
    .toString();

void main() {
  for (final (label, fx, reduced) in [
    ('fx off', FxLevel.off, false),
    ('reduced motion', FxLevel.full, true),
  ]) {
    testWidgets('keeps the shader, and so its grain, at $label', (
      tester,
    ) async {
      await loadNeoGelShaders(tester);
      await pumpSkinned(tester, const SizedBox(), fx: fx, reduced: reduced);
      expect(_painter(tester), '_ShaderBackground');
    });
  }
}
