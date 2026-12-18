import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/skin/neo_gel/poll_pie.dart';
import 'package:kookbox_client/skin/skin.dart';
import 'package:material_ui/material_ui.dart';

import '../support/skinned.dart';

void main() {
  RenderObject piePainter(WidgetTester tester) => tester.renderObject(
    find.descendant(
      of: find.byType(NeoGelPollPie),
      matching: find.byType(CustomPaint),
    ),
  );

  for (final votes in [2, 60]) {
    testWidgets('draws a segment for every vote with $votes votes', (
      tester,
    ) async {
      await pumpSkinned(
        tester,
        Center(
          child: NeoGelPollPie(
            PollData(
              keep: [for (var i = 0; i < votes ~/ 2; i++) 'k$i'],
              skip: [for (var i = 0; i < votes - votes ~/ 2; i++) 's$i'],
              remaining: const AlwaysStoppedAnimation(.5),
              animate: false,
            ),
          ),
        ),
      );
      var expected = paints;
      for (var i = 0; i < votes; i++) {
        expected = expected..path();
      }
      expect(piePainter(tester), expected);
    });
  }
}
