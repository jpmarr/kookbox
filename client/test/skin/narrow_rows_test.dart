import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/domain/choreography.dart';
import 'package:kookbox_client/features/room/play_queue.dart';
import 'package:kookbox_client/motion/queue_choreographer.dart';
import 'package:kookbox_client/net/room_connection.dart';
import 'package:kookbox_client/protocol/protocol.dart';
import 'package:kookbox_client/state/room_state.dart';
import 'package:material_ui/material_ui.dart';

import '../support/skinned.dart';

QueueEntry _dedicated(String id, {Poll? poll}) {
  final e = QueueEntry(
    id: id,
    track: Track(
      ref: TrackRef(source: 'local', id: id),
      title: 'A rather long title for a narrow phone',
      artist: 'Somebody With A Long Name',
      durationMs: 240000,
    ),
    requestedByUserId: 'u:ali',
    requestedByName: 'Ali',
    requestedByAvatar: 'bolt:amber',
    dedication: 'for you',
    dedicatedToUserId: 'u:sam',
    dedicatedToName: 'Samantha Longname',
    dedicatedToAvatar: 'star:pink',
  );
  if (poll != null) e.poll = poll;
  return e;
}

void main() {
  for (final skin in ['neo-gel', 'minimal']) {
    testWidgets('$skin: badged rows fit a 360 px phone', (tester) async {
      tester.view
        ..physicalSize = const Size(360, 900)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final state = applyEvent(
        RoomState(roomId: 'main'),
        Event(
          roomId: 'main',
          seq: Int64(1),
          snapshot: Snapshot(
            epoch: 'e1',
            nowPlaying: _dedicated('np'),
            queue: [
              _dedicated('a'),
              _dedicated(
                'b',
                poll: Poll(
                  startedByUserId: 'u:kim',
                  skipUserIds: ['u:kim'],
                  endsAtUnixMs: Int64(230000),
                  durationMs: 30000,
                ),
              ),
            ],
          ),
        ),
      );
      final queue = QueueChoreographer(QueueView.of(state));
      addTearDown(queue.dispose);
      if (skin == 'neo-gel') await loadNeoGelShaders(tester);
      await pumpSkinned(
        tester,
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.0)),
            child: PlayQueue(
              view: RoomView(LinkStatus.live, state, serverOffsetMs: 0),
              choreographer: queue,
              send: (_) async => Result(),
              onFind: (_) {},
              canVote: true,
              self: 'u:lee',
              clock: () => 200000,
            ),
          ),
        ),
        skin: skin,
      );
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(tester.takeException(), isNull);
    });
  }
}
