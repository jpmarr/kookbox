import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/motion/frame_clock.dart';
import 'package:kookbox_client/motion/fx_level.dart';
import 'package:kookbox_client/skin/neo_gel/materials.dart';
import 'package:material_ui/material_ui.dart';

import '../support/skinned.dart';

CustomPainter _background(WidgetTester tester) => tester
    .widget<CustomPaint>(find.byKey(const Key('neo-gel-background')))
    .painter!;

List<ui.FragmentShader> _shaders(WidgetTester tester) => [
  (_background(tester) as dynamic).shader as ui.FragmentShader,
  for (final paint in tester.widgetList<CustomPaint>(
    find.descendant(
      of: find.byType(GelSurface),
      matching: find.byType(CustomPaint),
    ),
  ))
    if (paint.painter.runtimeType.toString() == '_GelShaderPainter')
      (paint.painter as dynamic).shader as ui.FragmentShader,
];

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
      expect(_background(tester).runtimeType.toString(), '_ShaderBackground');
    });
  }

  testWidgets(
    'each surface keeps one live shader across frames and frees it on unmount',
    (tester) async {
      await loadNeoGelShaders(tester);
      final clock = ManualFrameClock();
      await pumpSkinned(
        tester,
        Column(
          children: [
            for (final kind in [GelKind.glass, GelKind.candy, GelKind.candy])
              SizedBox(
                width: 120,
                height: 48,
                child: GelSurface(
                  kind: kind,
                  radius: 12,
                  child: const SizedBox(),
                ),
              ),
          ],
        ),
        fx: FxLevel.full,
        clock: clock,
      );
      final first = _shaders(tester);
      expect(first, hasLength(4));
      expect(first.toSet(), hasLength(4));

      for (var i = 0; i < 3; i++) {
        clock.frames(2);
        await tester.pump();
      }
      final later = _shaders(tester);
      for (var i = 0; i < first.length; i++) {
        expect(later[i], same(first[i]));
        expect(first[i].debugDisposed, isFalse);
      }

      await tester.pumpWidget(const SizedBox());
      for (final shader in first) {
        expect(shader.debugDisposed, isTrue);
      }
    },
  );

  test('OwnedShader reuses its shader until the program changes', () async {
    final bg = await ui.FragmentProgram.fromAsset('shaders/neo_gel_bg.frag');
    final gel = await ui.FragmentProgram.fromAsset('shaders/gel.frag');
    final owned = OwnedShader();
    final a = owned.of(bg);
    expect(owned.of(bg), same(a));
    final b = owned.of(gel);
    expect(b, isNot(same(a)));
    expect(a.debugDisposed, isTrue);
    owned.dispose();
    expect(b.debugDisposed, isTrue);
    owned.dispose();
  });
}
