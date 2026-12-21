import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/features/room/quota_badge.dart';
import 'package:kookbox_client/net/room_connection.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/state/room_state.dart';
import 'package:material_ui/material_ui.dart';

import '../support/skinned.dart';

RoomView view(PermissionWindow? w) => RoomView(
  LinkStatus.live,
  RoomState(roomId: 'main', epoch: 'e1', policy: {'request_track': ?w}),
  serverOffsetMs: 0,
);

Widget badged(RoomView v) => Center(
  child: QuotaBadge(
    view: v,
    self: 'u_me',
    child: const SizedBox(key: Key('button'), width: 48, height: 48),
  ),
);

void main() {
  for (final skin in skinIds) {
    testWidgets('$skin: shows what is left and taps for the sentence', (
      tester,
    ) async {
      await pumpSkinned(
        tester,
        badged(
          view(
            PermissionWindow(
              permission: 'request_track',
              allowed: true,
              limited: true,
              remaining: 3,
              limit: 5,
            ),
          ),
        ),
        skin: skin,
      );
      expect(find.text('3'), findsOneWidget);
      await tester.tap(find.byKey(const Key('quota-badge')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.textContaining('of 5 requests left'), findsOneWidget);
    });

    testWidgets('$skin: badge hangs over the top-right corner', (tester) async {
      await pumpSkinned(
        tester,
        badged(
          view(
            PermissionWindow(
              permission: 'request_track',
              allowed: true,
              limited: true,
              remaining: 3,
              limit: 5,
            ),
          ),
        ),
        skin: skin,
      );
      final button = tester.getRect(find.byKey(const Key('button')));
      final badge = tester.getRect(find.byKey(const Key('quota-badge')));
      expect(badge.top, lessThan(button.top));
      expect(badge.right, greaterThan(button.right));
    });
  }

  testWidgets('no badge when requests are unlimited', (tester) async {
    await pumpSkinned(
      tester,
      badged(
        view(PermissionWindow(permission: 'request_track', allowed: true)),
      ),
    );
    expect(find.byKey(const Key('quota-badge')), findsNothing);
  });
}
