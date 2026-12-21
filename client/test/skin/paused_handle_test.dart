import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/skin/skin.dart';
import 'package:kookbox_client/skin/transport_parts.dart';
import 'package:material_ui/material_ui.dart';

import '../support/skinned.dart';

void main() {
  const pause = TransportData(
    paused: true,
    pausedBy: ActorData(name: 'Amy', userId: 'u:amy'),
  );

  Future<void> pump(WidgetTester tester, double value) => pumpSkinned(
    tester,
    Center(
      child: SizedBox(
        width: 200,
        height: 6,
        child: PausedHandle(
          value: value,
          transport: pause,
          knob: const SizedBox(),
          knobSize: 18,
          avatarSize: 18,
        ),
      ),
    ),
  );

  double knobX(WidgetTester tester) =>
      tester.getCenter(find.byKey(const Key('paused-by'))).dx;
  double avatarX(WidgetTester tester) =>
      tester.getCenter(find.byKey(const Key('pauser'))).dx;

  testWidgets('the pauser sits after the knob, and before it near the end', (
    tester,
  ) async {
    await pump(tester, .1);
    expect(avatarX(tester), greaterThan(knobX(tester)));
    expect(find.bySemanticsLabel('Paused by Amy'), findsOneWidget);

    await pump(tester, .98);
    expect(avatarX(tester), lessThan(knobX(tester)));
    final bar = tester.getRect(find.byType(PausedHandle));
    expect(
      tester.getRect(find.byKey(const Key('pauser'))).right,
      lessThanOrEqualTo(bar.right),
    );
  });

  testWidgets('an unknown pauser shows the knob alone', (tester) async {
    await pumpSkinned(
      tester,
      const Center(
        child: SizedBox(
          width: 200,
          height: 6,
          child: PausedHandle(
            value: .5,
            transport: TransportData(paused: true),
            knob: SizedBox(),
            knobSize: 18,
            avatarSize: 18,
          ),
        ),
      ),
    );
    expect(find.byKey(const Key('paused-by')), findsOneWidget);
    expect(find.byKey(const Key('pauser')), findsNothing);
  });
}
