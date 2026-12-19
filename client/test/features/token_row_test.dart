import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/features/admin/token_controls.dart';
import 'package:kookbox_client/skin/minimal/minimal_skin.dart';
import 'package:kookbox_client/skin/skin_scope.dart';
import 'package:kookbox_client/theme/contrast.dart';
import 'package:kookbox_client/theme/core_tokens.dart';
import 'package:kookbox_client/theme/tokens.dart';
import 'package:material_ui/material_ui.dart';

import '../support/skinned.dart';

void main() {
  testWidgets('an overridden row offers its suggestion in ink, not accent', (
    tester,
  ) async {
    const skin = MinimalSkin();
    final pair = skin.contrastPairs.firstWhere(
      (p) => p.label == 'Accent highlights',
    );
    final failing = skin.schema.defaults.apply(
      const TokenPatch({Tk.accent: Color(0xFFFF8080)}),
    );
    await pumpSkinned(
      tester,
      Material(
        child: TokenRow(
          spec: skin.schema.specs[Tk.accent]!,
          value: const Color(0xFFFF8080),
          overridden: true,
          onChanged: (_) {},
          tokens: failing,
          failures: [ContrastResult(pair, pair.ratio(failing), failing)],
        ),
      ),
      skin: MinimalSkin.skinId,
    );
    final button = find.byKey(const Key('suggest-${Tk.accent}'));
    expect(button, findsOneWidget);
    final ink = tester.element(button).tokens.color(Tk.onSurface);
    final label = find.descendant(of: button, matching: find.byType(Text));
    expect(
      DefaultTextStyle.of(tester.element(label)).style.color ??
          tester.widget<Text>(label).style?.color,
      ink,
    );
  });
}
