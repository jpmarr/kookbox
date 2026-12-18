import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/skin/star_rater.dart';
import 'package:material_ui/material_ui.dart';

Future<List<int>> _pump(
  WidgetTester tester, {
  int value = 1,
  bool readOnly = false,
}) async {
  final rated = <int>[];
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: StarRater(
            value: value,
            colour: Colors.amber,
            emptyColour: Colors.grey,
            onRate: readOnly ? null : rated.add,
          ),
        ),
      ),
    ),
  );
  return rated;
}

void main() {
  testWidgets('a tap on a star sets that many; left of the stars clears', (
    tester,
  ) async {
    final rated = await _pump(tester);
    await tester.tap(find.byKey(const Key('star-3')));
    final box = tester.getRect(find.byKey(const Key('star-rater')));
    await tester.tapAt(box.centerLeft + const Offset(1, 0));
    await tester.tap(find.byKey(const Key('star-1')));
    expect(rated, [3, 0], reason: 'the current value is not re-sent');
  });

  testWidgets('a drag previews and commits on release', (tester) async {
    final rated = await _pump(tester, value: 0);
    final g = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('star-1'))),
    );
    await g.moveTo(tester.getCenter(find.byKey(const Key('star-2'))));
    await tester.pump();
    final second = tester.widget<Icon>(find.byKey(const Key('star-2')));
    expect(second.icon, Icons.star_rounded);
    expect(rated, isEmpty);
    await g.up();
    expect(rated, [2]);
  });

  testWidgets('arrows and digits rate from the keyboard', (tester) async {
    final rated = await _pump(tester);
    final handle = tester.ensureSemantics();
    Focus.of(tester.element(find.byKey(const Key('star-rater'))))
        .requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    expect(rated, [2, 0, 3]);
    expect(
      tester.getSemantics(find.byType(StarRater)),
      matchesSemantics(
        isSlider: true,
        label: 'Your rating',
        value: '1 of 3 stars',
        increasedValue: '2 of 3 stars',
        decreasedValue: '0 of 3 stars',
        hasIncreaseAction: true,
        hasDecreaseAction: true,
        isFocusable: true,
        isFocused: true,
        hasFocusAction: true,
      ),
    );
    handle.dispose();
  });

  testWidgets('without onRate the stars are read-only', (tester) async {
    await _pump(tester, value: 2, readOnly: true);
    expect(find.byKey(const Key('star-rater')), findsNothing);
    expect(find.bySemanticsLabel('Your rating: 2 of 3 stars'), findsOneWidget);
  });

  testWidgets('a right-click leaves the rating alone', (tester) async {
    final rated = await _pump(tester);
    await tester.tap(
      find.byKey(const Key('star-3')),
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    expect(rated, isEmpty);
  });
}
