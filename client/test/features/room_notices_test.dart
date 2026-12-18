import 'package:clock/clock.dart';
import 'package:fixnum/fixnum.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/platform/browser.dart';
import 'package:kookbox_client/protocol/protocol.dart';

import '../support/app.dart';
import '../support/fakes.dart';

Finder rich(String text) => find.text(text, findRichText: true);

Future<FakeTransport> liveRoom(WidgetTester tester) async {
  final browser = await pumpApp(
    tester,
    setUp: (b) =>
        b.handlers['GET /api/rooms/main/members'] = (_) =>
            const ApiResponse(200, {
              'members': [
                {'userId': 'u_ali', 'name': 'Ali', 'avatar': 'favorite:pink'},
                {'userId': 'u_sam', 'name': 'Sam', 'avatar': null},
              ],
            }),
  );
  await tester.pumpAndSettle();
  final t = browser.transports.single;
  await goLive(tester, t);
  await tester.pump(const Duration(seconds: 1));
  return t;
}

Event at(int seq, void Function(Event) set) {
  final e = Event(roomId: 'main', seq: Int64(seq));
  set(e);
  return e;
}

void main() {
  testWidgets('someone else’s request toasts with their name', (tester) async {
    final t = await liveRoom(tester);
    t.pushEvent(
      at(
        2,
        (e) => e.queueChanged = QueueChanged(
          reason: QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_REQUESTED,
          ops: [insertOp(1, entry('r1', title: 'Dreams', by: 'u_ali'))],
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Ali requested Dreams'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Ali requested Dreams'), findsNothing);
  });

  testWidgets('a pause flashes the status overlay, which fades after 1.5 s', (
    tester,
  ) async {
    final t = await liveRoom(tester);
    t.pushEvent(
      at(
        2,
        (e) => e.transportChanged = TransportChanged(
          paused: true,
          byUserId: 'u_sam',
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final overlay = find.byKey(const Key('status-overlay'));
    expect(tester.widget<AnimatedOpacity>(overlay).opacity, 1);
    await tester.pump(const Duration(milliseconds: 1500));
    expect(tester.widget<AnimatedOpacity>(overlay).opacity, 0);
  });

  testWidgets('an actor missing from members is named from their requests', (
    tester,
  ) async {
    final t = await liveRoom(tester);
    t.pushEvent(
      at(
        2,
        (e) => e.queueChanged = QueueChanged(
          reason: QueueChangeReason.QUEUE_CHANGE_REASON_TRACK_REQUESTED,
          ops: [
            insertOp(
              1,
              entry('k1', title: 'Kites', by: 'u_kim')
                ..requestedByName = 'Kim'
                ..requestedByAvatar = 'rocket_launch:green',
            ),
          ],
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    t.pushEvent(
      at(
        3,
        (e) => e.pollStarted = PollStarted(
          entryId: 'f1',
          poll: Poll(
            startedByUserId: 'u_kim',
            endsAtUnixMs: Int64(DateTime(2100).millisecondsSinceEpoch),
            durationMs: 30000,
            skipUserIds: ['u_kim'],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Kim wants to skip Filler One'), findsOneWidget);
    final toast = find
        .ancestor(
          of: find.text('Kim wants to skip Filler One'),
          matching: find.byType(Row),
        )
        .last;
    expect(
      find.descendant(of: toast, matching: find.byIcon(Icons.rocket_launch)),
      findsOneWidget,
    );
  });

  testWidgets('a vote toast votes, and only once', (tester) async {
    final t = await liveRoom(tester);
    final ends = DateTime(2100).millisecondsSinceEpoch;
    t.pushEvent(
      at(
        2,
        (e) => e.pollStarted = PollStarted(
          entryId: 'f1',
          poll: Poll(
            startedByUserId: 'u_sam',
            endsAtUnixMs: Int64(ends),
            durationMs: 30000,
            skipUserIds: ['u_sam'],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Sam wants to skip Filler One'), findsOneWidget);
    await tester.tap(find.byKey(const Key('toast-action-Skip')));
    await tester.pump();
    final vote = t.sent.last;
    expect(vote.vote.entryId, 'f1');
    expect(vote.vote.choice, VoteChoice.VOTE_CHOICE_SKIP);
    final sent = t.sent.length;
    await tester.tap(
      find.byKey(const Key('toast-action-Skip')),
      warnIfMissed: false,
    );
    await tester.pump();
    expect(t.sent, hasLength(sent));
    t.pushResult(Result(commandId: vote.id, vote: VoteResult()));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Sam wants to skip Filler One'), findsNothing);
  });

  testWidgets('an exhausted quota counts down in the strip', (tester) async {
    final t = await liveRoom(tester);
    final now = clock.now().millisecondsSinceEpoch;
    t.pushEvent(
      Event(
        roomId: 'main',
        atUnixMs: Int64(now),
        policyWindow: PolicyWindow(
          windows: [
            PermissionWindow(
              permission: 'request_track',
              limited: true,
              limit: 3,
              retryAtUnixMs: Int64(now + 65000),
            ),
          ],
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(rich('You can request in 1:05'), findsOneWidget);
  });

  testWidgets('a ban withdraws a vote offer that is still showing', (
    tester,
  ) async {
    final t = await liveRoom(tester);
    final ends = DateTime(2100).millisecondsSinceEpoch;
    t.pushEvent(
      at(
        2,
        (e) => e.pollStarted = PollStarted(
          entryId: 'f1',
          poll: Poll(
            startedByUserId: 'u_sam',
            endsAtUnixMs: Int64(ends),
            durationMs: 30000,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const Key('toast-action-Keep')), findsOneWidget);
    t.pushEvent(
      at(
        3,
        (e) => e.banned = Banned(
          ban: BanInfo(
            target: BanTarget(userId: 'u_jo'),
            byUserId: 'u_sam',
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const Key('toast-action-Keep')), findsNothing);
    expect(find.text('Sam banned you'), findsOneWidget);
  });
}
