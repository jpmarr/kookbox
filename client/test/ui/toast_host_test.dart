import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/skin/skin.dart';
import 'package:kookbox_client/skin/skin_scope.dart';
import 'package:material_ui/material_ui.dart';

import '../support/skinned.dart';

void main() {
  testWidgets('hovering a toast holds it; leaving lets it go', (tester) async {
    await pumpSkinned(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showToast(context, ToastData('Hello there')),
          child: const Text('go'),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Hello there'), findsOneWidget);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.text('Hello there')));
    await tester.pump(const Duration(seconds: 10));
    expect(find.text('Hello there'), findsOneWidget);

    await mouse.moveTo(Offset.zero);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Hello there'), findsNothing);
  });

  testWidgets('tapping a toast dismisses it and shows the next', (
    tester,
  ) async {
    await pumpSkinned(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () {
            showToast(context, ToastData('first'));
            showToast(context, ToastData('second'));
          },
          child: const Text('go'),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('1 of 2'), findsOneWidget);
    await tester.tap(find.text('first'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('first'), findsNothing);
    expect(find.text('second'), findsOneWidget);
    expect(find.textContaining('2 of 2'), findsOneWidget);
  });
}
